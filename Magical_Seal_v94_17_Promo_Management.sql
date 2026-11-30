BEGIN;
CREATE TABLE magical_seal.promo_admin_events (
 request_id uuid PRIMARY KEY, actor_id uuid NOT NULL,
 code text NOT NULL REFERENCES magical_seal.promo_codes(code),
 command text NOT NULL CHECK(command IN ('create','disable','enable')),
 payload jsonb NOT NULL, result jsonb NOT NULL,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX promo_admin_code_recent ON magical_seal.promo_admin_events(code,created_at DESC,request_id DESC);
CREATE INDEX promo_redemptions_code_recent ON magical_seal.promo_redemptions(code,redeemed_at DESC,player_id);
ALTER TABLE magical_seal.promo_admin_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.promo_admin_events FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON magical_seal.promo_admin_events TO service_role;
GRANT SELECT ON magical_seal.promo_codes,magical_seal.promo_redemptions TO service_role;
GRANT INSERT(code,spheres,traversal_seals,fate_seals,max_uses,expires_at) ON magical_seal.promo_codes TO service_role;
GRANT UPDATE(active) ON magical_seal.promo_codes TO service_role;
DO $roles$
BEGIN
 IF to_regrole('ms_runtime') IS NOT NULL THEN
  GRANT SELECT,INSERT ON magical_seal.promo_admin_events TO ms_runtime;
  GRANT SELECT ON magical_seal.promo_codes,magical_seal.promo_redemptions TO ms_runtime;
  GRANT INSERT(code,spheres,traversal_seals,fate_seals,max_uses,expires_at) ON magical_seal.promo_codes TO ms_runtime;
  GRANT UPDATE(active) ON magical_seal.promo_codes TO ms_runtime;
  CREATE POLICY promo_admin_read ON magical_seal.promo_admin_events FOR SELECT TO ms_runtime USING(true);
  CREATE POLICY promo_admin_insert ON magical_seal.promo_admin_events FOR INSERT TO ms_runtime WITH CHECK(true);
  CREATE POLICY promo_codes_runtime_read ON magical_seal.promo_codes FOR SELECT TO ms_runtime USING(true);
  CREATE POLICY promo_codes_runtime_insert ON magical_seal.promo_codes FOR INSERT TO ms_runtime WITH CHECK(uses=0 AND active AND max_uses IS NOT NULL);
  CREATE POLICY promo_codes_runtime_toggle ON magical_seal.promo_codes FOR UPDATE TO ms_runtime USING(true) WITH CHECK(true);
  CREATE POLICY promo_redemptions_runtime_read ON magical_seal.promo_redemptions FOR SELECT TO ms_runtime USING(true);
 END IF;
END $roles$;
COMMIT;
