-- Staging migration; requires v93.0.2. Server-only, UTC calendar.
BEGIN;
CREATE TABLE magical_seal.daily_streak (
 player_id uuid PRIMARY KEY REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 streak bigint NOT NULL DEFAULT 0 CHECK(streak>=0),
 best bigint NOT NULL DEFAULT 0 CHECK(best>=streak),
 last_claim date, continuity_day date,
 CHECK(last_claim IS NULL OR continuity_day>=last_claim)
);
CREATE TABLE magical_seal.streak_milestones (
 player_id uuid REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 day_count integer CHECK(day_count IN (14,30,90,100,180,365,730)),
 PRIMARY KEY(player_id,day_count)
);
ALTER TABLE magical_seal.daily_streak ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.streak_milestones ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.daily_streak,magical_seal.streak_milestones FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON magical_seal.daily_streak,magical_seal.streak_milestones TO service_role;
CREATE FUNCTION magical_seal.daily_reward_action(p_player uuid,p_request uuid,p_mode text) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE s magical_seal.daily_streak%ROWTYPE; pl magical_seal.players%ROWTYPE; a magical_seal.actions%ROWTYPE;
 today date; n bigint; idx integer; m integer; gift bigint:=0; item_name text; item_delta bigint:=0; r jsonb; gap integer;
BEGIN
 IF p_player IS NULL OR p_request IS NULL OR p_mode IS NULL OR p_mode NOT IN ('claim','restart','freeze','milestone') THEN RAISE EXCEPTION 'invalid request'; END IF;
 SELECT * INTO pl FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN
  IF a.action IS DISTINCT FROM 'daily_'||p_mode THEN RAISE EXCEPTION 'request conflict'; END IF;
  RETURN a.result;
 END IF;
 today:=(clock_timestamp() AT TIME ZONE 'UTC')::date;
 INSERT INTO magical_seal.daily_streak(player_id) VALUES(p_player) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM magical_seal.daily_streak WHERE player_id=p_player FOR UPDATE;
 gap:=today-s.continuity_day;
 IF gap<0 THEN RAISE EXCEPTION 'clock regression'; END IF;
 IF gap>2 THEN s.streak:=0; END IF;
 IF p_mode IN ('claim','restart') THEN
  IF s.last_claim=today THEN RAISE EXCEPTION 'already claimed'; END IF;
  IF gap=2 AND s.streak>0 AND p_mode='claim' THEN RAISE EXCEPTION 'restore or restart required'; END IF;
  IF gap IS NULL OR gap>=2 THEN s.streak:=0; END IF;
  n:=s.streak+1; idx:=((n-1)%7)::integer+1;
  gift:=(ARRAY[5,10,0,20,0,10,50])[idx];
  IF idx IN (3,6,7) THEN item_name:='figure_case'; item_delta:=1;
  ELSIF idx=5 THEN item_name:='rune_chest'; item_delta:=1; END IF;
  s.streak:=n; s.best:=greatest(s.best,n); s.last_claim:=today; s.continuity_day:=today;
 ELSIF p_mode='freeze' THEN
  IF gap IS DISTINCT FROM 2 OR s.streak=0 THEN RAISE EXCEPTION 'freeze unavailable'; END IF;
  UPDATE magical_seal.inventory SET quantity=quantity-1 WHERE player_id=p_player AND item='chrono_crystal' AND quantity>0;
  IF NOT FOUND THEN RAISE EXCEPTION 'no chrono crystal'; END IF;
  s.continuity_day:=today-1;
 ELSE
  IF pl.total_xp<600 THEN RAISE EXCEPTION 'requires level 4'; END IF;
  SELECT min(d) INTO m FROM unnest(ARRAY[14,30,90,100,180,365,730]) AS t(d)
  WHERE d<=s.streak AND NOT EXISTS(SELECT 1 FROM magical_seal.streak_milestones sm WHERE sm.player_id=p_player AND sm.day_count=d);
  IF m IS NULL THEN RAISE EXCEPTION 'no milestone available'; END IF;
  INSERT INTO magical_seal.streak_milestones VALUES(p_player,m);
  gift:=CASE m WHEN 14 THEN 25 WHEN 30 THEN 75 WHEN 100 THEN 250 ELSE 0 END;
  IF m IN (30,90,180,365,730) THEN item_name:='chrono_crystal'; item_delta:=1; END IF;
 END IF;
 IF gift>0 THEN
  r:=magical_seal.apply_currency_action(p_player,p_request,'daily_'||p_mode,gift,0);
 ELSE
  UPDATE magical_seal.players SET revision=revision+1 WHERE id=p_player RETURNING * INTO pl;
  r:=jsonb_build_object('request_id',p_request,'spheres',pl.spheres::text,'seal_units',pl.seal_units::text,'revision',pl.revision::text);
  INSERT INTO magical_seal.actions(player_id,request_id,action,result) VALUES(p_player,p_request,'daily_'||p_mode,r);
 END IF;
 IF item_delta>0 THEN
  INSERT INTO magical_seal.inventory(player_id,item,quantity) VALUES(p_player,item_name,item_delta)
  ON CONFLICT(player_id,item) DO UPDATE SET quantity=inventory.quantity+excluded.quantity;
 END IF;
 UPDATE magical_seal.daily_streak SET streak=s.streak,best=s.best,last_claim=s.last_claim,continuity_day=s.continuity_day WHERE player_id=p_player;
 r:=r||jsonb_build_object('streak',s.streak,'best',s.best,'last_claim',s.last_claim,'continuity_day',s.continuity_day,'reward_spheres',gift,'reward_item',item_name,'reward_quantity',item_delta,'milestone',m,'crystals',coalesce((SELECT quantity FROM magical_seal.inventory WHERE player_id=p_player AND item='chrono_crystal'),0));
 UPDATE magical_seal.actions SET result=r WHERE player_id=p_player AND request_id=p_request;
 RETURN r;
END $$;
REVOKE ALL ON FUNCTION magical_seal.daily_reward_action(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.daily_reward_action(uuid,uuid,text) TO service_role;
COMMIT;
