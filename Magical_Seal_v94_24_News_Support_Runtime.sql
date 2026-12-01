BEGIN;
-- News/Support use SECURITY INVOKER and the private server login, not service_role.
-- Match the existing runtime access model without granting public access or BYPASSRLS.
DO $roles$
DECLARE t text;
BEGIN
 IF to_regrole('ms_runtime') IS NOT NULL THEN
  GRANT SELECT,INSERT,UPDATE ON magical_seal.announcements,magical_seal.support_tickets TO ms_runtime;
  GRANT SELECT,INSERT ON magical_seal.announcement_events,magical_seal.support_messages,magical_seal.support_requests TO ms_runtime;
  GRANT EXECUTE ON FUNCTION magical_seal.announcement_command(uuid,uuid,jsonb),magical_seal.support_command(uuid,uuid,boolean,jsonb) TO ms_runtime;
  FOREACH t IN ARRAY ARRAY['announcements','announcement_events','support_tickets','support_messages','support_requests'] LOOP
   EXECUTE format('DROP POLICY IF EXISTS ms_runtime_access ON magical_seal.%I',t);
   EXECUTE format('CREATE POLICY ms_runtime_access ON magical_seal.%I FOR ALL TO ms_runtime USING (true) WITH CHECK (true)',t);
   IF has_table_privilege('anon',format('magical_seal.%I',t),'SELECT') OR has_table_privilege('authenticated',format('magical_seal.%I',t),'SELECT') OR has_table_privilege('ms_runtime',format('magical_seal.%I',t),'DELETE') THEN
    RAISE EXCEPTION 'Unexpected public or destructive privilege on %',t;
   END IF;
  END LOOP;
 END IF;
END $roles$;
COMMIT;
