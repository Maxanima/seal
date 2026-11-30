BEGIN;
-- Append-only operator decisions; no economic or account sanctions.
CREATE TABLE magical_seal.fraud_review_events (
 request_id uuid PRIMARY KEY,
 player_id uuid NOT NULL,
 actor_id uuid NOT NULL,
 decision text NOT NULL CHECK(decision IN ('monitor','cleared','escalated')),
 reason text NOT NULL CHECK(char_length(btrim(reason)) BETWEEN 1 AND 300),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX fraud_review_player_recent ON magical_seal.fraud_review_events(player_id,created_at DESC,request_id DESC);
CREATE INDEX fraud_review_recent ON magical_seal.fraud_review_events(created_at DESC,request_id DESC);
ALTER TABLE magical_seal.fraud_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.fraud_review_events FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON magical_seal.fraud_review_events TO service_role;
DO $roles$
BEGIN
 IF to_regrole('ms_runtime') IS NOT NULL THEN
  REVOKE ALL ON magical_seal.fraud_review_events FROM ms_runtime;
  GRANT SELECT,INSERT ON magical_seal.fraud_review_events TO ms_runtime;
  CREATE POLICY fraud_runtime_read ON magical_seal.fraud_review_events FOR SELECT TO ms_runtime USING (true);
  CREATE POLICY fraud_runtime_insert ON magical_seal.fraud_review_events FOR INSERT TO ms_runtime WITH CHECK (true);
 END IF;
 IF to_regrole('ms_beta_login') IS NOT NULL THEN
  REVOKE ALL ON magical_seal.fraud_review_events FROM ms_beta_login;
 END IF;
END $roles$;
COMMIT;
