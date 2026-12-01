#!/usr/bin/env bash
# Owner-operated logical backup. Use a trusted machine, NOT Render/GitHub Actions.
# PostgreSQL connection via local libpq service + .pgpass; never put passwords in arguments.
set -euo pipefail
umask 077
die(){ printf '%s\n' "$*" >&2; exit 1; }
[[ "${CONFIRM_MAGICAL_SEAL_BACKUP:-}" == YES ]] || die 'Set CONFIRM_MAGICAL_SEAL_BACKUP=YES after verifying the source.'
[[ -n "${PGSERVICE:-}" && -n "${BACKUP_RECIPIENT:-}" && -n "${BACKUP_DIR:-}" ]] || die 'Set PGSERVICE, BACKUP_RECIPIENT (full GPG fingerprint), BACKUP_DIR.'
[[ "$BACKUP_RECIPIENT" =~ ^[A-Fa-f0-9]{40,64}$ ]] || die 'Use the full GPG fingerprint.'
[[ -z "${PGPASSWORD:-}" && -z "${DATABASE_URL:-}" ]] || die 'Do not pass password or DATABASE_URL in the environment. Use a protected libpq password file.'
export PGSSLMODE=verify-full PGCONNECT_TIMEOUT=10
for cmd in pg_dump pg_restore psql gpg mktemp sha256sum realpath stat; do command -v "$cmd" >/dev/null || die "Missing $cmd"; done
[[ -d "$BACKUP_DIR" && -w "$BACKUP_DIR" ]] || die 'Create a private backup directory first.'
dir=$(realpath "$BACKUP_DIR")
[[ $(stat -c %a "$dir") == 700 && $(stat -c %u "$dir") == $(id -u) ]] || die 'Use a 0700 backup directory owned by the current user.'
repo=$(cd "$(dirname "$0")" && pwd -P)
[[ "$dir" != "$repo" && "$dir" != "$repo/"* ]] || die 'Backup directory must be outside the repository.'
gpg --batch --list-secret-keys "$BACKUP_RECIPIENT" >/dev/null 2>&1 || die 'An accessible private key is required to verify this archive.'
# Check schema/role without reading any player data. Source identity is chosen by the operator.
[[ "$(psql -X -At -v ON_ERROR_STOP=1 -c "SELECT to_regclass('magical_seal.players') IS NOT NULL AND to_regclass('magical_seal.actions') IS NOT NULL")" == t ]] || die 'Magical Seal schema not found.'
stamp=$(date -u +%Y%m%dT%H%M%SZ)
out="$dir/magical-seal-$stamp.dump.gpg"
[[ ! -e "$out" && ! -e "$out.sha256" ]] || die 'Archive already exists.'
tmp=$(mktemp "$dir/.magical-seal-XXXXXX")
checksum=$(mktemp "$dir/.magical-seal-sha-XXXXXX")
trap 'rm -f -- "$tmp" "$checksum"' EXIT
# No plaintext archive on disk. Session/proof records are intentionally omitted;
# all game balances, ledger, figures and support history remain in the schema dump.
pg_dump --format=custom --schema=magical_seal --exclude-table-data=magical_seal.sessions --exclude-table-data=magical_seal.telegram_login_proofs --lock-wait-timeout=5000 |
 gpg --batch --yes --trust-model always --recipient "$BACKUP_RECIPIENT" --encrypt --output "$tmp"
[[ -s "$tmp" ]] || die 'Empty encrypted archive.'
# Validate decryption and the entire archive data stream, without executing SQL.
gpg --decrypt "$tmp" | pg_restore --exit-on-error --file=/dev/null
# Atomic no-overwrite publication; the digest refers only to encrypted bytes.
digest=$(sha256sum "$tmp"); printf '%s  %s\n' "${digest%% *}" "$(basename "$out")" > "$checksum"
ln "$tmp" "$out"
ln "$checksum" "$out.sha256"
printf 'Encrypted backup verified: %s\n' "$out"
