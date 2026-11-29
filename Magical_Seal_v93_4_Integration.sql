BEGIN;
CREATE FUNCTION magical_seal.server_pending_rewards(uid uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE r jsonb;
BEGIN
 IF uid IS NULL THEN RAISE EXCEPTION 'authentication required'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id','collection_'||e.target,'type','collection_milestone','target',e.target,'sphere_gain',v.reward,'reached_at',e.reached_at) ORDER BY e.target),'[]'::jsonb) INTO r
 FROM magical_seal.collection_entitlements e JOIN (VALUES (10,20),(25,40),(50,75),(100,150),(200,250),(300,350),(500,500),(1000,1000),(2160,2160)) v(target,reward) ON v.target=e.target
 WHERE e.player_id=uid AND NOT EXISTS(SELECT 1 FROM magical_seal.progress_unlocks u WHERE u.player_id=uid AND u.code='collection_'||e.target);
 RETURN r;
END $$;
CREATE FUNCTION magical_seal.server_action(uid uuid,p_request uuid,p_action text,p_args jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE r jsonb;
BEGIN
 IF uid IS NULL OR p_request IS NULL OR p_args IS NULL OR jsonb_typeof(p_args)<>'object' THEN RAISE EXCEPTION 'invalid request'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=uid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'player not provisioned'; END IF;
 CASE p_action
 WHEN 'generate' THEN r:=magical_seal.generate_seal_staging(uid,p_request,(p_args->>'lock')::uuid);
 WHEN 'mine' THEN r:=magical_seal.claim_mining(uid,p_request);
 WHEN 'daily' THEN r:=magical_seal.daily_reward_action(uid,p_request,p_args->>'mode');
 WHEN 'ritual' THEN r:=magical_seal.claim_ritual(uid,p_request,p_args->>'ritual',(p_args->>'period')::date);
 WHEN 'collection' THEN r:=magical_seal.claim_collection(uid,p_request,(p_args->>'target')::integer);
 WHEN 'mastery' THEN r:=magical_seal.claim_mastery(uid,p_request,(p_args->>'figure')::uuid,p_args->>'kind');
 ELSE RAISE EXCEPTION 'unsupported action';
 END CASE;
 RETURN r;
END $$;
CREATE FUNCTION magical_seal.server_snapshot(uid uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE r jsonb;
BEGIN
 IF uid IS NULL THEN RAISE EXCEPTION 'authentication required'; END IF;
 SELECT jsonb_build_object('spheres',p.spheres::text,'seal_units',p.seal_units::text,'total_xp',p.total_xp::text,'revision',p.revision::text,'octagram',p.octagram,
 'figures',coalesce((SELECT jsonb_agg(to_jsonb(f)-'player_id' ORDER BY f.id) FROM magical_seal.figures f WHERE f.player_id=uid),'[]'::jsonb),
 'cores',coalesce((SELECT jsonb_agg(to_jsonb(c)-'player_id') FROM magical_seal.cores c WHERE c.player_id=uid),'[]'::jsonb),
 'inventory',coalesce((SELECT jsonb_object_agg(i.item,i.quantity::text) FROM magical_seal.inventory i WHERE i.player_id=uid),'{}'::jsonb),
 'pending_rewards',magical_seal.server_pending_rewards(uid),'server_time',now()) INTO r FROM magical_seal.players p WHERE p.id=uid;
 IF r IS NULL THEN RAISE EXCEPTION 'player not provisioned'; END IF;
 RETURN r;
END $$;
REVOKE ALL ON FUNCTION magical_seal.server_action(uuid,uuid,text,jsonb),magical_seal.server_snapshot(uuid),magical_seal.server_pending_rewards(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.server_action(uuid,uuid,text,jsonb),magical_seal.server_snapshot(uuid),magical_seal.server_pending_rewards(uuid) TO service_role;
COMMIT;
