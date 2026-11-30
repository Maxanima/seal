BEGIN;
CREATE TABLE magical_seal.account_restrictions(
 player_id uuid PRIMARY KEY REFERENCES magical_seal.players(id) ON DELETE RESTRICT,
 until_at timestamptz NOT NULL, reason text NOT NULL CHECK(char_length(btrim(reason)) BETWEEN 1 AND 300),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE magical_seal.restriction_events(
 request_id uuid PRIMARY KEY, actor_id uuid NOT NULL, player_id uuid NOT NULL,
 command text NOT NULL CHECK(command IN ('restrict','lift')),
 reason text NOT NULL CHECK(char_length(btrim(reason)) BETWEEN 1 AND 300),
 payload jsonb NOT NULL, result jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX restriction_until ON magical_seal.account_restrictions(until_at,player_id);
CREATE INDEX restriction_events_player ON magical_seal.restriction_events(player_id,created_at DESC,request_id DESC);
ALTER TABLE magical_seal.account_restrictions ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.restriction_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.account_restrictions,magical_seal.restriction_events FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE ON magical_seal.account_restrictions TO service_role;
GRANT SELECT,INSERT ON magical_seal.restriction_events TO service_role;
DO $roles$
BEGIN
 IF to_regrole('ms_runtime') IS NOT NULL THEN
  GRANT SELECT,INSERT,UPDATE ON magical_seal.account_restrictions TO ms_runtime;
  GRANT SELECT,INSERT ON magical_seal.restriction_events TO ms_runtime;
  CREATE POLICY restrictions_read ON magical_seal.account_restrictions FOR SELECT TO ms_runtime USING(true);
  CREATE POLICY restrictions_insert ON magical_seal.account_restrictions FOR INSERT TO ms_runtime WITH CHECK(true);
  CREATE POLICY restrictions_update ON magical_seal.account_restrictions FOR UPDATE TO ms_runtime USING(true) WITH CHECK(true);
  CREATE POLICY restriction_events_read ON magical_seal.restriction_events FOR SELECT TO ms_runtime USING(true);
  CREATE POLICY restriction_events_insert ON magical_seal.restriction_events FOR INSERT TO ms_runtime WITH CHECK(true);
 END IF;
END $roles$;
-- Existing gateway session checks now reject restricted accounts across all authenticated routes.
CREATE OR REPLACE FUNCTION magical_seal.session_lookup(p_hash text) RETURNS uuid
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $fn$
DECLARE uid uuid; blocked_until timestamptz;
BEGIN
 SELECT player_id INTO uid FROM magical_seal.sessions WHERE token_hash=p_hash AND expires_at>clock_timestamp();
 IF uid IS NULL THEN RETURN NULL; END IF;
 SELECT until_at INTO blocked_until FROM magical_seal.account_restrictions WHERE player_id=uid AND until_at>clock_timestamp();
 IF FOUND THEN RAISE EXCEPTION 'Account temporarily restricted' USING ERRCODE='PZ423',DETAIL=to_char(blocked_until AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'); END IF;
 RETURN uid;
END $fn$;
CREATE OR REPLACE FUNCTION magical_seal.session_issue(p_uid uuid,p_hash text,p_ttl integer) RETURNS void
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $fn$
DECLARE blocked_until timestamptz;
BEGIN
 IF p_ttl IS NULL OR p_ttl NOT BETWEEN 60 AND 86400 THEN RAISE EXCEPTION 'invalid TTL'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('restriction:'||p_uid::text,0));
 SELECT until_at INTO blocked_until FROM magical_seal.account_restrictions WHERE player_id=p_uid AND until_at>clock_timestamp();
 IF FOUND THEN RAISE EXCEPTION 'Account temporarily restricted' USING ERRCODE='PZ423',DETAIL=to_char(blocked_until AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'); END IF;
 INSERT INTO magical_seal.sessions VALUES(p_hash,p_uid,clock_timestamp()+make_interval(secs=>p_ttl));
END $fn$;
COMMIT;
