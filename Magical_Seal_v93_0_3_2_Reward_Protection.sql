-- Staging only. Apply after v93.0.3.1. No client RPC.
BEGIN;
CREATE FUNCTION magical_seal.choose_small(n bigint,k integer) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT SET search_path=pg_catalog AS $$
DECLARE r numeric:=1; i integer;
BEGIN
 IF k<0 OR k>n OR n<0 THEN RETURN 0; END IF;
 FOR i IN 1..k LOOP r:=r*(n-i+1)/i; END LOOP;
 RETURN round(r);
END $$;
-- Exact distribution for four distinct figures, without a lock.
CREATE FUNCTION magical_seal.reward_odds(p_player uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE n bigint; den numeric; a numeric[]:=ARRAY[0,0,0]::numeric[]; b numeric[]:=ARRAY[0,0,0]::numeric[]; m numeric[]:=array_fill(0::numeric,ARRAY[9]); counts numeric[]:=array_fill(0::numeric,ARRAY[5]); r record; i integer; j integer; z integer; weighted numeric;
BEGIN
 SELECT count(*) INTO n FROM magical_seal.figures WHERE player_id=p_player;
 IF n<4 THEN RAISE EXCEPTION 'insufficient figures'; END IF;
 den:=magical_seal.choose_small(n,4);
 FOR r IN SELECT count(*) AS cnt FROM magical_seal.figures WHERE player_id=p_player GROUP BY shape LOOP
 FOR i IN 1..2 LOOP a[i+1]:=a[i+1]+magical_seal.choose_small(r.cnt,i+2)*magical_seal.choose_small(n-r.cnt,2-i); END LOOP; END LOOP;
 FOR r IN SELECT count(*) AS cnt FROM magical_seal.figures WHERE player_id=p_player GROUP BY color LOOP
 FOR i IN 1..2 LOOP b[i+1]:=b[i+1]+magical_seal.choose_small(r.cnt,i+2)*magical_seal.choose_small(n-r.cnt,2-i); END LOOP; END LOOP;
 a[1]:=den-a[2]-a[3]; b[1]:=den-b[2]-b[3];
 FOR r IN WITH f AS (SELECT shape,color FROM magical_seal.figures WHERE player_id=p_player), s AS (SELECT shape,count(*) cnt FROM f GROUP BY shape), c AS (SELECT color,count(*) cnt FROM f GROUP BY color), joint AS (SELECT shape,color,count(*) cnt FROM f GROUP BY shape,color)
 SELECT coalesce(joint.cnt,0) AS both_n,s.cnt-coalesce(joint.cnt,0) AS so,c.cnt-coalesce(joint.cnt,0) AS co,n-s.cnt-c.cnt+coalesce(joint.cnt,0) AS neither FROM s CROSS JOIN c LEFT JOIN joint ON joint.shape=s.shape AND joint.color=c.color LOOP
 FOR i IN 1..2 LOOP FOR j IN 1..2 LOOP FOR z IN 0..4 LOOP
 m[i*3+j+1]:=m[i*3+j+1]+magical_seal.choose_small(r.both_n,z)*magical_seal.choose_small(r.so,i+2-z)*magical_seal.choose_small(r.co,j+2-z)*magical_seal.choose_small(r.neither,z-i-j);
 END LOOP; END LOOP; END LOOP; END LOOP;
 FOR i IN 1..2 LOOP m[i*3+1]:=a[i+1]-m[i*3+2]-m[i*3+3]; END LOOP;
 FOR j IN 1..2 LOOP m[j+1]:=b[j+1]-m[3+j+1]-m[6+j+1]; END LOOP;
 m[1]:=a[1]-m[2]-m[3];
 FOR i IN 0..2 LOOP FOR j IN 0..2 LOOP counts[i+j+1]:=counts[i+j+1]+m[i*3+j+1]; END LOOP; END LOOP;
 IF EXISTS(SELECT 1 FROM unnest(counts) x WHERE x<0) OR (SELECT sum(x) FROM unnest(counts) x)<>den THEN RAISE EXCEPTION 'invalid odds'; END IF;
 weighted:=counts[2]*10000000+counts[3]*100000000+counts[4]*1000000000+counts[5]*10000000000;
 RETURN jsonb_build_object('counts',counts,'total',den,'weighted_units',weighted);
END $$;
CREATE FUNCTION magical_seal.capped_reward(p_base bigint,p_odds jsonb) RETURNS bigint
LANGUAGE sql IMMUTABLE STRICT SET search_path=pg_catalog AS $$
 SELECT CASE WHEN (p_odds->>'weighted_units')::numeric > 20000000*(p_odds->>'total')::numeric THEN div(p_base::numeric*20000000*(p_odds->>'total')::numeric,(p_odds->>'weighted_units')::numeric)::bigint ELSE p_base END
$$;
CREATE OR REPLACE FUNCTION magical_seal.sample_seal(p_player uuid,p_locked uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE figs jsonb; shapes text[]; colors text[]; n integer;
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 IF p_locked IS NOT NULL AND NOT EXISTS(SELECT 1 FROM magical_seal.figures WHERE player_id=p_player AND id=p_locked) THEN RAISE EXCEPTION 'invalid locked figure'; END IF;
 WITH picked AS (
 SELECT f.id,f.shape,f.color,f.size,f.speed,f.direction FROM magical_seal.figures f WHERE f.player_id=p_player AND f.id IS DISTINCT FROM p_locked ORDER BY gen_random_uuid(), f.id LIMIT (CASE WHEN p_locked IS NULL THEN 4 ELSE 3 END)
 ), combined AS (
 SELECT * FROM picked UNION ALL SELECT f.id,f.shape,f.color,f.size,f.speed,f.direction FROM magical_seal.figures f WHERE f.player_id=p_player AND f.id=p_locked
 ) SELECT jsonb_agg(to_jsonb(combined) ORDER BY id),array_agg(shape ORDER BY id),array_agg(color ORDER BY id),count(*) INTO figs,shapes,colors,n FROM combined;
 IF n<>4 THEN RAISE EXCEPTION 'insufficient figures'; END IF;
 RETURN jsonb_build_object('figures',figs,'classification',magical_seal.seal_rarity(shapes,colors));
END $$;

-- Replace staging endpoint; old requests still replay their original result.
CREATE OR REPLACE FUNCTION magical_seal.generate_seal_staging(p_player uuid,p_request uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE p magical_seal.players%ROWTYPE; a magical_seal.actions%ROWTYPE; sample jsonb; odds jsonb; v_result jsonb; units bigint; currency_result jsonb;
BEGIN
 IF p_player IS NULL OR p_request IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 SELECT * INTO p FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN
 IF a.action <> 'seal_generation_staging' OR a.input <> '{}'::jsonb THEN RAISE EXCEPTION 'request id conflict'; END IF;
 RETURN a.result; END IF;
 IF p.spheres<1 THEN RAISE EXCEPTION 'insufficient spheres'; END IF;
 odds:=magical_seal.reward_odds(p_player);
 sample:=magical_seal.sample_seal(p_player,NULL);
 units:=magical_seal.capped_reward((sample->'classification'->>'base_seal_units')::bigint,odds);
 currency_result:=magical_seal.apply_currency_action(p_player,p_request,'seal_generation_staging',-1,units);
 v_result:=sample||currency_result||jsonb_build_object('awarded_seal_units',units::text,'reward_odds',odds);
 UPDATE magical_seal.actions SET input='{}'::jsonb,result=v_result WHERE player_id=p_player AND request_id=p_request;
 RETURN v_result;
END $$;
REVOKE ALL ON FUNCTION magical_seal.choose_small(bigint,integer),magical_seal.reward_odds(uuid),magical_seal.capped_reward(bigint,jsonb),magical_seal.generate_seal_staging(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.choose_small(bigint,integer),magical_seal.reward_odds(uuid),magical_seal.capped_reward(bigint,jsonb),magical_seal.generate_seal_staging(uuid,uuid) TO service_role;
COMMIT;
