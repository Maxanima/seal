-- Staging migration. Requires v93.0.6.1 and prior migrations.
-- UTC periods; generation attempts count gross sphere spend, even when refunded.
BEGIN;
CREATE INDEX ritual_action_lookup ON magical_seal.actions(player_id,action,created_at);
CREATE TABLE magical_seal.ritual_claims(
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 ritual text NOT NULL CHECK(ritual IN ('dq1','dq2','dq3','wq1','wq2','wq3','wq4')),
 period_start date NOT NULL,
 request_id uuid NOT NULL,
 PRIMARY KEY(player_id,ritual,period_start),
 FOREIGN KEY(player_id,request_id) REFERENCES magical_seal.actions(player_id,request_id)
);
ALTER TABLE magical_seal.ritual_claims ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.ritual_claims FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON magical_seal.ritual_claims TO service_role;
CREATE FUNCTION magical_seal.ritual_status(p_player uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE ts timestamp:=statement_timestamp() AT TIME ZONE 'UTC'; d date; w date; dg bigint; dr bigint; wg bigint; wr bigint; wm bigint; xp numeric; claims jsonb;
BEGIN
 SELECT total_xp INTO xp FROM magical_seal.players WHERE id=p_player;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 d:=ts::date; w:=date_trunc('week',ts)::date;
 SELECT count(*) FILTER(WHERE created_at>=d::timestamp AT TIME ZONE 'UTC'),
 count(*) FILTER(WHERE created_at>=d::timestamp AT TIME ZONE 'UTC' AND result->'classification'->>'rarity' IN ('rare','mythic','legendary','ethereal')),
 count(*),count(*) FILTER(WHERE result->'classification'->>'rarity' IN ('rare','mythic','legendary','ethereal'))
 INTO dg,dr,wg,wr FROM magical_seal.actions WHERE player_id=p_player AND action='seal_generation_staging' AND created_at>=w::timestamp AT TIME ZONE 'UTC' AND created_at<(d+1)::timestamp AT TIME ZONE 'UTC';
 SELECT count(*) INTO wm FROM magical_seal.actions WHERE player_id=p_player AND action='mining' AND created_at>=w::timestamp AT TIME ZONE 'UTC' AND created_at<(d+1)::timestamp AT TIME ZONE 'UTC';
 SELECT coalesce(jsonb_agg(ritual ORDER BY ritual),'[]'::jsonb) INTO claims FROM magical_seal.ritual_claims WHERE player_id=p_player AND ((ritual LIKE 'dq%' AND period_start=d) OR (ritual LIKE 'wq%' AND period_start=w));
 RETURN jsonb_build_object('unlocked',xp>=600,'day',d,'week',w,'claimed',claims,'progress',jsonb_build_object('dq1',dg,'dq2',dr,'dq3',dg,'wq1',wg,'wq2',wr,'wq3',wm,'wq4',(wg>=100)::int+(wr>=10)::int+(wm>=7)::int));
END $$;
CREATE FUNCTION magical_seal.claim_ritual(p_player uuid,p_request uuid,p_ritual text,p_period date) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE a magical_seal.actions%ROWTYPE; st jsonb; inp jsonb; res jsonb; goal int; sp int; xp int; period date; total numeric;
BEGIN
 IF p_player IS NULL OR p_request IS NULL OR p_period IS NULL OR p_ritual IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 inp:=jsonb_build_object('ritual',p_ritual,'period',p_period);
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN
 IF a.action<>'claim_ritual' OR a.input IS DISTINCT FROM inp THEN RAISE EXCEPTION 'request conflict'; END IF;
 RETURN a.result; END IF;
 SELECT v.goal,v.sp,v.xp INTO goal,sp,xp FROM (VALUES ('dq1',15,6,20),('dq2',2,10,35),('dq3',30,8,25),('wq1',100,20,100),('wq2',10,25,150),('wq3',7,25,100),('wq4',3,30,0)) v(id,goal,sp,xp) WHERE v.id=p_ritual;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown ritual'; END IF;
 st:=magical_seal.ritual_status(p_player);
 IF NOT (st->>'unlocked')::boolean THEN RAISE EXCEPTION 'rituals locked'; END IF;
 period:=(st->>(CASE WHEN p_ritual LIKE 'dq%' THEN 'day' ELSE 'week' END))::date;
 IF period<>p_period THEN RAISE EXCEPTION 'period expired'; END IF;
 IF (st->'claimed') ? p_ritual THEN RAISE EXCEPTION 'already claimed'; END IF;
 IF (st->'progress'->>p_ritual)::bigint<goal THEN RAISE EXCEPTION 'ritual incomplete'; END IF;
 res:=magical_seal.apply_currency_action(p_player,p_request,'claim_ritual',sp,0);
 UPDATE magical_seal.players SET total_xp=total_xp+xp WHERE id=p_player RETURNING total_xp INTO total;
 INSERT INTO magical_seal.ritual_claims VALUES(p_player,p_ritual,period,p_request);
 res:=res||jsonb_build_object('ritual',p_ritual,'period',period,'xp_gain',xp,'sphere_gain',sp,'total_xp',total::text,'ritual_status',magical_seal.ritual_status(p_player));
 UPDATE magical_seal.actions SET input=inp,result=res WHERE player_id=p_player AND request_id=p_request;
 RETURN res;
END $$;
REVOKE ALL ON FUNCTION magical_seal.ritual_status(uuid),magical_seal.claim_ritual(uuid,uuid,text,date) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.ritual_status(uuid),magical_seal.claim_ritual(uuid,uuid,text,date) TO service_role;
COMMIT;
