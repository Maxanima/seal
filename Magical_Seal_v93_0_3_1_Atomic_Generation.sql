-- Staging only. Requires 93.0.1 through 93.0.3. Not production-ready.
BEGIN;
CREATE FUNCTION magical_seal.generate_seal_staging(p_player uuid,p_request uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER
SET search_path=pg_catalog,magical_seal AS $$
DECLARE p magical_seal.players%ROWTYPE; a magical_seal.actions%ROWTYPE;
 sample jsonb; v_result jsonb; units bigint; currency_result jsonb;
BEGIN
 IF p_player IS NULL OR p_request IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 SELECT * INTO p FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN
  IF a.action <> 'seal_generation_staging' OR a.input <> '{}'::jsonb THEN RAISE EXCEPTION 'request id conflict'; END IF;
  RETURN a.result;
 END IF;
 IF p.spheres < 1 THEN RAISE EXCEPTION 'insufficient spheres'; END IF;
 -- Prototype only: no locked figure, runes, boosters, XP or income cap yet.
 sample := magical_seal.sample_seal(p_player,NULL);
 units := (sample->'classification'->>'base_seal_units')::bigint;
 currency_result := magical_seal.apply_currency_action(p_player,p_request,'seal_generation_staging',-1,units);
 v_result := sample || currency_result;
 UPDATE magical_seal.actions SET input='{}'::jsonb,result=v_result
 WHERE player_id=p_player AND request_id=p_request;
 RETURN v_result;
END $$;
REVOKE ALL ON FUNCTION magical_seal.generate_seal_staging(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.generate_seal_staging(uuid,uuid) TO service_role;
COMMIT;
