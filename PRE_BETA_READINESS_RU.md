# Stage 22.4 — Pre-Beta Readiness & Testing
Audit 2026-12-01 UTC. Status: IN PROGRESS / NO-GO for invitations until required gates close.
Candidate: de3b458b85ee6d1ab0461e23b55cf82fc93bb274 (draft PR #13).
Main observed: 4ba6cbfae76222e588af60970c30a558c74c23cb. Candidate not proven live.

## Evidence
- Regression [46668271369](https://github.com/Maxanima/seal/actions/runs/46668271369): 214/214, zero failures; SQL/HTTP, exactly-once generation/mining, APORIA, session isolation, marketplace concurrency, News/Support, admin, browser smoke. Payment creation disabled in test.
- Interface [46668271589](https://github.com/Maxanima/seal/actions/runs/46668271589): Chromium and WebKit, six viewports each; damaged recovery storage, missing Web Locks and Lite graphics checks passed.
- Disposable local load test: 10/10, 25/25, 88/100, 377/500, 523/1000 simultaneous snapshot requests successful; remainder 429. 1000 batched snapshots all 200, p95 14 ms; mixed reads all 200, p95 9 ms; recovery 10/10. Loopback cap 12000/min, concurrency cap 24; not Render capacity evidence.
- Disposable PostgreSQL: 44 table/sequence fingerprints matched, encrypted restore, checksum, structural/economic validation passed. No live backup exported.
- Live Closed Beta database: ACTIVE_HEALTHY, PostgreSQL 17.12, 42/42 game tables RLS, no security advisor findings, 11 informational unused indexes retained. Read-only prebeta-integrity.sql: all ten checks PASS, including latest ledger balances where ledger entries exist, table/RPC ACLs and runtime role. Two accounts, nine unexpired sessions (not online count). Supabase migration registry reports 34 entries; previous repository CI reported 52 migration files; reconcile registry versus repo history rather than assume missing schema or replay migrations blindly.
- Owner reports app works on physical Android and iPhone. Exact commit/build, detailed matrix, reconnect/recovery and WebView behavior not yet confirmed.
- Vercel status failure indicates build rate limit, not evidence of Render outage. External probes from this session failed due to unavailable network/DNS. Render connector needs explicit workspace selection; no service config changed.

## Release gates (original PUBLIC_LAUNCH_CHECKLIST_RU.md remains authoritative)
| Gate | Status | Evidence required |
|---|---|---|
| P0-1 real backup | OPEN | Owner-managed encrypted live export and independent restore; key/storage, RPO/RTO, verify invariants. No secrets or archive in GitHub/chat. |
| P0-2 public contact and legal | OPEN | Owner/operator, independent mailbox test, final notices/rules. |
| P0-3 devices | PARTIAL | Owner basic Android/iPhone PASS; verify candidate build and full physical matrix. |
| P0-4 health check | OPEN | Confirm Render workspace, inspect live SHA, configure /ready via permitted interface and verify deployment/probe. |
| P0-5 admission/proxy | OPEN | Validate trusted proxy and actual rate limits; invite-only rollout after gates. |
| P0-6 real capacity | OPEN | Controlled measurement in approved environment under real quotas. No load against live service in this audit. |

## Repeatable process
1. Run prebeta-integrity.sql with trusted operator on approved DB; every count must be zero, and SQL errors block release. It is a read-only diagnostic, not a migration or full security audit.
2. Re-run GitHub CI for the exact candidate commit after changes; check regression, both browser engines, isolated SQL/HTTP/load/restore.
3. Verify deployed SHA, real /health and /ready, logs and limits; correlate with physical device tests.
4. Complete P0 gates and only then consider 5–10 invited testers; no payment activation, paid services, public advertising, or data changes authorized by this report.

No gameplay changes, DB migrations, live database writes, production deploys, or paid services in this audit. Do not treat an isolated synthetic test as live load capacity.
