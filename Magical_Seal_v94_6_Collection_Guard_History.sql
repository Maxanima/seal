-- Beta: require five available figures; persistent last-five rarity history.
BEGIN;
CREATE OR REPLACE FUNCTION magical_seal.generate_seal_staging(p_player uuid, p_request uuid, p_lock uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'magical_seal'
AS $function$
DECLARE p magical_seal.players%ROWTYPE; a magical_seal.actions%ROWTYPE; odds jsonb; sample jsonb; b jsonb; inp jsonb; res jsonb; currency_result jsonb; units bigint; delta bigint; refund boolean; extra boolean; xp_gain numeric; t timestamptz; dbl boolean; rush boolean;
BEGIN
 IF p_player IS NULL OR p_request IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 SELECT * INTO p FROM magical_seal.players WHERE id=p_player FOR UPDATE; IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 inp:=jsonb_build_object('lock',p_lock);
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN IF a.action<>'seal_generation_staging' OR (a.input<>inp AND NOT(p_lock IS NULL AND a.input='{}'::jsonb)) THEN RAISE EXCEPTION 'request id conflict'; END IF; RETURN a.result; END IF;
 IF (SELECT count(*) FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved)<=4 THEN RAISE EXCEPTION 'Open a Figure Case first: at least five available figures required' USING ERRCODE='22023'; END IF;
 IF p.spheres<1 THEN RAISE EXCEPTION 'insufficient spheres'; END IF;
 odds:=magical_seal.locked_reward_odds(p_player,p_lock); sample:=magical_seal.sample_seal(p_player,p_lock); b:=magical_seal.rune_bonuses(p_player); t:=clock_timestamp();
 SELECT EXISTS(SELECT 1 FROM magical_seal.player_boosters WHERE player_id=p_player AND booster='double_seal' AND expires_at>t), EXISTS(SELECT 1 FROM magical_seal.player_boosters WHERE player_id=p_player AND booster='xp_rush' AND expires_at>t) INTO dbl,rush;
 units:=floor(magical_seal.capped_reward((sample->'classification'->>'base_seal_units')::bigint,odds)::numeric*(100+(b->>'seal')::integer)/100*CASE WHEN dbl THEN 2 ELSE 1 END)::bigint;
 refund:=magical_seal.roll_percent((b->>'refund')::integer); extra:=magical_seal.roll_percent((b->>'extra')::integer); delta:=-1+refund::integer+extra::integer;
 xp_gain:=10*(100+(b->>'xp')::integer)::numeric/100*CASE WHEN rush THEN 3 ELSE 1 END;
 IF delta=0 AND units=0 THEN
 UPDATE magical_seal.players SET revision=revision+1 WHERE id=p_player RETURNING * INTO p;
 currency_result:=jsonb_build_object('request_id',p_request,'spheres',p.spheres::text,'seal_units',p.seal_units::text,'revision',p.revision::text);
 INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(p_player,p_request,'seal_generation_staging',inp,currency_result);
 ELSE currency_result:=magical_seal.apply_currency_action(p_player,p_request,'seal_generation_staging',delta,units); END IF;
 UPDATE magical_seal.players SET total_xp=total_xp+xp_gain WHERE id=p_player RETURNING * INTO p;
 res:=sample||currency_result||jsonb_build_object('awarded_seal_units',units::text,'reward_odds',odds,'refund',refund,'extra_sphere',extra,'xp_gain',xp_gain,'total_xp',p.total_xp::text,'lock',p_lock);
 res:=res||magical_seal.award_figure_mastery(p_player,sample);
 res:=res||magical_seal.award_daily_seal(p_player,p_request,sample);
 UPDATE magical_seal.actions SET input=inp,result=res WHERE player_id=p_player AND request_id=p_request RETURNING result INTO res; RETURN res;
END $function$;
CREATE OR REPLACE FUNCTION magical_seal.visual_snapshot_main(uid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'magical_seal'
AS $function$
SELECT magical_seal.server_snapshot(uid) || jsonb_build_object(
 'referral',magical_seal.referral_status(uid),'move_shop',magical_seal.move_shop(uid),
 'lifetime',magical_seal.lifetime_status(uid), 'rituals',magical_seal.ritual_status(uid), 'daily_seal',magical_seal.daily_seal_status(uid),
 'mining',coalesce((SELECT to_jsonb(m)-'player_id' FROM magical_seal.mining_state m WHERE player_id=uid),'{}'::jsonb),
 'mine_at',(SELECT available_at FROM magical_seal.cooldowns WHERE player_id=uid AND action='mining'),
 'streak',coalesce((SELECT to_jsonb(s)-'player_id' FROM magical_seal.daily_streak s WHERE player_id=uid),'{}'::jsonb),
 'milestones',coalesce((SELECT jsonb_agg(day_count) FROM magical_seal.streak_milestones WHERE player_id=uid),'[]'::jsonb),
 'unlocks',coalesce((SELECT jsonb_agg(code) FROM magical_seal.progress_unlocks WHERE player_id=uid),'[]'::jsonb),
 'runes',coalesce((SELECT jsonb_agg(to_jsonb(r)-'player_id') FROM magical_seal.player_runes r WHERE player_id=uid),'[]'::jsonb),
 'boosters',coalesce((SELECT jsonb_agg(to_jsonb(b)-'player_id') FROM magical_seal.player_boosters b WHERE player_id=uid AND expires_at>now()),'[]'::jsonb),
 'stats',(SELECT jsonb_build_object('total',count(*),'rare',count(*) FILTER(WHERE result#>>'{classification,rarity}'='rare'),'mythic',count(*) FILTER(WHERE result#>>'{classification,rarity}'='mythic'),'legendary',count(*) FILTER(WHERE result#>>'{classification,rarity}'='legendary'),'ethereal',count(*) FILTER(WHERE result#>>'{classification,rarity}'='ethereal')) FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging'),
 'protocol',coalesce((SELECT jsonb_agg(to_jsonb(a) ORDER BY created_at DESC,request_id DESC) FROM (SELECT action,created_at,request_id FROM magical_seal.actions WHERE player_id=uid ORDER BY created_at DESC,request_id DESC LIMIT 30) a),'[]'::jsonb)) || jsonb_build_object('gallery',coalesce((
 SELECT jsonb_agg(jsonb_build_object('request_id',g.request_id,'rarity',g.result#>>'{classification,rarity}','figures',g.result->'figures','created_at',g.created_at) ORDER BY g.created_at DESC,g.request_id DESC)
 FROM (SELECT request_id,result,created_at FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging' AND result#>>'{classification,rarity}' IN ('rare','mythic','legendary','ethereal') ORDER BY created_at DESC,request_id DESC LIMIT 10) g
 ),'[]'::jsonb),'seal_history',coalesce((SELECT jsonb_agg(h.rarity ORDER BY h.created_at DESC,h.request_id DESC) FROM (SELECT result#>>'{classification,rarity}' AS rarity,created_at,request_id FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging' AND result#>>'{classification,rarity}' IN ('common','rare','mythic','legendary','ethereal') ORDER BY created_at DESC,request_id DESC LIMIT 5) h),'[]'::jsonb));
$function$;
COMMIT;
