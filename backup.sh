#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${PGSERVICE:?Configure a private libpq service for the beta database}"
: "${BACKUP_DIR:?Set a private backup directory outside the web root}"
for cmd in pg_dump pg_restore sha256sum; do command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }; done
mkdir -p -- "$BACKUP_DIR"
work=$(mktemp -d "$BACKUP_DIR/.backup.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
pg_dump --format=custom --schema=magical_seal --no-owner --no-privileges --file="$work/game.dump"
pg_restore --list "$work/game.dump" > "$work/catalog.txt"
grep -q 'TABLE DATA magical_seal players ' "$work/catalog.txt"
(cd "$work"; sha256sum game.dump catalog.txt > SHA256SUMS)
name="magical-seal-$(date -u +%Y%m%dT%H%M%SZ)-${work##*.}"
mv -T -- "$work" "$BACKUP_DIR/$name"
printf 'Backup created: %s\n' "$BACKUP_DIR/$name"
