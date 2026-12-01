BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE INDEX IF NOT EXISTS announcement_events_actor_idx ON magical_seal.announcement_events(actor_id);
CREATE INDEX IF NOT EXISTS case_receipts_player_idx ON magical_seal.case_receipts(player_id);
CREATE INDEX IF NOT EXISTS daily_seal_claims_reward_idx ON magical_seal.daily_seal_claims(player_id,reward_id);
CREATE INDEX IF NOT EXISTS ritual_claims_request_idx ON magical_seal.ritual_claims(player_id,request_id);
CREATE INDEX IF NOT EXISTS sessions_player_idx ON magical_seal.sessions(player_id);
CREATE INDEX IF NOT EXISTS support_requests_actor_idx ON magical_seal.support_requests(actor_id);
-- Only remove the redundant policy when the identical all-operation runtime policy exists.
-- Fresh installs without ms_runtime at migration time must still work.
DO $policies$
BEGIN
 IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='magical_seal' AND tablename='referrals' AND policyname='ms_runtime_access' AND permissive='PERMISSIVE' AND roles=ARRAY['ms_runtime']::name[] AND cmd='ALL' AND qual='true' AND with_check='true')
 AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='magical_seal' AND tablename='referrals' AND policyname='referrals_runtime_read' AND permissive='PERMISSIVE' AND roles=ARRAY['ms_runtime']::name[] AND cmd='SELECT' AND qual='true') THEN
  DROP POLICY referrals_runtime_read ON magical_seal.referrals;
 END IF;
END $policies$;
COMMIT;
