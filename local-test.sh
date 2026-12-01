#!/usr/bin/env bash
# Dedicated disposable Docker environment. No real Telegram or payments.
set -euo pipefail
cd "$(dirname "$0")"
export MIGRATION_DATABASE_URL='postgresql://postgres:local_test_admin_only@127.0.0.1:55494/magical_seal_test'
export DATABASE_URL='postgresql://ms_runtime:local_test_runtime_only@127.0.0.1:55494/magical_seal_test'
export CONFIRM_FRESH_STAGING=YES CONFIRM_DISPOSABLE_TEST=YES
command -v docker >/dev/null || { echo 'Install Docker with Compose first'; exit 1; }
test -d node_modules/pg || { echo 'Run npm install first'; exit 1; }
docker compose -p magical-seal-local-test up -d --wait db
npm run db:install
npm run test:db
node load-smoke.mjs
node admin-db-smoke.mjs
bash restore-drill.sh
bash backup-game-test.sh
