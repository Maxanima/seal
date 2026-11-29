-- Staging only; apply after v93.4. Existing player UUIDs are preserved.
BEGIN;
-- Gateway sessions are the identity authority, not Supabase Auth sessions.
ALTER TABLE magical_seal.players DROP CONSTRAINT players_id_fkey;
CREATE FUNCTION magical_seal.exchange_telegram_login(p_telegram bigint,p_proof text,p_auth_date bigint,p_shapes text[],p_hash text,p_ttl integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE uid uuid; account jsonb;
BEGIN
 IF p_telegram IS NULL OR p_telegram<=0 OR p_ttl IS NULL OR p_ttl NOT BETWEEN 60 AND 86400 THEN RAISE EXCEPTION 'invalid login'; END IF;
 PERFORM magical_seal.consume_telegram_proof(p_proof,p_auth_date);
 PERFORM pg_advisory_xact_lock(p_telegram);
 SELECT id INTO uid FROM magical_seal.players WHERE telegram_id=p_telegram;
 IF NOT FOUND THEN uid:=gen_random_uuid(); END IF;
 account:=magical_seal.provision_account(uid,p_telegram,p_shapes);
 PERFORM magical_seal.session_issue(uid,p_hash,p_ttl);
 RETURN account;
END $$;
REVOKE ALL ON FUNCTION magical_seal.exchange_telegram_login(bigint,text,bigint,text[],text,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.exchange_telegram_login(bigint,text,bigint,text[],text,integer) TO service_role;
CREATE FUNCTION magical_seal.cleanup_login_state() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$ BEGIN
 DELETE FROM magical_seal.telegram_login_proofs WHERE expires_at<clock_timestamp();
 DELETE FROM magical_seal.sessions WHERE expires_at<=clock_timestamp();
END $$;
REVOKE ALL ON FUNCTION magical_seal.cleanup_login_state() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.cleanup_login_state() TO service_role;
COMMIT;
