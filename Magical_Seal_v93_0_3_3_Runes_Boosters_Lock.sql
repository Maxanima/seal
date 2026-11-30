-- Staging only; apply after 93.0.3.2. Trusted service only.
BEGIN;
CREATE TABLE magical_seal.player_runes (
 player_id uuid REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 rune_id integer CHECK(rune_id BETWEEN 1 AND 18),
 slot integer CHECK(slot BETWEEN 1 AND 3),
 PRIMARY KEY(player_id,rune_id), UNIQUE(player_id,slot)
);
CREATE TABLE magical_seal.player_boosters (
 player_id uuid REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 booster text CHECK(booster IN ('double_seal','xp_rush')),
 expires_at timestamptz NOT NULL, PRIMARY KEY(player_id,booster)
);
ALTER TABLE magical_seal.player_runes ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.player_boosters ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.player_runes,magical_seal.player_boosters FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON magical_seal.player_runes,magical_seal.player_boosters TO service_role;
CREATE FUNCTION magical_seal.rune_bonuses(p_player uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,magical_seal AS $$
 WITH r AS (SELECT coalesce(array_agg(rune_id),ARRAY[]::integer[]) ids FROM magical_seal.player_runes WHERE player_id=p_player AND slot IS NOT NULL AND EXISTS(SELECT 1 FROM magical_seal.players WHERE id=p_player AND total_xp>=1500)),
 b AS (SELECT ids, ARRAY(SELECT (SELECT coalesce(sum(CASE WHEN e IN (3) THEN (ARRAY[5,10,15])[((i-1)/6)+1] WHEN e=5 THEN ((i-1)/6)+1 ELSE 2*(((i-1)/6)+1) END),0)::integer FROM unnest(ids) i WHERE (i-1)%6+1=e) FROM generate_series(1,6) e ORDER BY e) v FROM r)
 SELECT jsonb_build_object('seal',least(12,v[1]+CASE WHEN ids @> ARRAY[1,7] THEN 1 ELSE 0 END),'xp',least(12,v[2]),'refund',least(30,v[3]),'mining',least(12,v[4]+CASE WHEN ids @> ARRAY[4,10] THEN 1 ELSE 0 END),'extra',least(6,v[5]),'discount',least(12,v[6]+CASE WHEN ids @> ARRAY[6,18] THEN 1 ELSE 0 END)) FROM b
$$;
-- Exact locked odds: sample three remaining figures; adjust each target by the fixed figure.
CREATE FUNCTION magical_seal.locked_reward_odds(p_player uuid,p_lock uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,magical_seal AS $$
DECLARE f magical_seal.figures%ROWTYPE; n bigint; den numeric; a numeric[]:=ARRAY[0,0,0]::numeric[]; b numeric[]:=ARRAY[0,0,0]::numeric[]; m numeric[]:=array_fill(0::numeric,ARRAY[9]); counts numeric[]:=array_fill(0::numeric,ARRAY[5]); r record; i integer;j integer;z integer; x integer;y integer; weighted numeric;
BEGIN
 IF p_lock IS NULL THEN RETURN magical_seal.reward_odds(p_player); END IF;
 SELECT * INTO f FROM magical_seal.figures WHERE player_id=p_player AND id=p_lock AND color='PRISMATIC' AND mastery_xp>=2750;
 IF NOT FOUND THEN RAISE EXCEPTION 'lock requires owned ascended figure'; END IF;
 SELECT count(*) INTO n FROM magical_seal.figures WHERE player_id=p_player AND id<>p_lock;
 IF n<3 THEN RAISE EXCEPTION 'insufficient figures'; END IF;
 den:=magical_seal.choose_small(n,3);
 FOR r IN SELECT shape,count(*) cnt FROM magical_seal.figures WHERE player_id=p_player GROUP BY shape LOOP
 FOR i IN 1..2 LOOP x:=i+2-(r.shape=f.shape)::integer; a[i+1]:=a[i+1]+magical_seal.choose_small(r.cnt-(r.shape=f.shape)::integer,x)*magical_seal.choose_small(n-r.cnt+(r.shape=f.shape)::integer,3-x); END LOOP; END LOOP;
 FOR r IN SELECT color,count(*) cnt FROM magical_seal.figures WHERE player_id=p_player GROUP BY color LOOP
 FOR j IN 1..2 LOOP y:=j+2-(r.color=f.color)::integer; b[j+1]:=b[j+1]+magical_seal.choose_small(r.cnt-(r.color=f.color)::integer,y)*magical_seal.choose_small(n-r.cnt+(r.color=f.color)::integer,3-y); END LOOP; END LOOP;
 a[1]:=den-a[2]-a[3]; b[1]:=den-b[2]-b[3];
 FOR r IN WITH pool AS (SELECT shape,color FROM magical_seal.figures WHERE player_id=p_player), s AS (SELECT shape,count(*)-(shape=f.shape)::integer cnt FROM pool GROUP BY shape), c AS (SELECT color,count(*)-(color=f.color)::integer cnt FROM pool GROUP BY color), joint AS (SELECT shape,color,count(*)-((shape=f.shape AND color=f.color)::integer) cnt FROM pool GROUP BY shape,color)
 SELECT s.shape,c.color,coalesce(joint.cnt,0) both_n,s.cnt-coalesce(joint.cnt,0) so,c.cnt-coalesce(joint.cnt,0) co,n-s.cnt-c.cnt+coalesce(joint.cnt,0) neither FROM s CROSS JOIN c LEFT JOIN joint ON joint.shape=s.shape AND joint.color=c.color LOOP
 FOR i IN 1..2 LOOP FOR j IN 1..2 LOOP x:=i+2-(r.shape=f.shape)::integer;y:=j+2-(r.color=f.color)::integer;
 FOR z IN 0..3 LOOP m[i*3+j+1]:=m[i*3+j+1]+magical_seal.choose_small(r.both_n,z)*magical_seal.choose_small(r.so,x-z)*magical_seal.choose_small(r.co,y-z)*magical_seal.choose_small(r.neither,3-x-y+z); END LOOP; END LOOP; END LOOP; END LOOP;
 FOR i IN 1..2 LOOP m[i*3+1]:=a[i+1]-m[i*3+2]-m[i*3+3]; END LOOP;
 FOR j IN 1..2 LOOP m[j+1]:=b[j+1]-m[3+j+1]-m[6+j+1]; END LOOP;
 m[1]:=a[1]-m[2]-m[3];
 FOR i IN 0..2 LOOP FOR j IN 0..2 LOOP counts[i+j+1]:=counts[i+j+1]+m[i*3+j+1]; END LOOP; END LOOP;
 IF EXISTS(SELECT 1 FROM unnest(counts) q WHERE q<0) OR (SELECT sum(q) FROM unnest(counts) q)<>den THEN RAISE EXCEPTION 'invalid odds'; END IF;
 weighted:=counts[2]*10000000+counts[3]*100000000+counts[4]*1000000000+counts[5]*10000000000;
 RETURN jsonb_build_object('counts',counts,'total',den,'weighted_units',weighted);
END $$;
-- UUID first 32 bits are random; rejection removes modulo bias.
CREATE FUNCTION magical_seal.roll_percent(p integer) RETURNS boolean LANGUAGE plpgsql VOLATILE SET search_path=pg_catalog AS $$
DECLARE v bigint; BEGIN IF p NOT BETWEEN 0 AND 100 OR p IS NULL THEN RAISE EXCEPTION 'invalid chance'; END IF;
 LOOP v:=('x'||left(gen_random_uuid()::text,8))::bit(32)::bigint; EXIT WHEN v<4294967200; END LOOP; RETURN v%100<p; END $$;
CREATE FUNCTION magical_seal.generate_seal_staging(p_player uuid,p_request uuid,p_lock uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path=pg_catalog,magical_seal AS $$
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
 UPDATE magical_seal.actions SET input=inp,result=res WHERE player_id=p_player AND request_id=p_request; RETURN res;
END $$;
CREATE OR REPLACE FUNCTION magical_seal.generate_seal_staging(p_player uuid,p_request uuid) RETURNS jsonb LANGUAGE sql VOLATILE SET search_path=pg_catalog,magical_seal AS $$ SELECT magical_seal.generate_seal_staging(p_player,p_request,NULL::uuid) $$;
REVOKE ALL ON FUNCTION magical_seal.rune_bonuses(uuid),magical_seal.locked_reward_odds(uuid,uuid),magical_seal.roll_percent(integer),magical_seal.generate_seal_staging(uuid,uuid,uuid),magical_seal.generate_seal_staging(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.rune_bonuses(uuid),magical_seal.locked_reward_odds(uuid,uuid),magical_seal.roll_percent(integer),magical_seal.generate_seal_staging(uuid,uuid,uuid),magical_seal.generate_seal_staging(uuid,uuid) TO service_role;
COMMIT;
