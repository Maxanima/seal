-- Staging: apply after v93.5. No changes to existing reward values.
BEGIN;
CREATE FUNCTION magical_seal.lifetime_definitions() RETURNS TABLE(id text,goal bigint,sp integer,xp integer)
LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,magical_seal AS $$
 VALUES ('lq1',50::bigint,15,50),('lq2',250,40,150),('lq3',5,18,60),('lq4',3,30,120),('lq5',1,60,250),('lq6',1,120,700),('lq7',5,10,40),('lq8',6,20,80),('lq9',5,15,50),('lq10',4,20,80),('lq11',8,60,250);
$$;
CREATE FUNCTION magical_seal.lifetime_status(uid uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,magical_seal AS $$
 WITH g AS (SELECT created_at,request_id,result#>>'{classification,rarity}' AS rarity FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging'),
 counts AS (SELECT count(*) AS total,count(*) FILTER(WHERE rarity='rare') AS rare,count(*) FILTER(WHERE rarity='mythic') AS mythic,count(*) FILTER(WHERE rarity='legendary') AS legendary,count(*) FILTER(WHERE rarity='ethereal') AS ethereal FROM g),
 runs AS (SELECT count(*) FILTER(WHERE rarity IN ('rare','mythic','legendary','ethereal')) AS n FROM (SELECT rarity,sum(CASE WHEN rarity IN ('rare','mythic','legendary','ethereal') THEN 0 ELSE 1 END) OVER(ORDER BY created_at,request_id) AS grp FROM g) t GROUP BY grp),
 other AS (SELECT coalesce((SELECT max(n) FROM runs),0) AS chain,(SELECT count(*) FROM magical_seal.player_runes WHERE player_id=uid) AS runes,(SELECT count(*) FROM magical_seal.actions WHERE player_id=uid AND action='mining') AS mines,(SELECT count(DISTINCT shape) FROM magical_seal.figures WHERE player_id=uid) AS shapes)
 SELECT jsonb_build_object('progress',jsonb_build_object('lq1',total,'lq2',total,'lq3',rare,'lq4',mythic,'lq5',legendary,'lq6',ethereal,'lq7',chain,'lq8',runes,'lq9',mines,'lq10',shapes,'lq11',shapes), 'claimed',coalesce((SELECT jsonb_agg(substr(code,10) ORDER BY code) FROM magical_seal.progress_unlocks WHERE player_id=uid AND code LIKE 'lifetime_lq%'),'[]'::jsonb)) FROM counts CROSS JOIN other;
$$;
CREATE FUNCTION magical_seal.claim_lifetime(uid uuid,req uuid,ritual text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE pl magical_seal.players%ROWTYPE; a magical_seal.actions%ROWTYPE; def record; st jsonb; r jsonb; inp jsonb:=jsonb_build_object('ritual',ritual); total numeric;
BEGIN
 IF req IS NULL OR ritual IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 SELECT * INTO pl FROM magical_seal.players WHERE id=uid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=uid AND request_id=req;
 IF FOUND THEN IF a.action IS DISTINCT FROM 'claim_lifetime' OR a.input IS DISTINCT FROM inp THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN a.result; END IF;
 SELECT * INTO def FROM magical_seal.lifetime_definitions() d WHERE d.id=ritual;
 IF NOT FOUND OR pl.total_xp<600 THEN RAISE EXCEPTION 'ritual unavailable'; END IF;
 st:=magical_seal.lifetime_status(uid);
 IF (st->'claimed') ? ritual OR coalesce((st->'progress'->>ritual)::bigint,0)<def.goal THEN RAISE EXCEPTION 'ritual unavailable'; END IF;
 INSERT INTO magical_seal.progress_unlocks(player_id,code) VALUES(uid,'lifetime_'||ritual);
 r:=magical_seal.apply_currency_action(uid,req,'claim_lifetime',def.sp,0);
 UPDATE magical_seal.players SET total_xp=total_xp+def.xp WHERE id=uid RETURNING total_xp INTO total;
 r:=r||jsonb_build_object('ritual',ritual,'sphere_gain',def.sp,'xp_gain',def.xp,'total_xp',total::text);
 UPDATE magical_seal.actions SET input=inp,result=r WHERE player_id=uid AND request_id=req;
 RETURN r;
END $$;
-- Exact ranks, separated by metric. Pseudonyms do not expose Telegram IDs or UUIDs.
CREATE FUNCTION magical_seal.global_ranking(uid uuid,metric text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE r jsonb;
BEGIN
 IF metric IS NULL OR metric NOT IN ('seal','figures','generations') THEN RAISE EXCEPTION 'invalid metric'; END IF;
 IF NOT EXISTS(SELECT 1 FROM magical_seal.players WHERE id=uid AND total_xp>=30000) THEN RAISE EXCEPTION 'ranking locked'; END IF;
 WITH scores AS (
 SELECT p.id,CASE metric WHEN 'seal' THEN p.seal_units WHEN 'figures' THEN coalesce(f.n,0) ELSE coalesce(g.n,0) END AS score
 FROM magical_seal.players p
 LEFT JOIN (SELECT player_id,count(*) n FROM magical_seal.figures WHERE metric='figures' GROUP BY player_id) f ON f.player_id=p.id
 LEFT JOIN (SELECT player_id,count(*) n FROM magical_seal.actions WHERE metric='generations' AND action='seal_generation_staging' GROUP BY player_id) g ON g.player_id=p.id
 ), ranked AS (SELECT id,score,row_number() OVER(ORDER BY score DESC,id) AS position FROM scores)
 SELECT coalesce(jsonb_agg(jsonb_build_object('name','Player '||upper(substr(md5(id::text),1,10)),'score',score::text,'position',position,'is_me',id=uid) ORDER BY position),'[]'::jsonb) INTO r FROM ranked WHERE position<=20 OR id=uid;
 RETURN jsonb_build_object('metric',metric,'rows',r);
END $$;
REVOKE ALL ON FUNCTION magical_seal.lifetime_definitions(),magical_seal.lifetime_status(uuid),magical_seal.claim_lifetime(uuid,uuid,text),magical_seal.global_ranking(uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.lifetime_status(uuid),magical_seal.claim_lifetime(uuid,uuid,text),magical_seal.global_ranking(uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION magical_seal.visual_snapshot(uid uuid) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
SELECT magical_seal.server_snapshot(uid) || jsonb_build_object(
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

-- Server session is now the sole authority; legacy direct reads are no longer needed.
REVOKE SELECT ON ALL TABLES IN SCHEMA magical_seal FROM authenticated,anon;
COMMIT;
