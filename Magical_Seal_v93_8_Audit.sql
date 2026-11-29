-- Apply after v93.7 on isolated staging. No changes to reward amounts.
BEGIN;
REVOKE ALL ON ALL TABLES IN SCHEMA magical_seal FROM PUBLIC,anon,authenticated;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA magical_seal FROM PUBLIC,anon,authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA magical_seal FROM PUBLIC,anon,authenticated;
REVOKE ALL ON SCHEMA magical_seal FROM PUBLIC,anon,authenticated;
CREATE INDEX audit_generation_recent ON magical_seal.actions(player_id,created_at DESC,request_id DESC) WHERE action='seal_generation_staging';
CREATE INDEX audit_generation_rare_recent ON magical_seal.actions(player_id,created_at DESC,request_id DESC) WHERE action='seal_generation_staging' AND result#>>'{classification,rarity}' IN ('rare','mythic','legendary','ethereal');
ALTER FUNCTION magical_seal.visual_snapshot(uuid) RENAME TO visual_snapshot_v937;
CREATE FUNCTION magical_seal.visual_snapshot(uid uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
 SELECT magical_seal.visual_snapshot_v937(uid) || jsonb_build_object('gallery',coalesce((
  SELECT jsonb_agg(jsonb_build_object('request_id',g.request_id,'rarity',g.result#>>'{classification,rarity}','figures',g.result->'figures','created_at',g.created_at) ORDER BY g.created_at DESC,g.request_id DESC)
  FROM (SELECT request_id,result,created_at FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging' AND result#>>'{classification,rarity}' IN ('rare','mythic','legendary','ethereal') ORDER BY created_at DESC,request_id DESC LIMIT 10) g
 ),'[]'::jsonb));
$$;
REVOKE ALL ON FUNCTION magical_seal.visual_snapshot(uuid),magical_seal.visual_snapshot_v937(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.visual_snapshot(uuid) TO service_role;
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
 IF EXISTS(SELECT 1 FROM magical_seal.progress_unlocks u WHERE u.player_id=p_player AND u.code='collection_'||p_target) THEN RAISE EXCEPTION 'milestone already claimed'; END IF;
 INSERT INTO magical_seal.progress_unlocks(player_id,code) VALUES(p_player,code);
 r:=magical_seal.apply_currency_action(p_player,p_request,'claim_collection',reward,0)||jsonb_build_object('target',p_target,'sphere_gain',reward);
 UPDATE magical_seal.actions SET input=inp,result=r WHERE player_id=p_player AND request_id=p_request;
 RETURN r;
END $$;

COMMIT;
