-- Staging: external TON checkout only. No public RPC or blockchain verification here.
BEGIN;
CREATE TABLE magical_seal.ton_orders (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 player_id uuid NOT NULL REFERENCES magical_seal.players(id),
 request_id uuid NOT NULL,
 pack integer NOT NULL CHECK(pack IN (10,25,50,100,250,500)),
 discount integer NOT NULL CHECK(discount BETWEEN 0 AND 12),
 amount_nano bigint NOT NULL CHECK(amount_nano>0),
 network text NOT NULL CHECK(network IN ('mainnet','testnet')),
 recipient text NOT NULL CHECK(recipient ~ '^(-1|0):[0-9a-f]{64}$'),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 expires_at timestamptz NOT NULL,
 tx_hash text CHECK(tx_hash ~ '^[0-9a-f]{64}$'),
 paid_at timestamptz,
 UNIQUE(player_id,request_id), UNIQUE(network,tx_hash),
 CHECK((tx_hash IS NULL)=(paid_at IS NULL))
);
ALTER TABLE magical_seal.ton_orders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.ton_orders FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON magical_seal.ton_orders TO service_role;
CREATE FUNCTION magical_seal.create_ton_order(p_player uuid,p_request uuid,p_pack integer,p_network text,p_recipient text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE o magical_seal.ton_orders%ROWTYPE; base bigint; d integer;
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO o FROM magical_seal.ton_orders WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN
 IF o.pack IS DISTINCT FROM p_pack OR o.network IS DISTINCT FROM p_network OR o.recipient IS DISTINCT FROM p_recipient THEN RAISE EXCEPTION 'request conflict'; END IF;
 RETURN to_jsonb(o)||jsonb_build_object('amount_nano',o.amount_nano::text); END IF;
 base:=CASE p_pack WHEN 10 THEN 1000000000 WHEN 25 THEN 2000000000 WHEN 50 THEN 3600000000 WHEN 100 THEN 6000000000 WHEN 250 THEN 12000000000 WHEN 500 THEN 20000000000 END;
 IF base IS NULL THEN RAISE EXCEPTION 'unknown pack'; END IF;
 d:=(magical_seal.rune_bonuses(p_player)->>'discount')::integer;
 INSERT INTO magical_seal.ton_orders(player_id,request_id,pack,discount,amount_nano,network,recipient,expires_at)
 VALUES(p_player,p_request,p_pack,d,base*(100-d)/100,p_network,p_recipient,clock_timestamp()+interval '15 minutes') RETURNING * INTO o;
 RETURN to_jsonb(o)||jsonb_build_object('amount_nano',o.amount_nano::text);
END $$;
-- Trusted verifier only: inputs must originate from independently verified finalized chain data.
CREATE FUNCTION magical_seal.settle_ton_order(p_order uuid,p_network text,p_recipient text,p_amount bigint,p_hash text,p_chain_time timestamptz) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE o magical_seal.ton_orders%ROWTYPE; res jsonb;
BEGIN
 SELECT * INTO o FROM magical_seal.ton_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown order'; END IF;
 IF p_network IS DISTINCT FROM o.network OR p_recipient IS DISTINCT FROM o.recipient OR p_amount IS DISTINCT FROM o.amount_nano OR p_hash IS NULL OR p_hash !~ '^[0-9a-f]{64}$' OR p_chain_time IS NULL OR p_chain_time<date_trunc('second',o.created_at) OR p_chain_time>o.expires_at OR p_chain_time>clock_timestamp() THEN RAISE EXCEPTION 'payment mismatch'; END IF;
 IF o.network <> 'mainnet' THEN RAISE EXCEPTION 'testnet cannot credit live balance'; END IF;
 IF o.tx_hash IS NOT NULL AND o.tx_hash<>p_hash THEN RAISE EXCEPTION 'already paid'; END IF;
 UPDATE magical_seal.ton_orders SET tx_hash=p_hash,paid_at=coalesce(paid_at,p_chain_time) WHERE id=o.id;
 res:=magical_seal.apply_currency_action(o.player_id,o.id,'ton_purchase',o.pack,0);
 RETURN res||jsonb_build_object('order_id',o.id,'pack',o.pack,'tx_hash',p_hash);
END $$;
REVOKE ALL ON FUNCTION magical_seal.create_ton_order(uuid,uuid,integer,text,text),magical_seal.settle_ton_order(uuid,text,text,bigint,text,timestamptz) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.create_ton_order(uuid,uuid,integer,text,text),magical_seal.settle_ton_order(uuid,text,text,bigint,text,timestamptz) TO service_role;
COMMIT;
