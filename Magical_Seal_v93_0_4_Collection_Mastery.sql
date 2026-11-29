-- v93.0.4 staging migration; after v93.0.3.3. Never apply to production untested.
BEGIN;
CREATE TABLE magical_seal.ascension_keys (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 origin uuid NOT NULL, shape text NOT NULL, obtained_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(player_id,origin)
);
ALTER TABLE magical_seal.ascension_keys ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.ascension_keys FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON magical_seal.ascension_keys TO service_role;
GRANT SELECT ON magical_seal.ascension_keys TO authenticated;
CREATE POLICY own_read ON magical_seal.ascension_keys FOR SELECT TO authenticated USING (player_id=(SELECT auth.uid()));
ALTER TABLE magical_seal.figures ADD COLUMN seals_generated bigint NOT NULL DEFAULT 0 CHECK(seals_generated>=0);
ALTER TABLE magical_seal.figures ADD COLUMN rarity_history jsonb NOT NULL DEFAULT '{}'::jsonb;
CREATE FUNCTION magical_seal.mastery_level(x numeric) RETURNS integer LANGUAGE sql IMMUTABLE STRICT SET search_path=pg_catalog AS $$
 SELECT count(*)::integer FROM unnest(ARRAY[0,50,150,300,500,750,1100,1550,2100,2750]) t WHERE t<=x
$$;
CREATE FUNCTION magical_seal.award_figure_mastery(p_player uuid,p_sample jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE ids uuid[]; rarity text; gain numeric; n integer; changed jsonb;
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT array_agg(DISTINCT (f->>'id')::uuid) INTO ids FROM jsonb_array_elements(p_sample->'figures') f;
 IF cardinality(ids) IS DISTINCT FROM 4 OR (SELECT count(*) FROM magical_seal.figures WHERE player_id=p_player AND id=ANY(ids))<>4 THEN RAISE EXCEPTION 'invalid figures'; END IF;
 rarity:=p_sample->'classification'->>'rarity';
 gain:=CASE rarity WHEN 'common' THEN 1 WHEN 'rare' THEN 2 WHEN 'mythic' THEN 3 WHEN 'legendary' THEN 5 WHEN 'ethereal' THEN 10 END;
 IF gain IS NULL THEN RAISE EXCEPTION 'invalid rarity'; END IF;
 SELECT count(*) INTO n FROM magical_seal.figures WHERE player_id=p_player;
 gain:=gain*greatest(1,n::numeric/20);
 WITH u AS (UPDATE magical_seal.figures SET mastery_xp=least(2750,mastery_xp+gain), ascended=(color='PRISMATIC' AND mastery_xp+gain>=2750), seals_generated=seals_generated+1, rarity_history=jsonb_set(rarity_history,ARRAY[rarity],to_jsonb(coalesce((rarity_history->>rarity)::bigint,0)+1)) WHERE player_id=p_player AND id=ANY(ids) RETURNING id,mastery_xp,ascended)
 SELECT jsonb_agg(to_jsonb(u)) INTO changed FROM u;
 INSERT INTO magical_seal.ascension_keys(player_id,origin,shape) SELECT player_id,id,shape FROM magical_seal.figures WHERE player_id=p_player AND id=ANY(ids) AND ascended ON CONFLICT DO NOTHING;
 RETURN jsonb_build_object('figure_mastery',changed,'figure_mastery_gain',gain);
END $$;
CREATE FUNCTION magical_seal.claim_mastery(p_player uuid,p_request uuid,p_figure uuid,p_kind text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE f magical_seal.figures%ROWTYPE; child magical_seal.figures%ROWTYPE; a magical_seal.actions%ROWTYPE; inp jsonb; res jsonb; rev bigint;
BEGIN
 IF p_request IS NULL OR p_kind IS NULL OR p_kind NOT IN ('resonance','awakening') THEN RAISE EXCEPTION 'invalid request'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 inp:=jsonb_build_object('figure',p_figure,'kind',p_kind);
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN IF a.action<>'claim_mastery' OR a.input<>inp THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN a.result; END IF;
 SELECT * INTO f FROM magical_seal.figures WHERE player_id=p_player AND id=p_figure;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown figure'; END IF;
 IF (p_kind='resonance' AND (f.mastery_xp<500 OR f.resonance_claimed)) OR (p_kind='awakening' AND (f.mastery_xp<2750 OR f.awakening_claimed)) THEN RAISE EXCEPTION 'reward unavailable'; END IF;
 INSERT INTO magical_seal.figures(player_id,shape,color,size,speed,direction)
 SELECT p_player,f.shape,c,s,v,d FROM unnest(CASE WHEN p_kind='awakening' THEN ARRAY['PRISMATIC'] ELSE ARRAY['#39FF14','#00FFCC','#00E5FF','#FFD300','#FF4500','#FF1744','#8A2BE2','#1E90FF'] END) c CROSS JOIN unnest(ARRAY[110,140,170,200,225]) s CROSS JOIN unnest(ARRAY[1,3,5]) v CROSS JOIN unnest(ARRAY[-1,1]) d
 WHERE NOT EXISTS(SELECT 1 FROM magical_seal.figures q WHERE q.player_id=p_player AND q.shape=f.shape AND q.color=c AND q.size=s AND q.speed=v AND q.direction=d)
 ORDER BY gen_random_uuid() LIMIT 1 RETURNING * INTO child;
 IF NOT FOUND THEN RAISE EXCEPTION 'reward pool exhausted'; END IF;
 UPDATE magical_seal.figures SET resonance_claimed=resonance_claimed OR p_kind='resonance', awakening_claimed=awakening_claimed OR p_kind='awakening' WHERE id=f.id;
 UPDATE magical_seal.players SET revision=revision+1 WHERE id=p_player RETURNING revision INTO rev;
 res:=jsonb_build_object('figure',to_jsonb(child),'kind',p_kind,'source',f.id,'revision',rev::text);
 INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(p_player,p_request,'claim_mastery',inp,res);
 RETURN res;
END $$;
CREATE OR REPLACE FUNCTION magical_seal.generate_seal_staging(p_player uuid,p_request uuid,p_lock uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path=pg_catalog,magical_seal AS $$
DECLARE p magical_seal.players%ROWTYPE; a magical_seal.actions%ROWTYPE; odds jsonb; sample jsonb; b jsonb; inp jsonb; res jsonb; currency_result jsonb; units bigint; delta bigint; refund boolean; extra boolean; xp_gain numeric; t timestamptz; dbl boolean; rush boolean;
BEGIN
 IF p_player IS NULL OR p_request IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 SELECT * INTO p FROM magical_seal.players WHERE id=p_player FOR UPDATE; IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 inp:=jsonb_build_object('lock',p_lock);
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN IF a.action<>'seal_generation_staging' OR (a.input<>inp AND NOT(p_lock IS NULL AND a.input='{}'::jsonb)) THEN RAISE EXCEPTION 'request id conflict'; END IF; RETURN a.result; END IF;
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
 UPDATE magical_seal.actions SET input=inp,result=res WHERE player_id=p_player AND request_id=p_request; RETURN res;
END $$;
REVOKE ALL ON FUNCTION magical_seal.mastery_level(numeric),magical_seal.award_figure_mastery(uuid,jsonb),magical_seal.claim_mastery(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.mastery_level(numeric),magical_seal.award_figure_mastery(uuid,jsonb),magical_seal.claim_mastery(uuid,uuid,uuid,text) TO service_role;
COMMIT;
