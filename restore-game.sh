#!/usr/bin/env bash
# Owner-operated drill. Never accepts a destination URL or a running database.
set -euo pipefail
umask 077
die(){ printf '%s\n' "$*" >&2; exit 1; }
[[ "${CONFIRM_MAGICAL_SEAL_RESTORE:-}" == ISOLATED ]] || die 'Set CONFIRM_MAGICAL_SEAL_RESTORE=ISOLATED after reviewing the local-only procedure.'
[[ $# == 1 ]] || die 'Usage: bash restore-game.sh /private/path/magical-seal-YYYYMMDDTHHMMSSZ.dump.gpg'
for cmd in docker gpg sha256sum realpath stat; do command -v "$cmd" >/dev/null || die "Missing $cmd"; done
[[ -z "${DATABASE_URL:-}" && -z "${PGPASSWORD:-}" && -z "${DOCKER_HOST:-}" && -z "${DOCKER_CONTEXT:-}" ]] || die 'Unset database credentials and remote Docker context variables.'
[[ -f "$1" && ! -L "$1" ]] || die 'Expected a regular encrypted archive.'
archive=$(realpath "$1"); name=$(basename "$archive")
[[ "$name" =~ ^magical-seal-[0-9]{8}T[0-9]{6}Z\.dump\.gpg$ ]] || die 'Unexpected archive filename.'
[[ -f "$archive.sha256" && ! -L "$archive.sha256" ]] || die 'Missing checksum sidecar.'
[[ $(stat -c %a "$(dirname "$archive")") == 700 && $(stat -c %a "$archive") == 600 && $(stat -c %a "$archive.sha256") == 600 ]] || die 'Use a private 0700 directory and 0600 archive/checksum files.'
# Compare only the selected file, never follow a path from a checksum file.
expected=$(cat "$archive.sha256")
actual=$(sha256sum "$archive"); actual=${actual%% *}
[[ "$expected" == "$actual  $name" ]] || die 'Encrypted archive checksum mismatch.'
repo=$(cd "$(dirname "$0")" && pwd -P)
# Local Unix socket only; no cloud database destination or user-supplied Docker image.
d=(docker --host unix:///var/run/docker.sock)
"${d[@]}" image inspect postgres:17 >/dev/null 2>&1 || die 'Install local Docker and pull the official postgres:17 image first.'
cid=''
cleanup(){ if [[ "$cid" =~ ^[a-f0-9]{64}$ ]]; then "${d[@]}" rm -f -v "$cid" >/dev/null 2>&1 || printf 'WARNING: remove isolated container %s manually.\n' "$cid" >&2; fi; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
start=$SECONDS
cid=$("${d[@]}" run --pull=never --network none --rm -d --tmpfs /var/lib/postgresql/data:rw,nosuid,nodev,size=1g -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=magical_seal_restore postgres:17)
[[ "$cid" =~ ^[a-f0-9]{64}$ ]] || die 'Unexpected container ID.'
db=("${d[@]}" exec -i "$cid" psql -X -q -U postgres -d magical_seal_restore -v ON_ERROR_STOP=1)
# TCP readiness inside the isolated container excludes entrypoint's temporary socket-only server.
ready=no
for ((i=0;i<60;i++)); do if "${d[@]}" exec "$cid" pg_isready -h 127.0.0.1 -U postgres -d magical_seal_restore >/dev/null 2>&1; then ready=yes; break; fi; sleep 1; done
[[ "$ready" == yes ]] || die 'Isolated PostgreSQL failed to start.'
"${db[@]}" <<'SQL'
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE ROLE ms_runtime NOLOGIN NOBYPASSRLS;
CREATE SCHEMA auth;
CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULL::uuid $$;
GRANT USAGE ON SCHEMA auth TO authenticated;
CREATE SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
SQL
# Stream directly into the local container; preserve owners, ACL and policies. No --clean.
gpg --batch --decrypt "$archive" | "${d[@]}" exec -i "$cid" pg_restore -U postgres -d magical_seal_restore --exit-on-error --single-transaction
"${db[@]}" -At < "$repo/restore-game-verify.sql"
fingerprint=$("${db[@]}" -At < "$repo/restore-game-fingerprint.sql" | sha256sum)
printf 'RESTORE DATA FINGERPRINT: %s\n' "${fingerprint%% *}"
printf 'ISOLATED ENCRYPTED RESTORE PASS: %ss; local container removed on exit.\n' "$((SECONDS-start))"
