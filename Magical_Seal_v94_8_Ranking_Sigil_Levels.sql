-- Add authoritative level to existing pseudonymous ranking rows.
BEGIN;
CREATE OR REPLACE FUNCTION magical_seal.global_ranking(uid uuid, metric text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'magical_seal'
AS $function$
DECLARE r jsonb;
BEGIN
 IF metric IS NULL OR metric NOT IN ('seal','figures','generations') THEN RAISE EXCEPTION 'invalid metric'; END IF;
 IF NOT EXISTS(SELECT 1 FROM magical_seal.players WHERE id=uid AND total_xp>=30000) THEN RAISE EXCEPTION 'ranking locked'; END IF;
 WITH scores AS (
 SELECT p.id,floor((1+sqrt(1+8*p.total_xp/100))/2)::bigint AS level,CASE metric WHEN 'seal' THEN p.seal_units WHEN 'figures' THEN coalesce(f.n,0) ELSE coalesce(g.n,0) END AS score
 FROM magical_seal.players p
 LEFT JOIN (SELECT player_id,count(*) n FROM magical_seal.figures WHERE metric='figures' GROUP BY player_id) f ON f.player_id=p.id
 LEFT JOIN (SELECT player_id,count(*) n FROM magical_seal.actions WHERE metric='generations' AND action='seal_generation_staging' GROUP BY player_id) g ON g.player_id=p.id
 ), ranked AS (SELECT id,level,score,row_number() OVER(ORDER BY score DESC,id) AS position FROM scores)
 SELECT coalesce(jsonb_agg(jsonb_build_object('name','Player '||upper(substr(md5(id::text),1,10)),'score',score::text,'level',level,'position',position,'is_me',id=uid) ORDER BY position),'[]'::jsonb) INTO r FROM ranked WHERE position<=20 OR id=uid;
 RETURN jsonb_build_object('metric',metric,'rows',r);
END $function$;
COMMIT;
