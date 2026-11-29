-- Staging only. Requires schema, economy and rune modules.
BEGIN;
CREATE TABLE magical_seal.mining_state (
 player_id uuid PRIMARY KEY REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 cycle_bonus integer NOT NULL DEFAULT 0 CHECK(cycle_bonus BETWEEN 0 AND 12),
 total_mines bigint NOT NULL DEFAULT 0 CHECK(total_mines>=0)
);
ALTER TABLE magical_seal.mining_state ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.mining_state FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON magical_seal.mining_state TO service_role;
CREATE FUNCTION magical_seal.claim_mining(p_player uuid,p_request uuid) RETURNS jsonb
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
 reward:=1000000000::bigint + 10000000::bigint*bonus;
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
REVOKE ALL ON FUNCTION magical_seal.claim_mining(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.claim_mining(uuid,uuid) TO service_role;
COMMIT;
