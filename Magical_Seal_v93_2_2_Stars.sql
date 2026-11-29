-- Staging only. Configure XTR prices explicitly before enabling checkout.
BEGIN;
CREATE TABLE magical_seal.star_prices(pack integer PRIMARY KEY CHECK(pack IN(10,25,50,100,250,500)), price integer NOT NULL CHECK(price>0));
CREATE TABLE magical_seal.star_orders(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),player_id uuid NOT NULL REFERENCES magical_seal.players(id),request_id uuid NOT NULL,telegram_id bigint NOT NULL,pack integer NOT NULL CHECK(pack IN(10,25,50,100,250,500)),amount integer NOT NULL CHECK(amount>0),created_at timestamptz NOT NULL DEFAULT clock_timestamp(),charge_id text UNIQUE,paid_at timestamptz,UNIQUE(player_id,request_id),CHECK((charge_id IS NULL)=(paid_at IS NULL)));
ALTER TABLE magical_seal.star_prices ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.star_orders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.star_prices,magical_seal.star_orders FROM PUBLIC,anon,authenticated;
GRANT SELECT ON magical_seal.star_prices TO service_role;
GRANT SELECT,INSERT,UPDATE ON magical_seal.star_orders TO service_role;
CREATE FUNCTION magical_seal.create_star_order(p_player uuid,p_request uuid,p_pack integer) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE o magical_seal.star_orders%ROWTYPE; t bigint; b integer; d integer;
BEGIN
SELECT telegram_id INTO t FROM magical_seal.players WHERE id=p_player FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
SELECT * INTO o FROM magical_seal.star_orders WHERE player_id=p_player AND request_id=p_request;
IF FOUND THEN IF o.pack IS DISTINCT FROM p_pack THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN to_jsonb(o); END IF;
SELECT price INTO b FROM magical_seal.star_prices WHERE pack=p_pack;
IF NOT FOUND THEN RAISE EXCEPTION 'checkout disabled'; END IF;
d:=(magical_seal.rune_bonuses(p_player)->>'discount')::integer;
INSERT INTO magical_seal.star_orders(player_id,request_id,telegram_id,pack,amount) VALUES(p_player,p_request,t,p_pack,greatest(1,ceil(b::numeric*(100-d)/100)::integer)) RETURNING * INTO o;
RETURN to_jsonb(o);
END $$;
CREATE FUNCTION magical_seal.settle_star_order(p_order uuid,p_telegram bigint,p_currency text,p_amount integer,p_charge text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE o magical_seal.star_orders%ROWTYPE; r jsonb;
BEGIN
SELECT * INTO o FROM magical_seal.star_orders WHERE id=p_order FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'unknown order'; END IF;
IF p_telegram IS DISTINCT FROM o.telegram_id OR p_currency IS DISTINCT FROM 'XTR' OR p_amount IS DISTINCT FROM o.amount OR p_charge IS NULL OR length(p_charge) NOT BETWEEN 1 AND 512 THEN RAISE EXCEPTION 'payment mismatch'; END IF;
IF o.charge_id IS NOT NULL AND o.charge_id<>p_charge THEN RAISE EXCEPTION 'duplicate payment requires review'; END IF;
UPDATE magical_seal.star_orders SET charge_id=p_charge,paid_at=coalesce(paid_at,clock_timestamp()) WHERE id=o.id;
r:=magical_seal.apply_currency_action(o.player_id,o.id,'stars_purchase',o.pack,0);
RETURN r||jsonb_build_object('order_id',o.id,'pack',o.pack);
END $$;
REVOKE ALL ON FUNCTION magical_seal.create_star_order(uuid,uuid,integer),magical_seal.settle_star_order(uuid,bigint,text,integer,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.create_star_order(uuid,uuid,integer),magical_seal.settle_star_order(uuid,bigint,text,integer,text) TO service_role;
COMMIT;
