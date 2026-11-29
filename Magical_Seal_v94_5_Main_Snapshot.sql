-- RC6: one shared main projection; large APORIA history only on explicit full snapshots.
BEGIN;
CREATE FUNCTION magical_seal.visual_snapshot_main(uid uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
SELECT magical_seal.server_snapshot(uid) || jsonb_build_object(
 'referral',magical_seal.referral_status(uid),'move_shop',magical_seal.move_shop(uid),
 'lifetime',magical_seal.lifetime_status(uid), 'rituals',magical_seal.ritual_status(uid), 'daily_seal',magical_seal.daily_seal_status(uid),
 'mining',coalesce((SELECT to_jsonb(m)-'player_id' FROM magical_seal.mining_state m WHERE player_id=uid),'{}'::jsonb),
 'mine_at',(SELECT available_at FROM magical_seal.cooldowns WHERE player_id=uid AND action='mining'),
 'streak',coalesce((SELECT to_jsonb(s)-'player_id' FROM magical_seal.daily_streak s WHERE player_id=uid),'{}'::jsonb),
 'milestones',coalesce((SELECT jsonb_agg(day_count) FROM magical_seal.streak_milestones WHERE player_id=uid),'[]'::jsonb),
 'unlocks',coalesce((SELECT jsonb_agg(code) FROM magical_seal.progress_unlocks WHERE player_id=uid),'[]'::jsonb),
 'runes',coalesce((SELECT jsonb_agg(to_jsonb(r)-'player_id') FROM magical_seal.player_runes r WHERE player_id=uid),'[]'::jsonb),
 'boosters',coalesce((SELECT jsonb_agg(to_jsonb(b)-'player_id') FROM magical_seal.player_boosters b WHERE player_id=uid AND expires_at>now()),'[]'::jsonb),
 'stats',(SELECT jsonb_build_object('total',count(*),'rare',count(*) FILTER(WHERE result#>>'{classification,rarity}'='rare'),'mythic',count(*) FILTER(WHERE result#>>'{classification,rarity}'='mythic'),'legendary',count(*) FILTER(WHERE result#>>'{classification,rarity}'='legendary'),'ethereal',count(*) FILTER(WHERE result#>>'{classification,rarity}'='ethereal')) FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging'),
 'protocol',coalesce((SELECT jsonb_agg(to_jsonb(a) ORDER BY created_at DESC,request_id DESC) FROM (SELECT action,created_at,request_id FROM magical_seal.actions WHERE player_id=uid ORDER BY created_at DESC,request_id DESC LIMIT 30) a),'[]'::jsonb)) || jsonb_build_object('gallery',coalesce((
  SELECT jsonb_agg(jsonb_build_object('request_id',g.request_id,'rarity',g.result#>>'{classification,rarity}','figures',g.result->'figures','created_at',g.created_at) ORDER BY g.created_at DESC,g.request_id DESC)
  FROM (SELECT request_id,result,created_at FROM magical_seal.actions WHERE player_id=uid AND action='seal_generation_staging' AND result#>>'{classification,rarity}' IN ('rare','mythic','legendary','ethereal') ORDER BY created_at DESC,request_id DESC LIMIT 10) g
 ),'[]'::jsonb));
$$;
CREATE OR REPLACE FUNCTION magical_seal.visual_snapshot(uid uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
 SELECT magical_seal.visual_snapshot_main(uid) || jsonb_build_object(
 'aporia',coalesce(magical_seal.aporia_legacy_view(uid),'{}'::jsonb),
 'aporia_records',coalesce((SELECT jsonb_agg(reward ORDER BY cell) FROM magical_seal.aporia_claims WHERE player_id=uid),'[]'::jsonb));
$$;
REVOKE ALL ON FUNCTION magical_seal.visual_snapshot_main(uuid),magical_seal.visual_snapshot(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.visual_snapshot_main(uuid),magical_seal.visual_snapshot(uuid) TO service_role;
COMMIT;
