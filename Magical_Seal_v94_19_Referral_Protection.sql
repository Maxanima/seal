BEGIN;
-- Only new high-velocity registration credits are held; no balance subtraction.
CREATE TABLE magical_seal.referral_reward_holds(
 friend_id uuid PRIMARY KEY REFERENCES magical_seal.referrals(friend_id) ON DELETE RESTRICT,
 reward_request uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
 reason text NOT NULL CHECK(reason IN ('hourly_burst','daily_burst')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 released_at timestamptz, released_by uuid, release_request uuid UNIQUE, release_reason text,
 CHECK ((released_at IS NULL AND released_by IS NULL AND release_request IS NULL AND release_reason IS NULL)
 OR (released_at IS NOT NULL AND released_by IS NOT NULL AND release_request IS NOT NULL AND release_reason IS NOT NULL AND char_length(btrim(release_reason)) BETWEEN 1 AND 300))
);
CREATE INDEX referral_sponsor_created ON magical_seal.referrals(sponsor_id,created_at DESC);
CREATE INDEX referral_holds_pending ON magical_seal.referral_reward_holds(friend_id) WHERE released_at IS NULL;
ALTER TABLE magical_seal.referral_reward_holds ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.referral_reward_holds FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON magical_seal.referral_reward_holds TO service_role;
GRANT UPDATE(released_at,released_by,release_request,release_reason) ON magical_seal.referral_reward_holds TO service_role;
DO $roles$
BEGIN
 IF to_regrole('ms_runtime') IS NOT NULL THEN
  GRANT SELECT ON magical_seal.referral_reward_holds TO ms_runtime;
  GRANT UPDATE(released_at,released_by,release_request,release_reason) ON magical_seal.referral_reward_holds TO ms_runtime;
  CREATE POLICY referral_holds_read ON magical_seal.referral_reward_holds FOR SELECT TO ms_runtime USING(true);
  CREATE POLICY referral_holds_release ON magical_seal.referral_reward_holds FOR UPDATE TO ms_runtime USING(released_at IS NULL) WITH CHECK(released_at IS NOT NULL);
 END IF;
END $roles$;
CREATE OR REPLACE FUNCTION magical_seal.exchange_referral_login(p_telegram bigint,p_proof text,p_auth_date bigint,p_shapes text[],p_hash text,p_ttl integer,p_invite uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE a jsonb; friend uuid; sponsor uuid; n_hour bigint; n_day bigint; ts timestamptz;
BEGIN
 a:=magical_seal.exchange_telegram_login(p_telegram,p_proof,p_auth_date,p_shapes,p_hash,p_ttl);
 IF (a->>'created')::boolean THEN
  friend:=(a->>'player_id')::uuid;
  SELECT id INTO sponsor FROM magical_seal.players WHERE invite_code=p_invite AND total_xp>=300 AND id<>friend FOR UPDATE;
  IF FOUND THEN
   ts:=clock_timestamp();
   SELECT count(*) FILTER(WHERE created_at>=ts-interval '1 hour'),count(*) INTO n_hour,n_day
    FROM magical_seal.referrals WHERE sponsor_id=sponsor AND created_at>=ts-interval '24 hours';
   INSERT INTO magical_seal.referrals(friend_id,sponsor_id,created_at) VALUES(friend,sponsor,ts);
   IF n_hour>=10 OR n_day>=30 THEN
    INSERT INTO magical_seal.referral_reward_holds(friend_id,reason,created_at)
    VALUES(friend,CASE WHEN n_hour>=10 THEN 'hourly_burst' ELSE 'daily_burst' END,ts);
   ELSE
    PERFORM magical_seal.apply_currency_action(sponsor,gen_random_uuid(),'referral_registration',200,0);
   END IF;
  END IF;
 END IF;
 RETURN a;
END $$;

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
 'pending_registrations',(SELECT count(*) FROM magical_seal.referral_reward_holds h JOIN magical_seal.referrals r USING(friend_id) WHERE r.sponsor_id=uid AND h.released_at IS NULL),
 'pending_spheres',(SELECT (count(*)*200)::text FROM magical_seal.referral_reward_holds h JOIN magical_seal.referrals r USING(friend_id) WHERE r.sponsor_id=uid AND h.released_at IS NULL),
 'reward_spheres',totals.spheres,'reward_seal_units',totals.seal_units,'recent_rewards',recent.history
 ) FROM magical_seal.players p CROSS JOIN totals CROSS JOIN recent WHERE p.id=uid;
$$;
REVOKE ALL ON FUNCTION magical_seal.referral_status(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.referral_status(uuid) TO service_role;
COMMIT;
