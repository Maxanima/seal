-- Staging only. Requires v93.0.1 through v93.0.4. Not a complete APORIA implementation.
BEGIN;
CREATE TABLE magical_seal.aporia_visited (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 world_version integer NOT NULL CHECK(world_version=1), cell integer NOT NULL CHECK(cell BETWEEN 0 AND 999999),
 PRIMARY KEY(player_id,world_version,cell));
CREATE TABLE magical_seal.aporia_reserve (
 player_id uuid PRIMARY KEY REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 daily integer NOT NULL DEFAULT 5 CHECK(daily BETWEEN 0 AND 20),
 bonus bigint NOT NULL DEFAULT 0 CHECK(bonus>=0), paid bigint NOT NULL DEFAULT 0 CHECK(paid>=0),
 fates bigint NOT NULL DEFAULT 0 CHECK(fates>=0), active_fate integer NOT NULL DEFAULT 0 CHECK(active_fate BETWEEN 0 AND 3),
 next_at timestamptz NOT NULL DEFAULT (now()+interval '24 hours'));
CREATE FUNCTION magical_seal.aporia_capacity(n bigint) RETURNS integer LANGUAGE sql IMMUTABLE STRICT AS $$ SELECT CASE WHEN n>=2000 THEN 20 WHEN n>=500 THEN 15 WHEN n>=100 THEN 10 WHEN n>=25 THEN 7 ELSE 5 END $$;
CREATE FUNCTION magical_seal.aporia_init(p uuid) RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 INSERT INTO magical_seal.aporia_state(player_id) VALUES(p) ON CONFLICT DO NOTHING;
 INSERT INTO magical_seal.aporia_visited VALUES(p,1,999999) ON CONFLICT DO NOTHING;
 INSERT INTO magical_seal.aporia_reserve(player_id) VALUES(p) ON CONFLICT DO NOTHING;
END $$;
CREATE FUNCTION magical_seal.aporia_refresh(p uuid) RETURNS magical_seal.aporia_reserve LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE r magical_seal.aporia_reserve%ROWTYPE; cap integer; t timestamptz:=clock_timestamp();
BEGIN
 PERFORM magical_seal.aporia_init(p);
 SELECT magical_seal.aporia_capacity(count(*)) INTO cap FROM magical_seal.aporia_visited WHERE player_id=p AND world_version=1;
 SELECT * INTO r FROM magical_seal.aporia_reserve WHERE player_id=p FOR UPDATE;
 WHILE r.next_at<=t AND r.daily<cap LOOP
 r.daily:=least(cap,r.daily+5); r.next_at:=r.next_at+interval '24 hours'; END LOOP;
 IF r.daily>=cap AND r.next_at<=t THEN r.next_at:=t+interval '24 hours'; END IF;
 UPDATE magical_seal.aporia_reserve SET daily=r.daily,next_at=r.next_at WHERE player_id=p RETURNING * INTO r;
 RETURN r;
END $$;
CREATE FUNCTION magical_seal.core_evolution_stage(n text, fragments integer) RETURNS integer LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT CASE WHEN fragments<=0 THEN 0 WHEN fragments>=CASE n WHEN 'Genesis' THEN 50 WHEN 'Quantum' THEN 30 WHEN 'Solar' THEN 15 WHEN 'Singularity' THEN 4 WHEN 'Eternity' THEN 1 END THEN 3 WHEN fragments>=CASE n WHEN 'Genesis' THEN 25 WHEN 'Quantum' THEN 15 WHEN 'Solar' THEN 8 WHEN 'Singularity' THEN 2 WHEN 'Eternity' THEN 1 END THEN 2 ELSE 1 END $$;
CREATE FUNCTION magical_seal.set_core(p uuid, req uuid, core_name text, selected_color integer) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE a magical_seal.actions%ROWTYPE; c magical_seal.cores%ROWTYPE; inp jsonb; res jsonb; rev bigint;
BEGIN
 IF req IS NULL OR (core_name IS NULL AND selected_color IS NOT NULL) OR (core_name IS NOT NULL AND (selected_color IS NULL OR selected_color NOT BETWEEN 1 AND 10)) THEN RAISE EXCEPTION 'invalid request'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=p FOR UPDATE; IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 inp:=jsonb_build_object('core',core_name,'color',selected_color);
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p AND request_id=req;
 IF FOUND THEN IF a.action IS DISTINCT FROM 'set_core' OR a.input IS DISTINCT FROM inp THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN a.result; END IF;
 IF core_name IS NOT NULL THEN
 SELECT * INTO c FROM magical_seal.cores WHERE player_id=p AND name=core_name;
 IF NOT FOUND THEN RAISE EXCEPTION 'core unavailable'; END IF;
 IF c.mastery_xp < (ARRAY[0,100,300,750,1500,3000,6000,12000,25000,50000])[selected_color] THEN RAISE EXCEPTION 'color locked'; END IF;
 END IF;
 UPDATE magical_seal.cores SET equipped=false WHERE player_id=p AND equipped;
 IF core_name IS NOT NULL THEN UPDATE magical_seal.cores SET equipped=true,color_level=selected_color WHERE player_id=p AND name=core_name; END IF;
 UPDATE magical_seal.players SET revision=revision+1 WHERE id=p RETURNING revision INTO rev;
 res:=inp||jsonb_build_object('revision',rev::text);
 INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(p,req,'set_core',inp,res); RETURN res;
END $$;
-- Award mastery only on creation of a new successful generation action, not on retries.
CREATE FUNCTION magical_seal.core_generation_mastery() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE c magical_seal.cores%ROWTYPE;
BEGIN
 IF NEW.action='seal_generation_staging' AND NEW.result ? 'figure_mastery' AND NOT (OLD.result ? 'figure_mastery') THEN
 UPDATE magical_seal.cores SET mastery_xp=least(50000,mastery_xp+1) WHERE player_id=NEW.player_id AND equipped RETURNING * INTO c;
 IF FOUND THEN NEW.result:=NEW.result||jsonb_build_object('core_mastery',to_jsonb(c)); END IF;
 END IF; RETURN NEW;
END $$;
CREATE TRIGGER core_generation_mastery BEFORE UPDATE OF result ON magical_seal.actions FOR EACH ROW EXECUTE FUNCTION magical_seal.core_generation_mastery();
ALTER TABLE magical_seal.aporia_visited ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.aporia_reserve ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.aporia_visited,magical_seal.aporia_reserve FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON magical_seal.aporia_visited,magical_seal.aporia_reserve TO service_role;
REVOKE ALL ON FUNCTION magical_seal.aporia_capacity(bigint),magical_seal.aporia_init(uuid),magical_seal.aporia_refresh(uuid),magical_seal.core_evolution_stage(text,integer),magical_seal.set_core(uuid,uuid,text,integer),magical_seal.core_generation_mastery() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.aporia_capacity(bigint),magical_seal.aporia_init(uuid),magical_seal.aporia_refresh(uuid),magical_seal.core_evolution_stage(text,integer),magical_seal.set_core(uuid,uuid,text,integer),magical_seal.core_generation_mastery() TO service_role;
COMMIT;
-- Integration note: v93.0.4 generate_seal_staging must return the persisted actions.result
-- after its final UPDATE (RETURNING result INTO res) so initial response matches replay.
