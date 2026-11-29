BEGIN;
CREATE TABLE magical_seal.sessions(token_hash text PRIMARY KEY CHECK(token_hash ~ '^[0-9a-f]{64}$'), player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE, expires_at timestamptz NOT NULL);
ALTER TABLE magical_seal.sessions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.sessions FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,DELETE ON magical_seal.sessions TO service_role;
CREATE INDEX ON magical_seal.sessions(expires_at);
CREATE FUNCTION magical_seal.session_issue(p_uid uuid,p_hash text,p_ttl integer) RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$ BEGIN
IF p_ttl IS NULL OR p_ttl NOT BETWEEN 60 AND 86400 THEN RAISE EXCEPTION 'invalid TTL'; END IF;
INSERT INTO magical_seal.sessions VALUES(p_hash,p_uid,clock_timestamp()+make_interval(secs=>p_ttl)); END $$;
CREATE FUNCTION magical_seal.session_lookup(p_hash text) RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$ SELECT player_id FROM magical_seal.sessions WHERE token_hash=p_hash AND expires_at>clock_timestamp() $$;
CREATE FUNCTION magical_seal.session_revoke(p_hash text) RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$ DELETE FROM magical_seal.sessions WHERE token_hash=p_hash $$;
REVOKE ALL ON FUNCTION magical_seal.session_issue(uuid,text,integer),magical_seal.session_lookup(text),magical_seal.session_revoke(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.session_issue(uuid,text,integer),magical_seal.session_lookup(text),magical_seal.session_revoke(text) TO service_role;
COMMIT;
