#!/usr/bin/env bash
# Validate the owner backup utility against ONLY the disposable Docker test cluster.
set -euo pipefail
cd "$(dirname "$0")"
[[ "${CONFIRM_DISPOSABLE_TEST:-}" == YES && "${MIGRATION_DATABASE_URL:-}" == 'postgresql://postgres:local_test_admin_only@127.0.0.1:55494/magical_seal_test' ]] || exit 1
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
chmod 700 "$tmp"; mkdir -m 700 "$tmp/bin" "$tmp/out" "$tmp/gnupg"
export GNUPGHOME="$tmp/gnupg"
gpg --batch --passphrase '' --quick-generate-key 'Disposable Magical Seal Backup Test' default default 1d
fingerprint=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="fpr"{print $10;exit}')
# Wrappers route the *real* PostgreSQL tools to the local test DB, never the cloud.
for cmd in psql pg_dump; do
 printf '#!/usr/bin/env bash\nexec docker compose -p magical-seal-local-test exec -T db %s -U postgres -d magical_seal_test "$@"\n' "$cmd" > "$tmp/bin/$cmd"
done
printf '#!/usr/bin/env bash\nexec docker compose -p magical-seal-local-test exec -T db pg_restore "$@"\n' > "$tmp/bin/pg_restore"
chmod 700 "$tmp/bin/"*
# Confirm that the encrypted backup/restore also preserves the new inactive catalog.
"$tmp/bin/psql" -X -q -v ON_ERROR_STOP=1 < approved-stars-catalog.sql
(
 unset DATABASE_URL PGPASSWORD
 export PATH="$tmp/bin:$PATH" PGSERVICE=disposable BACKUP_RECIPIENT="$fingerprint" BACKUP_DIR="$tmp/out" CONFIRM_MAGICAL_SEAL_BACKUP=YES
 bash backup-game.sh
)
(cd "$tmp/out"; sha256sum -c ./*.sha256)
archive=("$tmp/out/"*.dump.gpg)
[[ ${#archive[@]} -eq 1 ]]
gpg --batch --decrypt "${archive[0]}" | "$tmp/bin/pg_restore" -l > "$tmp/toc"
grep -q 'TABLE DATA magical_seal players' "$tmp/toc"
grep -q 'TABLE DATA magical_seal ledger' "$tmp/toc"
if grep -Eq 'TABLE DATA magical_seal (sessions|telegram_login_proofs) ' "$tmp/toc"; then echo 'Session data unexpectedly included'; exit 1; fi
# Compare actual restored encrypted data against the quiescent synthetic source.
source_fp=$("$tmp/bin/psql" -X -q -At -v ON_ERROR_STOP=1 < restore-game-fingerprint.sql | sha256sum)
source_fp=${source_fp%% *}
(
 unset DATABASE_URL PGPASSWORD DOCKER_HOST DOCKER_CONTEXT
 export CONFIRM_MAGICAL_SEAL_RESTORE=ISOLATED
 # Explicitly use the local socket and official image for this disposable CI test.
 docker --host unix:///var/run/docker.sock pull postgres:17
 # Rejection checks must run before a container is created.
 cp "${archive[0]}.sha256" "$tmp/checksum"
 printf 'invalid\n' > "${archive[0]}.sha256"
 if bash restore-game.sh "${archive[0]}"; then echo 'Corrupt checksum accepted'; exit 1; fi
 cp "$tmp/checksum" "${archive[0]}.sha256"
 if CONFIRM_MAGICAL_SEAL_RESTORE=NO bash restore-game.sh "${archive[0]}"; then echo 'Missing isolated confirmation accepted'; exit 1; fi
 bash restore-game.sh "${archive[0]}" | tee "$tmp/restore-result"
 grep -Fx "RESTORE DATA FINGERPRINT: $source_fp" "$tmp/restore-result"
)
echo 'ENCRYPTED BACKUP DRILL PASS: checksum, decryption, actual isolated restore, content fingerprints match, session exclusions; disposable database only'
