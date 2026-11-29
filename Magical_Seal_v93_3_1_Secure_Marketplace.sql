-- Staging only. Apply after v93.0.7.4. Server role only.
BEGIN;
ALTER TABLE magical_seal.figures ADD COLUMN market_reserved boolean NOT NULL DEFAULT false;
CREATE TABLE magical_seal.market_listings (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), figure_id uuid NOT NULL,
 seller uuid NOT NULL REFERENCES magical_seal.players(id), buyer uuid REFERENCES magical_seal.players(id),
 price_units bigint NOT NULL CHECK(price_units BETWEEN 100000000 AND 10000000000000000 AND price_units % 1000000=0),
 status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','sold','cancelled')),
 snapshot jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT now(), closed_at timestamptz,
 CHECK(buyer IS NULL OR buyer<>seller)
);
CREATE UNIQUE INDEX market_one_active ON magical_seal.market_listings(figure_id) WHERE status='active';
CREATE INDEX market_browse ON magical_seal.market_listings(price_units,id) WHERE status='active';
ALTER TABLE magical_seal.market_listings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.market_listings FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON magical_seal.market_listings TO service_role;
CREATE OR REPLACE FUNCTION magical_seal.reward_odds(p_player uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE n bigint; den numeric; a numeric[]:=ARRAY[0,0,0]::numeric[]; b numeric[]:=ARRAY[0,0,0]::numeric[]; m numeric[]:=array_fill(0::numeric,ARRAY[9]); counts numeric[]:=array_fill(0::numeric,ARRAY[5]); r record; i integer; j integer; z integer; weighted numeric;
BEGIN
 SELECT count(*) INTO n FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved;
 IF n<4 THEN RAISE EXCEPTION 'insufficient figures'; END IF;
 den:=magical_seal.choose_small(n,4);
 FOR r IN SELECT count(*) AS cnt FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved GROUP BY shape LOOP
 FOR i IN 1..2 LOOP a[i+1]:=a[i+1]+magical_seal.choose_small(r.cnt,i+2)*magical_seal.choose_small(n-r.cnt,2-i); END LOOP; END LOOP;
 FOR r IN SELECT count(*) AS cnt FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved GROUP BY color LOOP
 FOR i IN 1..2 LOOP b[i+1]:=b[i+1]+magical_seal.choose_small(r.cnt,i+2)*magical_seal.choose_small(n-r.cnt,2-i); END LOOP; END LOOP;
 a[1]:=den-a[2]-a[3]; b[1]:=den-b[2]-b[3];
 FOR r IN WITH f AS (SELECT shape,color FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved), s AS (SELECT shape,count(*) cnt FROM f GROUP BY shape), c AS (SELECT color,count(*) cnt FROM f GROUP BY color), joint AS (SELECT shape,color,count(*) cnt FROM f GROUP BY shape,color)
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
CREATE OR REPLACE FUNCTION magical_seal.sample_seal(p_player uuid,p_locked uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE figs jsonb; shapes text[]; colors text[]; n integer;
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 IF p_locked IS NOT NULL AND NOT EXISTS(SELECT 1 FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved AND id=p_locked) THEN RAISE EXCEPTION 'invalid locked figure'; END IF;
 WITH picked AS (
 SELECT f.id,f.shape,f.color,f.size,f.speed,f.direction FROM magical_seal.figures f WHERE f.player_id=p_player AND NOT f.market_reserved AND f.id IS DISTINCT FROM p_locked ORDER BY gen_random_uuid(), f.id LIMIT (CASE WHEN p_locked IS NULL THEN 4 ELSE 3 END)
 ), combined AS (
 SELECT * FROM picked UNION ALL SELECT f.id,f.shape,f.color,f.size,f.speed,f.direction FROM magical_seal.figures f WHERE f.player_id=p_player AND NOT f.market_reserved AND f.id=p_locked
 ) SELECT jsonb_agg(to_jsonb(combined) ORDER BY id),array_agg(shape ORDER BY id),array_agg(color ORDER BY id),count(*) INTO figs,shapes,colors,n FROM combined;
 IF n<>4 THEN RAISE EXCEPTION 'insufficient figures'; END IF;
 RETURN jsonb_build_object('figures',figs,'classification',magical_seal.seal_rarity(shapes,colors));
END $$;
CREATE OR REPLACE FUNCTION magical_seal.locked_reward_odds(p_player uuid,p_lock uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,magical_seal AS $$
DECLARE f magical_seal.figures%ROWTYPE; n bigint; den numeric; a numeric[]:=ARRAY[0,0,0]::numeric[]; b numeric[]:=ARRAY[0,0,0]::numeric[]; m numeric[]:=array_fill(0::numeric,ARRAY[9]); counts numeric[]:=array_fill(0::numeric,ARRAY[5]); r record; i integer;j integer;z integer; x integer;y integer; weighted numeric;
BEGIN
 IF p_lock IS NULL THEN RETURN magical_seal.reward_odds(p_player); END IF;
 SELECT * INTO f FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved AND id=p_lock AND color='PRISMATIC' AND mastery_xp>=2750;
 IF NOT FOUND THEN RAISE EXCEPTION 'lock requires owned ascended figure'; END IF;
 SELECT count(*) INTO n FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved AND id<>p_lock;
 IF n<3 THEN RAISE EXCEPTION 'insufficient figures'; END IF;
 den:=magical_seal.choose_small(n,3);
 FOR r IN SELECT shape,count(*) cnt FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved GROUP BY shape LOOP
 FOR i IN 1..2 LOOP x:=i+2-(r.shape=f.shape)::integer; a[i+1]:=a[i+1]+magical_seal.choose_small(r.cnt-(r.shape=f.shape)::integer,x)*magical_seal.choose_small(n-r.cnt+(r.shape=f.shape)::integer,3-x); END LOOP; END LOOP;
 FOR r IN SELECT color,count(*) cnt FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved GROUP BY color LOOP
 FOR j IN 1..2 LOOP y:=j+2-(r.color=f.color)::integer; b[j+1]:=b[j+1]+magical_seal.choose_small(r.cnt-(r.color=f.color)::integer,y)*magical_seal.choose_small(n-r.cnt+(r.color=f.color)::integer,3-y); END LOOP; END LOOP;
 a[1]:=den-a[2]-a[3]; b[1]:=den-b[2]-b[3];
 FOR r IN WITH pool AS (SELECT shape,color FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved), s AS (SELECT shape,count(*)-(shape=f.shape)::integer cnt FROM pool GROUP BY shape), c AS (SELECT color,count(*)-(color=f.color)::integer cnt FROM pool GROUP BY color), joint AS (SELECT shape,color,count(*)-((shape=f.shape AND color=f.color)::integer) cnt FROM pool GROUP BY shape,color)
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
CREATE OR REPLACE FUNCTION magical_seal.claim_mastery(p_player uuid,p_request uuid,p_figure uuid,p_kind text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE f magical_seal.figures%ROWTYPE; child magical_seal.figures%ROWTYPE; a magical_seal.actions%ROWTYPE; inp jsonb; res jsonb; rev bigint;
BEGIN
 IF p_request IS NULL OR p_kind IS NULL OR p_kind NOT IN ('resonance','awakening') THEN RAISE EXCEPTION 'invalid request'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 inp:=jsonb_build_object('figure',p_figure,'kind',p_kind);
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN IF a.action<>'claim_mastery' OR a.input<>inp THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN a.result; END IF;
 SELECT * INTO f FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved AND id=p_figure;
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
CREATE FUNCTION magical_seal.market_action(p_player uuid,p_request uuid,p_kind text,p_id uuid,p_price bigint DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE l magical_seal.market_listings%ROWTYPE; f magical_seal.figures%ROWTYPE; a magical_seal.actions%ROWTYPE; u magical_seal.players%ROWTYPE; inp jsonb; res jsonb; fee bigint; seller_request uuid;
BEGIN
 IF p_player IS NULL OR p_request IS NULL OR p_id IS NULL OR p_kind IS NULL OR p_kind NOT IN ('list','cancel','buy') THEN RAISE EXCEPTION 'invalid market request'; END IF;
 inp:=jsonb_build_object('kind',p_kind,'id',p_id,'price',p_price);
 -- Serialize marketplace actions; ordinary economy actions lock player rows.
 PERFORM pg_advisory_xact_lock(933001::bigint);
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN IF a.action<> 'market_'||p_kind OR a.input<>inp THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN a.result; END IF;
 IF p_kind='list' THEN
  SELECT * INTO u FROM magical_seal.players WHERE id=p_player FOR UPDATE;
  IF NOT FOUND OR u.total_xp<122500 THEN RAISE EXCEPTION 'level 50 required'; END IF;
  SELECT * INTO f FROM magical_seal.figures WHERE id=p_id AND player_id=p_player FOR UPDATE;
  IF NOT FOUND OR f.market_reserved OR f.ascended OR (f.color='PRISMATIC' AND f.mastery_xp>=2750) THEN RAISE EXCEPTION 'figure unavailable'; END IF;
  IF (SELECT count(*) FROM magical_seal.figures WHERE player_id=p_player AND NOT market_reserved)<=4 THEN RAISE EXCEPTION 'retain four figures'; END IF;
  INSERT INTO magical_seal.market_listings(figure_id,seller,price_units,snapshot) VALUES(f.id,p_player,p_price,to_jsonb(f)-'player_id'-'market_reserved') RETURNING * INTO l;
  UPDATE magical_seal.figures SET market_reserved=true WHERE id=f.id;
 ELSE
  SELECT * INTO l FROM magical_seal.market_listings WHERE id=p_id FOR UPDATE;
  IF NOT FOUND OR l.status<>'active' THEN RAISE EXCEPTION 'listing unavailable'; END IF;
  PERFORM id FROM magical_seal.players WHERE id IN (p_player,l.seller) ORDER BY id FOR UPDATE;
  SELECT * INTO u FROM magical_seal.players WHERE id=p_player;
  IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
  SELECT * INTO f FROM magical_seal.figures WHERE id=l.figure_id AND player_id=l.seller AND market_reserved FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'reservation missing'; END IF;
  IF p_kind='cancel' THEN
   IF l.seller<>p_player THEN RAISE EXCEPTION 'not seller'; END IF;
   UPDATE magical_seal.figures SET market_reserved=false WHERE id=f.id;
   UPDATE magical_seal.market_listings SET status='cancelled',closed_at=now() WHERE id=l.id RETURNING * INTO l;
  ELSE
   IF l.seller=p_player OR u.total_xp<122500 OR p_price IS DISTINCT FROM l.price_units OR (f.shape='octagram' AND NOT u.octagram) THEN RAISE EXCEPTION 'purchase not allowed'; END IF;
   IF EXISTS(SELECT 1 FROM magical_seal.figures WHERE player_id=p_player AND (shape,color,size,speed,direction)=(f.shape,f.color,f.size,f.speed,f.direction)) THEN RAISE EXCEPTION 'duplicate figure'; END IF;
   fee:=(l.price_units+19)/20;
   res:=magical_seal.apply_currency_action(p_player,p_request,'market_buy',0,-l.price_units);
   seller_request:=gen_random_uuid();
   PERFORM magical_seal.apply_currency_action(l.seller,seller_request,'market_sale',0,l.price_units-fee);
   UPDATE magical_seal.actions SET result=result||jsonb_build_object('listing_id',l.id,'fee_units',fee::text) WHERE player_id=l.seller AND request_id=seller_request;
   UPDATE magical_seal.figures SET player_id=p_player,market_reserved=false WHERE id=f.id;
   UPDATE magical_seal.market_listings SET status='sold',buyer=p_player,closed_at=now() WHERE id=l.id RETURNING * INTO l;
  END IF;
 END IF;
 res:=coalesce(res,'{}'::jsonb)||jsonb_build_object('listing',to_jsonb(l)||jsonb_build_object('price_units',l.price_units::text),'fee_units',coalesce(fee,0)::text);
 IF p_kind='buy' THEN UPDATE magical_seal.actions SET input=inp,result=res WHERE player_id=p_player AND request_id=p_request;
 ELSE
  UPDATE magical_seal.players SET revision=revision+1 WHERE id=p_player;
  INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(p_player,p_request,'market_'||p_kind,inp,res);
 END IF;
 RETURN res;
END $$;
REVOKE ALL ON FUNCTION magical_seal.market_action(uuid,uuid,text,uuid,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.market_action(uuid,uuid,text,uuid,bigint) TO service_role;
COMMIT;
