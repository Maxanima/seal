#!/usr/bin/env bash
set -euo pipefail
umask 077
archive=$(cd "${1:?Pass backup directory}" && pwd)
(cd "$archive"; sha256sum -c SHA256SUMS)
command -v docker >/dev/null
name="ms-restore-$$-$RANDOM"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
docker run --rm -d --name "$name" --network none -e POSTGRES_HOST_AUTH_METHOD=trust postgres:17 >/dev/null
for ((i=0;i<60;i++)); do
 if docker exec "$name" pg_isready -U postgres >/dev/null 2>&1; then break; fi
 sleep 1
done
docker exec -i "$name" psql -X -U postgres -v ON_ERROR_STOP=1 < "$(dirname "$0")/../local-db/bootstrap.sql"
docker exec -i "$name" pg_restore -U postgres -d postgres --exit-on-error --single-transaction --no-owner --no-privileges < "$archive/game.dump"
docker exec -i "$name" psql -X -U postgres -v ON_ERROR_STOP=1 <<'SQL'
DO $$ BEGIN
 IF to_regclass('magical_seal.players') IS NULL OR to_regclass('magical_seal.aporia_trace') IS NULL OR to_regprocedure('magical_seal.visual_snapshot_main(uuid)') IS NULL THEN RAISE EXCEPTION 'Missing beta objects'; END IF;
END $$;
SELECT count(*) AS restored_players FROM magical_seal.players;
SQL
printf 'Isolated restore drill PASS (schema and player count; ACLs require separate reconstruction).\n'
