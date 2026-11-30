#!/usr/bin/env bash
# ONLY the disposable compose cluster created by local-test.sh.
set -euo pipefail
cd "$(dirname "$0")"
[[ "${CONFIRM_DISPOSABLE_TEST:-}" == YES ]] || { echo 'Disposable confirmation required'; exit 1; }
[[ "${MIGRATION_DATABASE_URL:-}" == 'postgresql://postgres:local_test_admin_only@127.0.0.1:55494/magical_seal_test' ]] || { echo 'Unexpected source'; exit 1; }
dc=(docker compose -p magical-seal-local-test exec -T db)
src=magical_seal_test
dst=magical_seal_restore_test
tmp="$(mktemp -d)"
chmod 700 "$tmp"
trap 'rm -rf "$tmp"' EXIT
start=$SECONDS
"${dc[@]}" pg_dump -U postgres -d "$src" -Fc > "$tmp/archive.dump"
test -s "$tmp/archive.dump"
"${dc[@]}" pg_restore -l < "$tmp/archive.dump" > "$tmp/toc"
test -s "$tmp/toc"
# Never overwrite an existing database. This is a second DB in the local test cluster.
"${dc[@]}" createdb -U postgres -T template0 "$dst"
"${dc[@]}" pg_restore -U postgres -d "$dst" --exit-on-error --single-transaction < "$tmp/archive.dump"
# Compare every game table, row counts AND content digest, then sequence state.
fingerprint(){
 "${dc[@]}" psql -U postgres -d "$1" -X -At -v ON_ERROR_STOP=1 <<'SQL'
SELECT format('SELECT %L, count(*), md5(coalesce(string_agg(md5(to_jsonb(t)::text),%L ORDER BY md5(to_jsonb(t)::text)),%L)) FROM %I.%I t;',tablename,'','',schemaname,tablename)
FROM pg_tables WHERE schemaname='magical_seal' ORDER BY tablename
\gexec
SELECT 'sequence',sequencename,last_value FROM pg_sequences WHERE schemaname='magical_seal' ORDER BY sequencename;
SQL
}
fingerprint "$src" > "$tmp/source"
fingerprint "$dst" > "$tmp/restored"
cmp "$tmp/source" "$tmp/restored"
# Validate role boundaries and invalidate restored credentials before hypothetical cutover.
source_sessions=$("${dc[@]}" psql -U postgres -d "$src" -X -At -v ON_ERROR_STOP=1 -c 'SELECT count(*) FROM magical_seal.sessions')
"${dc[@]}" psql -U postgres -d "$dst" -X -v ON_ERROR_STOP=1 <<'SQL'
DO $$
BEGIN
 IF has_schema_privilege('anon','magical_seal','USAGE') OR has_schema_privilege('authenticated','magical_seal','USAGE') THEN RAISE EXCEPTION 'restored schema exposed'; END IF;
 IF (SELECT count(*) FROM magical_seal.players)=0 THEN RAISE EXCEPTION 'no restored players'; END IF;
 IF EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='magical_seal' AND c.relkind='r' AND NOT c.relrowsecurity) THEN RAISE EXCEPTION 'restored RLS missing'; END IF;
END $$;
DELETE FROM magical_seal.sessions;
DELETE FROM magical_seal.telegram_login_proofs;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM magical_seal.sessions) OR EXISTS(SELECT 1 FROM magical_seal.telegram_login_proofs) THEN RAISE EXCEPTION 'credential reset failed'; END IF; END $$;
SQL
test "$source_sessions" = "$("${dc[@]}" psql -U postgres -d "$src" -X -At -v ON_ERROR_STOP=1 -c 'SELECT count(*) FROM magical_seal.sessions')"
echo "RESTORE DRILL PASS: $(wc -l < "$tmp/source") table/sequence fingerprints match, RLS checked, restored sessions revoked, source unchanged; elapsed $((SECONDS-start))s"
