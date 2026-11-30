BEGIN;
CREATE OR REPLACE FUNCTION magical_seal.referral_status(uid uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
 WITH rewards AS (
  SELECT a.action,a.request_id,a.created_at,l.currency,l.delta
  FROM magical_seal.actions a JOIN magical_seal.ledger l USING(player_id,request_id)
  WHERE a.player_id=uid AND a.action IN ('referral_registration','referral_level10','referral_seal') AND l.delta>0
 ), totals AS (
  SELECT coalesce(sum(delta) FILTER(WHERE currency='SPHERES'),0)::text AS spheres,
         coalesce(sum(delta) FILTER(WHERE currency='SEAL_UNITS'),0)::text AS seal_units
  FROM rewards
 ), recent AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object('action',action,'currency',currency,'amount',delta::text,'created_at',created_at) ORDER BY created_at DESC,request_id DESC,currency),'[]'::jsonb) AS history
  FROM (SELECT * FROM rewards ORDER BY created_at DESC,request_id DESC,currency LIMIT 10) q
 )
 SELECT jsonb_build_object(
 'code',CASE WHEN p.total_xp>=300 THEN p.invite_code ELSE NULL END,
 'invited',(SELECT count(*) FROM magical_seal.referrals WHERE sponsor_id=uid),
 'active',magical_seal.active_referral_count(uid),
 'mining_bonus',least(50,magical_seal.active_referral_count(uid)),
 'reached_level10',(SELECT count(*) FROM magical_seal.referrals WHERE sponsor_id=uid AND level10_paid),
 'reward_spheres',totals.spheres,'reward_seal_units',totals.seal_units,'recent_rewards',recent.history
 ) FROM magical_seal.players p CROSS JOIN totals CROSS JOIN recent WHERE p.id=uid;
$$;
REVOKE ALL ON FUNCTION magical_seal.referral_status(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.referral_status(uuid) TO service_role;
COMMIT;
