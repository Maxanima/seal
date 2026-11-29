-- Apply after 93.0.6.5 and 93.0.7.3. Staging only.
BEGIN;
CREATE TABLE magical_seal.collection_entitlements (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 target integer NOT NULL CHECK(target IN (10,25,50,100,200,300,500,1000,2160)),
 reached_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(player_id,target)
);
ALTER TABLE magical_seal.collection_entitlements ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.collection_entitlements FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON magical_seal.collection_entitlements TO service_role;
CREATE FUNCTION magical_seal.capture_collection(p_player uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
BEGIN
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RETURN; END IF;
 INSERT INTO magical_seal.collection_entitlements(player_id,target)
 SELECT p_player,t FROM unnest(ARRAY[10,25,50,100,200,300,500,1000,2160]) AS v(t)
 WHERE t <= (SELECT count(*) FROM magical_seal.figures WHERE player_id=p_player)
 ON CONFLICT DO NOTHING;
END $$;
CREATE FUNCTION magical_seal.capture_collection_trigger() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
BEGIN
 PERFORM magical_seal.capture_collection(NEW.player_id);
 RETURN NEW;
END $$;
CREATE TRIGGER collection_entitlement_insert AFTER INSERT OR UPDATE OF player_id ON magical_seal.figures
FOR EACH ROW EXECUTE FUNCTION magical_seal.capture_collection_trigger();
-- Backfill existing collections. Historical unrecorded peaks cannot be reconstructed.
INSERT INTO magical_seal.collection_entitlements(player_id,target)
SELECT f.player_id,t FROM (SELECT player_id,count(*) n FROM magical_seal.figures GROUP BY player_id) f
CROSS JOIN unnest(ARRAY[10,25,50,100,200,300,500,1000,2160]) AS v(t) WHERE t<=f.n
ON CONFLICT DO NOTHING;
CREATE FUNCTION magical_seal.pending_collection_rewards() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE uid uuid:=auth.uid(); r jsonb;
BEGIN
 IF uid IS NULL THEN RAISE EXCEPTION 'authentication required'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id','collection_'||e.target,'type','collection_milestone','target',e.target,'sphere_gain',v.reward,'reached_at',e.reached_at) ORDER BY e.target),'[]'::jsonb) INTO r
 FROM magical_seal.collection_entitlements e JOIN (VALUES (10,20),(25,40),(50,75),(100,150),(200,250),(300,350),(500,500),(1000,1000),(2160,2160)) v(target,reward) ON v.target=e.target
 WHERE e.player_id=uid AND NOT EXISTS(SELECT 1 FROM magical_seal.progress_unlocks u WHERE u.player_id=uid AND u.code='collection_'||e.target);
 RETURN r;
END $$;
CREATE OR REPLACE FUNCTION magical_seal.claim_collection(p_player uuid,p_request uuid,p_target integer) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE a magical_seal.actions%ROWTYPE; inp jsonb; r jsonb; reward integer; code text;
BEGIN
 IF p_request IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'invalid request'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=p_player FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 inp:=jsonb_build_object('target',p_target); code:='collection_'||p_target;
 SELECT * INTO a FROM magical_seal.actions WHERE player_id=p_player AND request_id=p_request;
 IF FOUND THEN IF a.action<>'claim_collection' OR a.input IS DISTINCT FROM inp THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN a.result; END IF;
 SELECT v.reward INTO reward FROM (VALUES (10,20),(25,40),(50,75),(100,150),(200,250),(300,350),(500,500),(1000,1000),(2160,2160)) v(target,reward) WHERE v.target=p_target;
 IF reward IS NULL OR NOT EXISTS(SELECT 1 FROM magical_seal.collection_entitlements WHERE player_id=p_player AND target=p_target) THEN RAISE EXCEPTION 'milestone unavailable'; END IF;
 INSERT INTO magical_seal.progress_unlocks(player_id,code) VALUES(p_player,code);
 r:=magical_seal.apply_currency_action(p_player,p_request,'claim_collection',reward,0)||jsonb_build_object('target',p_target,'sphere_gain',reward);
 UPDATE magical_seal.actions SET input=inp,result=r WHERE player_id=p_player AND request_id=p_request;
 RETURN r;
END $$;
REVOKE ALL ON FUNCTION magical_seal.capture_collection(uuid),magical_seal.capture_collection_trigger(),magical_seal.pending_collection_rewards() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.pending_collection_rewards() TO authenticated;
COMMIT;
