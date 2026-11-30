BEGIN;
-- Gallery keeps the latest 10 non-common seals. Curator unlocks permanently after 5 successful non-common generations.
CREATE OR REPLACE FUNCTION magical_seal.refresh_progress(p_player uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'magical_seal'
AS $function$
DECLARE n bigint; rare bigint; mythic bigint; legendary bigint; ethereal bigint; chain bigint; mines bigint; runes bigint; slots bigint; shapes bigint; figs bigint; prism bigint; asc_n bigint; asc_shapes bigint; mastery bigint; streak bigint; gain bigint; unlocked jsonb; total numeric;
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT count(*),count(*) FILTER(WHERE result->'classification'->>'rarity'='rare'),count(*) FILTER(WHERE result->'classification'->>'rarity'='mythic'),count(*) FILTER(WHERE result->'classification'->>'rarity'='legendary'),count(*) FILTER(WHERE result->'classification'->>'rarity'='ethereal') INTO n,rare,mythic,legendary,ethereal FROM magical_seal.actions WHERE player_id=p_player AND action='seal_generation_staging';
 SELECT coalesce(max(c),0) INTO chain FROM (SELECT count(*) FILTER(WHERE rarity IN ('rare','mythic','legendary','ethereal')) c FROM (SELECT rarity,sum(CASE WHEN rarity IN ('rare','mythic','legendary','ethereal') THEN 0 ELSE 1 END) OVER(ORDER BY created_at,request_id) grp FROM (SELECT created_at,request_id,result->'classification'->>'rarity' rarity FROM magical_seal.actions WHERE player_id=p_player AND action='seal_generation_staging') q) t GROUP BY grp) u;
 SELECT count(*) INTO mines FROM magical_seal.actions WHERE player_id=p_player AND action='mining';
 SELECT count(*),count(slot) INTO runes,slots FROM magical_seal.player_runes WHERE player_id=p_player;
 SELECT count(*),count(DISTINCT shape),count(DISTINCT shape) FILTER(WHERE color='PRISMATIC'),count(*) FILTER(WHERE color='PRISMATIC' AND mastery_xp>=2750),count(DISTINCT shape) FILTER(WHERE color='PRISMATIC' AND mastery_xp>=2750),count(*) FILTER(WHERE mastery_xp>=500) INTO figs,shapes,prism,asc_n,asc_shapes,mastery FROM magical_seal.figures WHERE player_id=p_player;
 SELECT coalesce((SELECT best FROM magical_seal.daily_streak WHERE player_id=p_player),0) INTO streak;
 WITH eligible(code,xp,ok) AS (VALUES
 ('cx_rare',10,rare>=1),
 ('cx_mythic',25,mythic>=1),
 ('cx_legendary',100,legendary>=1),
 ('cx_ethereal',500,ethereal>=1),
 ('cx_100',30,n>=100),
 ('cx_500',100,n>=500),
 ('cx_chain5',20,chain>=5),
 ('cx_chain15',80,chain>=15),
 ('cx_miner',30,mines>=5),
 ('cx_runes3',20,runes>=3),
 ('cx_runes9',60,runes>=9),
 ('cx_allslots',40,slots=3),
 ('cx_figs4',40,shapes>=4),
 ('cx_figs8',200,shapes>=8),
 ('ach_mastery5',0,mastery>=1),
 ('ach_prism8',0,prism>=8),
 ('ach_collection100',0,figs>=100),
 ('ach_ascension',0,asc_n>=1),
 ('ach_binder',0,asc_n>=2),
 ('ach_transcendent',0,asc_shapes>=8),
 ('ach_gallery5',0,rare+mythic+legendary+ethereal>=5),
 ('ach_first',0,n>=1),
 ('ach_rare',0,rare>=1),
 ('ach_mythic',0,mythic>=1),
 ('ach_legendary',0,legendary>=1),
 ('ach_ethereal',0,ethereal>=1),
 ('ach_chain10',0,chain>=10),
 ('ach_collector',0,runes>=6),
 ('ach_attuned',0,slots=3),
 ('ach_login7',0,streak>=7),
 ('ach_login30',0,streak>=30),
 ('ach_fig4',0,shapes>=4),
 ('ach_fig8',0,shapes>=8),
 ('ach_mine10',0,mines>=10),
 ('ach_mine50',0,mines>=50),
 ('ach_mine100',0,mines>=100),
 ('ach_mine250',0,mines>=250),
 ('ach_mine500',0,mines>=500),
 ('ach_mine1000',0,mines>=1000)), inserted AS (
 INSERT INTO magical_seal.progress_unlocks(player_id,code) SELECT p_player,e.code FROM eligible e WHERE e.ok ON CONFLICT DO NOTHING RETURNING code)
 SELECT coalesce(sum(e.xp),0),coalesce(jsonb_agg(i.code),'[]'::jsonb) INTO gain,unlocked FROM inserted i JOIN eligible e ON e.code=i.code;
 UPDATE magical_seal.players SET total_xp=total_xp+gain,revision=revision+1 WHERE id=p_player AND jsonb_array_length(unlocked)>0;
 SELECT total_xp INTO total FROM magical_seal.players WHERE id=p_player;
 RETURN jsonb_build_object('new_unlocks',unlocked,'codex_xp',gain,'total_xp',total::text);
END $function$;
COMMIT;
