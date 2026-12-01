-- Private consistency fingerprint, never outputs raw rows or identifiers.
-- Current small beta only; string_agg scales with table row count.
\set ON_ERROR_STOP on
SET timezone='UTC';
SET extra_float_digits=3;
SELECT format('SELECT %L,count(*),md5(coalesce(string_agg(md5(to_jsonb(t)::text),%L ORDER BY md5(to_jsonb(t)::text) COLLATE "C"),%L)) FROM %I.%I t;',tablename,'','',schemaname,tablename)
FROM pg_tables WHERE schemaname='magical_seal' AND tablename NOT IN ('sessions','telegram_login_proofs') ORDER BY tablename COLLATE "C"
\gexec
SELECT format('SELECT %L,last_value,is_called FROM %I.%I;',sequencename,schemaname,sequencename)
FROM pg_sequences WHERE schemaname='magical_seal' ORDER BY sequencename COLLATE "C"
\gexec
