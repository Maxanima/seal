-- Staging module: internal selection and rarity only. No paid generation endpoint.
BEGIN;
CREATE FUNCTION magical_seal.seal_rarity(p_shapes text[], p_colors text[])
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $$
DECLARE s integer; c integer; points integer; tier integer;
BEGIN
 IF cardinality(p_shapes) IS DISTINCT FROM 4 OR cardinality(p_colors) IS DISTINCT FROM 4 OR array_position(p_shapes,NULL) IS NOT NULL OR array_position(p_colors,NULL) IS NOT NULL THEN RAISE EXCEPTION 'four figures required'; END IF;
 SELECT max(n) INTO s FROM (SELECT count(*) n FROM unnest(p_shapes) x GROUP BY x) q;
 SELECT max(n) INTO c FROM (SELECT count(*) n FROM unnest(p_colors) x GROUP BY upper(x)) q;
 points := CASE s WHEN 4 THEN 4 WHEN 3 THEN 2 ELSE 0 END + CASE c WHEN 4 THEN 4 WHEN 3 THEN 2 ELSE 0 END;
 tier := points/2+1;
 RETURN jsonb_build_object('score',points,'rarity',(ARRAY['common','rare','mythic','legendary','ethereal'])[tier], 'base_seal_units',(ARRAY[0,10000000,100000000,1000000000,10000000000]::bigint[])[tier]::text);
END $$;
CREATE FUNCTION magical_seal.sample_seal(p_player uuid,p_locked uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE figs jsonb; shapes text[]; colors text[]; n integer;
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 IF p_locked IS NOT NULL AND NOT EXISTS(SELECT 1 FROM magical_seal.figures WHERE player_id=p_player AND id=p_locked) THEN RAISE EXCEPTION 'invalid locked figure'; END IF;
 WITH picked AS (
 SELECT f.id,f.shape,f.color,f.size,f.speed,f.direction FROM magical_seal.figures f WHERE f.player_id=p_player AND f.id IS DISTINCT FROM p_locked ORDER BY random() LIMIT (CASE WHEN p_locked IS NULL THEN 4 ELSE 3 END)
 ), combined AS (
 SELECT * FROM picked UNION ALL SELECT f.id,f.shape,f.color,f.size,f.speed,f.direction FROM magical_seal.figures f WHERE f.player_id=p_player AND f.id=p_locked
 ) SELECT jsonb_agg(to_jsonb(combined) ORDER BY id),array_agg(shape ORDER BY id),array_agg(color ORDER BY id),count(*) INTO figs,shapes,colors,n FROM combined;
 IF n<>4 THEN RAISE EXCEPTION 'insufficient figures'; END IF;
 RETURN jsonb_build_object('figures',figs,'classification',magical_seal.seal_rarity(shapes,colors));
END $$;
REVOKE ALL ON FUNCTION magical_seal.seal_rarity(text[],text[]), magical_seal.sample_seal(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.seal_rarity(text[],text[]), magical_seal.sample_seal(uuid,uuid) TO service_role;
COMMIT;
