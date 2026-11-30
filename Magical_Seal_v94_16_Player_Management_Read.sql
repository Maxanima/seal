BEGIN;
-- Server-only read access for authorized operator player details.
GRANT SELECT ON magical_seal.referrals TO service_role;
DO $roles$
BEGIN
 IF to_regrole('ms_runtime') IS NOT NULL THEN
  GRANT SELECT ON magical_seal.referrals TO ms_runtime;
  CREATE POLICY referrals_runtime_read ON magical_seal.referrals FOR SELECT TO ms_runtime USING (true);
 END IF;
END $roles$;
COMMIT;
