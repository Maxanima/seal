-- Stage 22.4: read-only audit; run with a trusted database operator.
-- Not a migration. No player identifiers or secrets are returned.
-- A nonzero result or SQL error is a release blocker pending investigation.
-- Latest ledger entry is compared only where a ledger entry exists;
-- this does not prove full historical conservation or APORIA reservations.
WITH latest AS (
  SELECT DISTINCT ON (player_id,currency) player_id,currency,balance_after
  FROM magical_seal.ledger WHERE currency IN ('SPHERES','SEAL_UNITS')
  ORDER BY player_id,currency,id DESC
), checks AS (
  SELECT 'negative_player_values' AS check_name,count(*) AS violations FROM magical_seal.players WHERE spheres<0 OR seal_units<0 OR total_xp<0
  UNION ALL SELECT 'negative_inventory',count(*) FROM magical_seal.inventory WHERE quantity<0
  UNION ALL SELECT 'self_referrals',count(*) FROM magical_seal.referrals WHERE friend_id=sponsor_id
  UNION ALL SELECT 'invalid_support_versions',count(*) FROM magical_seal.support_tickets WHERE seen_version>reply_version
  UNION ALL SELECT 'ledger_mismatch',count(*) FROM latest l LEFT JOIN magical_seal.players p ON p.id=l.player_id WHERE l.balance_after IS DISTINCT FROM CASE l.currency WHEN 'SPHERES' THEN p.spheres WHEN 'SEAL_UNITS' THEN p.seal_units END OR p.id IS NULL
  UNION ALL SELECT 'invalid_indexes',count(*) FROM pg_index i JOIN pg_class c ON c.oid=i.indrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='magical_seal' AND (NOT i.indisvalid OR NOT i.indisready)
  UNION ALL SELECT 'tables_without_rls',count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='magical_seal' AND c.relkind IN ('r','p') AND NOT c.relrowsecurity
  UNION ALL SELECT 'client_table_access',count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='magical_seal' AND c.relkind IN ('r','p') AND (has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
  UNION ALL SELECT 'client_rpc_access',count(*) FROM pg_proc f JOIN pg_namespace n ON n.oid=f.pronamespace WHERE n.nspname='magical_seal' AND (has_function_privilege('anon',f.oid,'EXECUTE') OR has_function_privilege('authenticated',f.oid,'EXECUTE'))
  UNION ALL SELECT 'runtime_role_missing_or_overprivileged',CASE WHEN EXISTS (SELECT 1 FROM pg_roles WHERE rolname='ms_runtime' AND NOT rolsuper AND NOT rolbypassrls) THEN 0 ELSE 1 END
)
SELECT check_name,violations,CASE WHEN violations=0 THEN 'PASS' ELSE 'FAIL' END AS status FROM checks ORDER BY check_name;
