-- Staging only; requires v93.0.1. No public client RPC.
BEGIN;
ALTER TABLE magical_seal.actions ADD COLUMN IF NOT EXISTS input jsonb NOT NULL DEFAULT '{}'::jsonb;
CREATE FUNCTION magical_seal.apply_currency_action(
 p_player uuid, p_request uuid, p_action text, p_spheres bigint, p_seal_units bigint
) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, magical_seal AS $$
DECLARE v_player magical_seal.players%ROWTYPE; v_old magical_seal.actions%ROWTYPE;
 v_input jsonb; v_result jsonb; v_spheres bigint; v_seal bigint;
BEGIN
 IF p_player IS NULL OR p_request IS NULL OR p_action IS NULL OR p_spheres IS NULL OR p_seal_units IS NULL
 OR length(p_action) NOT BETWEEN 1 AND 80 THEN RAISE EXCEPTION 'invalid action' USING ERRCODE='22023'; END IF;
 IF p_spheres = 0 AND p_seal_units = 0 THEN RAISE EXCEPTION 'empty currency action' USING ERRCODE='22023'; END IF;
 v_input := jsonb_build_object('spheres',p_spheres,'seal_units',p_seal_units);
 SELECT * INTO v_player FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_old FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN
  IF v_old.action IS DISTINCT FROM p_action OR v_old.input IS DISTINCT FROM v_input THEN
   RAISE EXCEPTION 'request id conflict' USING ERRCODE='22023';
  END IF;
  RETURN v_old.result;
 END IF;
 v_spheres := v_player.spheres + p_spheres;
 v_seal := v_player.seal_units + p_seal_units;
 IF v_spheres < 0 OR v_seal < 0 THEN RAISE EXCEPTION 'insufficient balance' USING ERRCODE='22023'; END IF;
 UPDATE magical_seal.players SET spheres=v_spheres,seal_units=v_seal,revision=revision+1 WHERE id=p_player RETURNING * INTO v_player;
 v_result := jsonb_build_object('request_id',p_request,'spheres',v_spheres::text,'seal_units',v_seal::text,'revision',v_player.revision::text);
 INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(p_player,p_request,p_action,v_input,v_result);
 IF p_spheres <> 0 THEN INSERT INTO magical_seal.ledger(player_id,request_id,currency,delta,balance_after) VALUES(p_player,p_request,'SPHERES',p_spheres,v_spheres); END IF;
 IF p_seal_units <> 0 THEN INSERT INTO magical_seal.ledger(player_id,request_id,currency,delta,balance_after) VALUES(p_player,p_request,'SEAL_UNITS',p_seal_units,v_seal); END IF;
 RETURN v_result;
END $$;
REVOKE ALL ON FUNCTION magical_seal.apply_currency_action(uuid,uuid,text,bigint,bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.apply_currency_action(uuid,uuid,text,bigint,bigint) TO service_role;
COMMIT;
