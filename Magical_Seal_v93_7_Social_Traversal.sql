-- New staging migration. Existing balances and reward rates unchanged.
BEGIN;
ALTER TABLE magical_seal.players ADD COLUMN invite_code uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE;
CREATE TABLE magical_seal.referrals (
 friend_id uuid PRIMARY KEY REFERENCES magical_seal.players(id) ON DELETE RESTRICT,
 sponsor_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(), level10_paid boolean NOT NULL DEFAULT false,
 CHECK(friend_id<>sponsor_id));
CREATE INDEX referrals_sponsor ON magical_seal.referrals(sponsor_id);
ALTER TABLE magical_seal.referrals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.referrals FROM PUBLIC,anon,authenticated;
CREATE FUNCTION magical_seal.exchange_referral_login(p_telegram bigint,p_proof text,p_auth_date bigint,p_shapes text[],p_hash text,p_ttl integer,p_invite uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE a jsonb; friend uuid; sponsor uuid;
BEGIN
 a:=magical_seal.exchange_telegram_login(p_telegram,p_proof,p_auth_date,p_shapes,p_hash,p_ttl);
 IF (a->>'created')::boolean THEN
  friend:=(a->>'player_id')::uuid;
  SELECT id INTO sponsor FROM magical_seal.players WHERE invite_code=p_invite AND total_xp>=300 AND id<>friend;
  IF FOUND THEN
   INSERT INTO magical_seal.referrals(friend_id,sponsor_id) VALUES(friend,sponsor);
   PERFORM magical_seal.apply_currency_action(sponsor,gen_random_uuid(),'referral_registration',50,0);
  END IF;
 END IF;
 RETURN a;
END $$;
-- Only first crossing, regardless of the operation awarding XP. No retroactive attachment.
CREATE FUNCTION magical_seal.referral_level_reward() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE sponsor uuid;
BEGIN
 IF OLD.total_xp<4500 AND NEW.total_xp>=4500 THEN
  UPDATE magical_seal.referrals SET level10_paid=true WHERE friend_id=NEW.id AND NOT level10_paid RETURNING sponsor_id INTO sponsor;
  IF FOUND THEN PERFORM magical_seal.apply_currency_action(sponsor,gen_random_uuid(),'referral_level10',100,0); END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER referral_level_reward AFTER UPDATE OF total_xp ON magical_seal.players FOR EACH ROW EXECUTE FUNCTION magical_seal.referral_level_reward();
-- Reward only actual positive generation ledger credits, not transfers, mining, purchases or referral income.
CREATE FUNCTION magical_seal.referral_seal_reward() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE sponsor uuid; amount bigint;
BEGIN
 IF NEW.currency='SEAL_UNITS' AND NEW.delta>0 AND EXISTS(SELECT 1 FROM magical_seal.actions WHERE player_id=NEW.player_id AND request_id=NEW.request_id AND action='seal_generation_staging') THEN
  SELECT sponsor_id INTO sponsor FROM magical_seal.referrals WHERE friend_id=NEW.player_id;
  amount:=NEW.delta/20;
  IF FOUND AND amount>0 THEN PERFORM magical_seal.apply_currency_action(sponsor,gen_random_uuid(),'referral_seal',0,amount); END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER referral_seal_reward AFTER INSERT ON magical_seal.ledger FOR EACH ROW EXECUTE FUNCTION magical_seal.referral_seal_reward();
-- Active = completed mining at least once in the last seven days. Cap 50, independent of rune bonus.
CREATE FUNCTION magical_seal.active_referral_count(uid uuid) RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
 SELECT count(*)::integer FROM magical_seal.referrals r JOIN magical_seal.cooldowns c ON c.player_id=r.friend_id AND c.action='mining' WHERE r.sponsor_id=uid AND c.available_at>now()-interval '7 days'+interval '8 hours';
$$;
CREATE FUNCTION magical_seal.referral_status(uid uuid) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
 SELECT jsonb_build_object('code',CASE WHEN p.total_xp>=300 THEN p.invite_code ELSE NULL END,'invited',(SELECT count(*) FROM magical_seal.referrals WHERE sponsor_id=uid),'active',magical_seal.active_referral_count(uid),'mining_bonus',least(50,magical_seal.active_referral_count(uid)),'reached_level10',(SELECT count(*) FROM magical_seal.referrals WHERE sponsor_id=uid AND level10_paid)) FROM magical_seal.players p WHERE p.id=uid;
$$;
CREATE OR REPLACE FUNCTION magical_seal.claim_mining(p_player uuid,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE old_action magical_seal.actions%ROWTYPE; ready_at timestamptz; ts timestamptz; bonus integer; next_bonus integer; reward bigint; v_result jsonb; mines bigint; cases bigint;
BEGIN
 IF p_player IS NULL OR p_request IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO old_action FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN
  IF old_action.action <> 'mining' THEN RAISE EXCEPTION 'request conflict'; END IF;
  RETURN old_action.result;
 END IF;
 ts:=clock_timestamp();
 SELECT available_at INTO ready_at FROM magical_seal.cooldowns WHERE player_id=p_player AND action='mining';
 IF ready_at>ts THEN RAISE EXCEPTION 'mining cooldown'; END IF;
 INSERT INTO magical_seal.mining_state(player_id) VALUES(p_player) ON CONFLICT DO NOTHING;
 SELECT cycle_bonus INTO bonus FROM magical_seal.mining_state WHERE player_id=p_player;
 next_bonus:=greatest(0,least(12,coalesce((magical_seal.rune_bonuses(p_player)->>'mining')::integer,0)));
 reward:=1000000000::bigint + 10000000::bigint*(bonus+least(50,magical_seal.active_referral_count(p_player)));
 v_result:=magical_seal.apply_currency_action(p_player,p_request,'mining',0,reward);
 INSERT INTO magical_seal.inventory(player_id,item,quantity) VALUES(p_player,'figure_case',1)
 ON CONFLICT(player_id,item) DO UPDATE SET quantity=inventory.quantity+1 RETURNING quantity INTO cases;
 ready_at:=ts+interval '8 hours';
 INSERT INTO magical_seal.cooldowns(player_id,action,available_at) VALUES(p_player,'mining',ready_at)
 ON CONFLICT(player_id,action) DO UPDATE SET available_at=excluded.available_at;
 UPDATE magical_seal.mining_state SET cycle_bonus=next_bonus,total_mines=total_mines+1 WHERE player_id=p_player RETURNING total_mines INTO mines;
 v_result:=v_result||jsonb_build_object('reward_units',reward::text,'figure_cases',cases::text,'available_at',ready_at,'total_mines',mines::text,'next_bonus',next_bonus);
 UPDATE magical_seal.actions SET result=v_result WHERE player_id=p_player AND request_id=p_request;
 RETURN v_result;
END $$;
-- Stars purchases: same payment ledger and globally unique charge IDs, product-separated pricing.
ALTER TABLE magical_seal.star_prices ADD COLUMN product text NOT NULL DEFAULT 'spheres';
ALTER TABLE magical_seal.star_orders ADD COLUMN product text NOT NULL DEFAULT 'spheres';
ALTER TABLE magical_seal.star_prices DROP CONSTRAINT star_prices_pkey, DROP CONSTRAINT star_prices_pack_check;
ALTER TABLE magical_seal.star_prices ADD PRIMARY KEY(product,pack), ADD CHECK((product='spheres' AND pack IN(10,25,50,100,250,500)) OR (product='moves' AND pack IN(5,15,30,75)));
ALTER TABLE magical_seal.star_orders DROP CONSTRAINT star_orders_pack_check;
ALTER TABLE magical_seal.star_orders ADD CHECK((product='spheres' AND pack IN(10,25,50,100,250,500)) OR (product='moves' AND pack IN(5,15,30,75)));
CREATE FUNCTION magical_seal.create_product_order(p_player uuid,p_request uuid,p_pack integer,p_product text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE o magical_seal.star_orders%ROWTYPE; t bigint; b integer; d integer;
BEGIN
 SELECT telegram_id INTO t FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO o FROM magical_seal.star_orders WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN IF o.pack IS DISTINCT FROM p_pack OR o.product IS DISTINCT FROM p_product THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN to_jsonb(o); END IF;
 SELECT price INTO b FROM magical_seal.star_prices WHERE pack=p_pack AND product=p_product;
 IF NOT FOUND THEN RAISE EXCEPTION 'checkout disabled'; END IF;
 d:=CASE WHEN p_product='spheres' THEN (magical_seal.rune_bonuses(p_player)->>'discount')::integer ELSE 0 END;
 INSERT INTO magical_seal.star_orders(player_id,request_id,telegram_id,pack,amount,product) VALUES(p_player,p_request,t,p_pack,greatest(1,ceil(b::numeric*(100-d)/100)::integer),p_product) RETURNING * INTO o;
 RETURN to_jsonb(o);
END $$;
CREATE OR REPLACE FUNCTION magical_seal.create_star_order(p_player uuid,p_request uuid,p_pack integer) RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,magical_seal AS $$ SELECT magical_seal.create_product_order(p_player,p_request,p_pack,'spheres'); $$;
CREATE OR REPLACE FUNCTION magical_seal.settle_star_order(p_order uuid,p_telegram bigint,p_currency text,p_amount integer,p_charge text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE o magical_seal.star_orders%ROWTYPE; r jsonb; s jsonb; t bigint; owner_id uuid;
BEGIN
 SELECT player_id INTO owner_id FROM magical_seal.star_orders WHERE id=p_order;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown order'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=owner_id FOR UPDATE;
 SELECT * INTO STRICT o FROM magical_seal.star_orders WHERE id=p_order FOR UPDATE;
 IF p_telegram IS DISTINCT FROM o.telegram_id OR p_currency IS DISTINCT FROM 'XTR' OR p_amount IS DISTINCT FROM o.amount OR p_charge IS NULL OR length(p_charge) NOT BETWEEN 1 AND 512 THEN RAISE EXCEPTION 'payment mismatch'; END IF;
 IF o.charge_id IS NOT NULL THEN
  IF o.charge_id<>p_charge THEN RAISE EXCEPTION 'duplicate payment requires review'; END IF;
  SELECT result INTO STRICT r FROM magical_seal.actions WHERE player_id=o.player_id AND request_id=o.id;
  RETURN r||jsonb_build_object('order_id',o.id,'pack',o.pack,'product',o.product);
 END IF;
 UPDATE magical_seal.star_orders SET charge_id=p_charge,paid_at=clock_timestamp() WHERE id=o.id;
 IF o.product='spheres' THEN r:=magical_seal.apply_currency_action(o.player_id,o.id,'stars_purchase',o.pack,0);
 ELSE
  SELECT state INTO s FROM magical_seal.aporia_state WHERE player_id=o.player_id;
  IF s IS NULL OR s='{}'::jsonb THEN
   t:=floor(extract(epoch FROM clock_timestamp())*1000)::bigint;
   s:=jsonb_build_object('cell',999999,'visited',jsonb_build_array(999999),'trace','[]'::jsonb,'opened','[]'::jsonb,'keys','[]'::jsonb,'daily',5,'bonus',0,'paid',0,'fates',0,'activeFate',0,'nextAt',t+86400000,'pending',NULL);
  END IF;
  s:=jsonb_set(s,'{paid}',to_jsonb(coalesce((s->>'paid')::bigint,0)+o.pack));
  INSERT INTO magical_seal.aporia_state(player_id,world_version,cell,state) VALUES(o.player_id,1,(s->>'cell')::int,s) ON CONFLICT(player_id) DO UPDATE SET state=EXCLUDED.state;
  UPDATE magical_seal.players SET revision=revision+1 WHERE id=o.player_id;
  r:=jsonb_build_object('paid_moves',s->'paid','moves_added',o.pack);
  INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(o.player_id,o.id,'stars_moves',jsonb_build_object('pack',o.pack),r);
 END IF;
 RETURN r||jsonb_build_object('order_id',o.id,'pack',o.pack,'product',o.product);
END $$;
CREATE FUNCTION magical_seal.move_shop(uid uuid) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
 SELECT jsonb_build_object('packs',coalesce((SELECT jsonb_agg(jsonb_build_object('moves',pack,'stars',price) ORDER BY pack) FROM magical_seal.star_prices WHERE product='moves'),'[]'::jsonb),'orders',coalesce((SELECT jsonb_agg(x ORDER BY paid_at DESC) FROM (SELECT pack,amount,paid_at FROM magical_seal.star_orders WHERE player_id=uid AND product='moves' AND paid_at IS NOT NULL ORDER BY paid_at DESC LIMIT 10) x),'[]'::jsonb));
$$;
REVOKE ALL ON FUNCTION magical_seal.exchange_referral_login(bigint,text,bigint,text[],text,integer,uuid),magical_seal.referral_level_reward(),magical_seal.referral_seal_reward(),magical_seal.active_referral_count(uuid),magical_seal.referral_status(uuid),magical_seal.create_product_order(uuid,uuid,integer,text),magical_seal.move_shop(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.exchange_referral_login(bigint,text,bigint,text[],text,integer,uuid),magical_seal.referral_status(uuid),magical_seal.create_product_order(uuid,uuid,integer,text),magical_seal.move_shop(uuid) TO service_role;
CREATE OR REPLACE FUNCTION magical_seal.visual_snapshot(uid uuid) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
SELECT magical_seal.server_snapshot(uid) || jsonb_build_object(
 'referral',magical_seal.referral_status(uid),'move_shop',magical_seal.move_shop(uid),
 'lifetime',magical_seal.lifetime_status(uid), 'rituals',magical_seal.ritual_status(uid), 'daily_seal',magical_seal.daily_seal_status(uid),
 'mining',coalesce((SELECT to_jsonb(m)-'player_id' FROM magical_seal.mining_state m WHERE player_id=uid),'{}'::jsonb),
 'mine_at',(SELECT available_at FROM magical_seal.cooldowns WHERE player_id=uid AND action='mining'),
 'streak',coalesce((SELECT to_jsonb(s)-'player_id' FROM magical_seal.daily_streak s WHERE player_id=uid),'{}'::jsonb),
 'milestones',coalesce((SELECT jsonb_agg(day_count) FROM magical_seal.streak_milestones WHERE player_id=uid),'[]'::jsonb),
 'unlocks',coalesce((SELECT jsonb_agg(code) FROM magical_seal.progress_unlocks WHERE player_id=uid),'[]'::jsonb),
 'runes',coalesce((SELECT jsonb_agg(to_jsonb(r)-'player_id') FROM magical_seal.player_runes r WHERE player_id=uid),'[]'::jsonb),
 'boosters',coalesce((SELECT jsonb_agg(to_jsonb(b)-'player_id') FROM magical_seal.player_boosters b WHERE player_id=uid AND expires_at>now()),'[]'::jsonb),
 'stats',(SELECT jsonb_build_object('total',count(*),'rare',count(*) FILTER(WHERE result#>>'{classification,rarity}'='rare'),'mythic',count(*) FILTER(WHERE result#>>'{classification,rarity}'='mythic'),'legendary',count(*) FILTER(WHERE result#>>'{classification,rarity}'='legendary'),'ethereal',count(*) FILTER(WHERE result#>>'{classification,rarity}'='ethereal')) FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging'),
 'protocol',coalesce((SELECT jsonb_agg(to_jsonb(a) ORDER BY created_at DESC,request_id DESC) FROM (SELECT action,created_at,request_id FROM magical_seal.actions WHERE player_id=uid ORDER BY created_at DESC,request_id DESC LIMIT 30) a),'[]'::jsonb),
 'aporia',coalesce((SELECT state FROM magical_seal.aporia_state WHERE player_id=uid),'{}'::jsonb),
 'aporia_records',coalesce((SELECT jsonb_agg(reward ORDER BY cell) FROM magical_seal.aporia_claims WHERE player_id=uid),'[]'::jsonb)
); $$;

COMMIT;
