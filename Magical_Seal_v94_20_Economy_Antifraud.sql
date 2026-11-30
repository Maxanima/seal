BEGIN;
-- Keep existing inventory and mining response shape; only future grants change.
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
 SELECT coalesce((SELECT quantity FROM magical_seal.inventory WHERE player_id=p_player AND item='figure_case'),0) INTO cases;
 ready_at:=ts+interval '8 hours';
 INSERT INTO magical_seal.cooldowns(player_id,action,available_at) VALUES(p_player,'mining',ready_at)
 ON CONFLICT(player_id,action) DO UPDATE SET available_at=excluded.available_at;
 UPDATE magical_seal.mining_state SET cycle_bonus=next_bonus,total_mines=total_mines+1 WHERE player_id=p_player RETURNING total_mines INTO mines;
 v_result:=v_result||jsonb_build_object('reward_units',reward::text,'figure_cases',cases::text,'available_at',ready_at,'total_mines',mines::text,'next_bonus',next_bonus);
 UPDATE magical_seal.actions SET result=v_result WHERE player_id=p_player AND request_id=p_request;
 RETURN v_result;
END $$;
ALTER TABLE magical_seal.referral_reward_holds DROP CONSTRAINT referral_reward_holds_reason_check;
ALTER TABLE magical_seal.referral_reward_holds ADD CONSTRAINT referral_reward_holds_reason_check CHECK(reason IN ('hourly_burst','daily_burst','weekly_burst'));
CREATE OR REPLACE FUNCTION magical_seal.exchange_referral_login(p_telegram bigint,p_proof text,p_auth_date bigint,p_shapes text[],p_hash text,p_ttl integer,p_invite uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE a jsonb; friend uuid; sponsor uuid; n_hour bigint; n_day bigint; n_week bigint; ts timestamptz;
BEGIN
 a:=magical_seal.exchange_telegram_login(p_telegram,p_proof,p_auth_date,p_shapes,p_hash,p_ttl);
 IF (a->>'created')::boolean THEN
  friend:=(a->>'player_id')::uuid;
  SELECT id INTO sponsor FROM magical_seal.players WHERE invite_code=p_invite AND total_xp>=300 AND id<>friend FOR UPDATE;
  IF FOUND THEN
   ts:=clock_timestamp();
   SELECT count(*) FILTER(WHERE created_at>=ts-interval '1 hour'),count(*) FILTER(WHERE created_at>=ts-interval '24 hours'),count(*) INTO n_hour,n_day,n_week
    FROM magical_seal.referrals WHERE sponsor_id=sponsor AND created_at>=ts-interval '7 days';
   INSERT INTO magical_seal.referrals(friend_id,sponsor_id,created_at) VALUES(friend,sponsor,ts);
   IF n_hour>=10 OR n_day>=30 OR n_week>=60 THEN
    INSERT INTO magical_seal.referral_reward_holds(friend_id,reason,created_at)
    VALUES(friend,CASE WHEN n_hour>=10 THEN 'hourly_burst' WHEN n_day>=30 THEN 'daily_burst' ELSE 'weekly_burst' END,ts);
   ELSE
    PERFORM magical_seal.apply_currency_action(sponsor,gen_random_uuid(),'referral_registration',200,0);
   END IF;
  END IF;
 END IF;
 RETURN a;
END $$;
COMMIT;
