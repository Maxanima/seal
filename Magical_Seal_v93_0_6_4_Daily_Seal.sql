-- Staging only; requires migrations through 93.0.6.3.
BEGIN;
CREATE TABLE magical_seal.daily_seal_claims(
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 day date NOT NULL, generation_id uuid NOT NULL, reward_id uuid NOT NULL,
 PRIMARY KEY(player_id,day), UNIQUE(player_id,generation_id),
 FOREIGN KEY(player_id,generation_id) REFERENCES magical_seal.actions(player_id,request_id),
 FOREIGN KEY(player_id,reward_id) REFERENCES magical_seal.actions(player_id,request_id)
);
ALTER TABLE magical_seal.daily_seal_claims ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.daily_seal_claims FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON magical_seal.daily_seal_claims TO service_role;
-- Original eight shapes, stable UTC target, independent of secret unlock.
CREATE FUNCTION magical_seal.daily_seal_target(p_day date) RETURNS text[]
LANGUAGE plpgsql IMMUTABLE STRICT SET search_path=pg_catalog AS $$
DECLARE shapes text[]:=ARRAY['circle','triangle','compass','star','pentagon','ring','tri','diamond'];
 seed bigint; a int; b int; v bigint; label text;
BEGIN
 label:=(ARRAY['Sun','Mon','Tue','Wed','Thu','Fri','Sat'])[extract(dow FROM p_day)::int+1]||' '||
 (ARRAY['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'])[extract(month FROM p_day)::int]||' '||to_char(p_day,'DD YYYY');
 SELECT sum(ascii(substr(label,i,1))) INTO seed FROM generate_series(1,length(label)) i;
 v:=seed # (seed >> 5) # (seed << 13); a:=((v%1000)*8/1000)::int;
 seed:=seed*2; v:=seed # (seed >> 5) # (seed << 13); b:=((v%1000)*7/1000)::int;
 IF b>=a THEN b:=b+1; END IF;
 RETURN ARRAY[shapes[a+1],shapes[a+1],shapes[a+1],shapes[b+1]];
END $$;
CREATE FUNCTION magical_seal.daily_seal_status(p_player uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,magical_seal AS $$
 SELECT jsonb_build_object('day',d,'shapes',magical_seal.daily_seal_target(d),'completed',EXISTS(SELECT 1 FROM magical_seal.daily_seal_claims WHERE player_id=p_player AND day=d)) FROM (SELECT (now() AT TIME ZONE 'UTC')::date d) q;
$$;
CREATE FUNCTION magical_seal.award_daily_seal(p_player uuid,p_generation uuid,p_sample jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE d date; target text[]; actual text[]; expected text[]; rid uuid; r jsonb; xp numeric;
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 SELECT (created_at AT TIME ZONE 'UTC')::date INTO STRICT d FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_generation AND action='seal_generation_staging';
 target:=magical_seal.daily_seal_target(d);
 SELECT array_agg(f->>'shape' ORDER BY f->>'shape') INTO actual FROM jsonb_array_elements(p_sample->'figures') f;
 SELECT array_agg(s ORDER BY s) INTO expected FROM unnest(target) s;
 IF actual IS DISTINCT FROM expected OR EXISTS(SELECT 1 FROM magical_seal.daily_seal_claims WHERE player_id=p_player AND day=d) THEN
 RETURN jsonb_build_object('daily_seal',magical_seal.daily_seal_status(p_player),'daily_seal_awarded',false); END IF;
 rid:=gen_random_uuid();
 r:=magical_seal.apply_currency_action(p_player,rid,'daily_seal_reward',30,0);
 UPDATE magical_seal.players SET total_xp=total_xp+200 WHERE id=p_player RETURNING total_xp INTO xp;
 INSERT INTO magical_seal.daily_seal_claims VALUES(p_player,d,p_generation,rid);
 UPDATE magical_seal.actions SET result=result||jsonb_build_object('xp_gain',200,'total_xp',xp::text,'generation_id',p_generation) WHERE player_id=p_player AND request_id=rid;
 RETURN jsonb_build_object('spheres',r->>'spheres','revision',r->>'revision','total_xp',xp::text,'daily_seal',magical_seal.daily_seal_status(p_player),'daily_seal_awarded',true,'daily_seal_spheres',30,'daily_seal_xp',200);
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
 res:=res||magical_seal.award_daily_seal(p_player,p_request,sample);
 UPDATE magical_seal.actions SET input=inp,result=res WHERE player_id=p_player AND request_id=p_request RETURNING result INTO res; RETURN res;
END $$;
REVOKE ALL ON FUNCTION magical_seal.daily_seal_target(date),magical_seal.daily_seal_status(uuid),magical_seal.award_daily_seal(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.daily_seal_target(date),magical_seal.daily_seal_status(uuid),magical_seal.award_daily_seal(uuid,uuid,jsonb) TO service_role;
COMMIT;
