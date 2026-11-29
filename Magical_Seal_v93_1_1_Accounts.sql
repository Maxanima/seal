-- Staging: run after 93.0.5.1 and earlier schema migrations.
BEGIN;
CREATE TABLE magical_seal.telegram_login_proofs (
 proof text PRIMARY KEY CHECK(proof ~ '^[0-9a-f]{64}$'),
 expires_at timestamptz NOT NULL
);
ALTER TABLE magical_seal.telegram_login_proofs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.telegram_login_proofs FROM PUBLIC,anon,authenticated;
CREATE FUNCTION magical_seal.consume_telegram_proof(p_proof text,p_auth_date bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
BEGIN
 IF p_auth_date IS NULL OR to_timestamp(p_auth_date)<clock_timestamp()-interval '5 minutes' OR to_timestamp(p_auth_date)>clock_timestamp()+interval '30 seconds' THEN RAISE EXCEPTION 'expired proof'; END IF;
 INSERT INTO magical_seal.telegram_login_proofs VALUES(p_proof,to_timestamp(p_auth_date)+interval '5 minutes');
END $$;
CREATE FUNCTION magical_seal.provision_account(p_uid uuid,p_telegram bigint,p_shapes text[]) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE existing uuid; sh text; created boolean:=false;
BEGIN
 IF p_uid IS NULL OR p_telegram IS NULL OR p_telegram<=0 THEN RAISE EXCEPTION 'invalid identity'; END IF;
 PERFORM pg_advisory_xact_lock(p_telegram);
 SELECT id INTO existing FROM magical_seal.players WHERE telegram_id=p_telegram;
 IF FOUND THEN
  IF existing<>p_uid THEN RAISE EXCEPTION 'identity conflict'; END IF;
 ELSE
  IF p_shapes IS NULL OR cardinality(p_shapes)<>4 OR (SELECT count(DISTINCT x) FROM unnest(p_shapes) AS t(x))<>4 OR EXISTS(SELECT 1 FROM unnest(p_shapes) AS t(x) WHERE x NOT IN ('circle','triangle','compass','star','pentagon','ring','tri','diamond')) THEN RAISE EXCEPTION 'choose four distinct starter shapes'; END IF;
  INSERT INTO magical_seal.players(id,telegram_id) VALUES(p_uid,p_telegram);
  FOREACH sh IN ARRAY p_shapes LOOP
   INSERT INTO magical_seal.figures(player_id,shape,color,size,speed,direction) VALUES(p_uid,sh,(ARRAY['#39FF14','#00FFCC','#00E5FF','#FFD300','#FF4500','#FF1744','#8A2BE2','#1E90FF'])[1+floor(random()*8)::int],(ARRAY[110,140,170,200,225])[1+floor(random()*5)::int],(ARRAY[1,3,5])[1+floor(random()*3)::int],CASE WHEN random()<0.5 THEN -1 ELSE 1 END);
  END LOOP;
  INSERT INTO magical_seal.inventory VALUES(p_uid,'figure_case',10),(p_uid,'rune_chest',3);
  PERFORM magical_seal.aporia_init(p_uid);
  created:=true;
 END IF;
 RETURN jsonb_build_object('player_id',p_uid,'created',created);
END $$;
REVOKE ALL ON FUNCTION magical_seal.consume_telegram_proof(text,bigint),magical_seal.provision_account(uuid,bigint,text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.consume_telegram_proof(text,bigint),magical_seal.provision_account(uuid,bigint,text[]) TO service_role;
COMMIT;
