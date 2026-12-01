# Stage 22.4 — Pre-Beta Readiness & Testing
Audit 2026-12-01 UTC. Status: IN PROGRESS / NO-GO for invitations until required gates close.
Candidate tested: de3b458b85ee6d1ab0461e23b55cf82fc93bb274 (PR #13).
Merged into main as 98408b72e02fd8026059bea68a3ee7a618c97e34. Render deployment dep-dc7f2mc0916s73fg76qg confirmed LIVE at 16:10:40 UTC; code from PR #13 only. Audit PR #14 retargeted to main.

## Evidence
- Regression [46668271369](https://github.com/Maxanima/seal/actions/runs/46668271369): 214/214, zero failures; SQL/HTTP, exactly-once generation/mining, APORIA, session isolation, marketplace concurrency, News/Support, admin, browser smoke. Payment creation disabled in test.
- Interface [46668271589](https://github.com/Maxanima/seal/actions/runs/46668271589): Chromium and WebKit, six viewports each; damaged recovery storage, missing Web Locks and Lite graphics checks passed.
- Disposable local load test: 10/10, 25/25, 88/100, 377/500, 523/1000 simultaneous snapshot requests successful; remainder 429. 1000 batched snapshots all 200, p95 14 ms; mixed reads all 200, p95 9 ms; recovery 10/10. Loopback cap 12000/min, concurrency cap 24; not Render capacity evidence.
- Disposable PostgreSQL: 44 table/sequence fingerprints matched, encrypted restore, checksum, structural/economic validation passed. No live backup exported.
- Live Closed Beta database: ACTIVE_HEALTHY, PostgreSQL 17.12, 42/42 game tables RLS, no security advisor findings, 11 informational unused indexes retained. Read-only prebeta-integrity.sql: all ten checks PASS, including latest ledger balances where ledger entries exist, table/RPC ACLs and runtime role. Two accounts, nine unexpired sessions (not online count). Supabase migration registry reports 34 entries; previous repository CI reported 52 migration files; registry includes consolidated magical_seal_rc1_base_25 and rc6 snapshot/trace upgrade plus environment-specific corrections. Count mismatch is explained by differing granularity; full schema equivalence not proven. Do not replay migrations blindly.
- Owner reports app works on physical Android and iPhone. Prior live deployment was 22.2 (4ba6cbf); fresh physical validation of deployed 22.3, detailed matrix, reconnect/recovery and WebView behavior remains required.
- Vercel status failure indicates build rate limit, not evidence of Render outage. Render workspace confirmed by owner. Prior live deployment had zero returned warn/error logs since 13:13:15 UTC. New build npm audit reported 0 vulnerabilities; startup preflight verified TLS, runtime privileges and game security boundaries, zero configured Stars packs; server listening, registration/access open, maintenance off. Render Free, one instance, 0.15 CPU, 512 MiB RAM; pre-deploy last RAM 60.9 MiB, CPU 0.000135 cores (0.09% of limit); HTTP metric series absent. External /health and /ready probe failed in this environment due to DNS resolution, not an HTTP failure. Live healthCheckPath remains empty; render.yaml already specifies /ready but connector has no direct update for existing service; owner must configure dashboard. Do not apply a blueprint that could change unrelated settings or regenerate webhook secrets.

## Release gates (original PUBLIC_LAUNCH_CHECKLIST_RU.md remains authoritative)
| Gate | Status | Evidence required |
|---|---|---|
| P0-1 real backup | OPEN | Owner-managed encrypted live export and independent restore; key/storage, RPO/RTO, verify invariants. No secrets or archive in GitHub/chat. |
| P0-2 public contact and legal | OPEN | Owner/operator, independent mailbox test, final notices/rules. |
| P0-3 devices | PARTIAL | Owner basic Android/iPhone PASS; verify candidate build and full physical matrix. |
| P0-4 health check | OPEN | Workspace and live SHA confirmed; configure /ready in dashboard, verify independent external HTTP probe. |
| P0-5 admission/proxy | OPEN | Validate trusted proxy and actual rate limits; invite-only rollout after gates. |
| P0-6 real capacity | OPEN | Controlled measurement in approved environment under real quotas. No load against live service in this audit. |

## Repeatable process
1. Run prebeta-integrity.sql with trusted operator on approved DB; every count must be zero, and SQL errors block release. It is a read-only diagnostic, not a migration or full security audit.
2. Re-run GitHub CI for the exact candidate commit after changes; check regression, both browser engines, isolated SQL/HTTP/load/restore.
3. Verify deployed SHA, real /health and /ready, logs and limits; correlate with physical device tests.
4. Complete P0 gates and only then consider 5–10 invited testers; no payment activation, paid services, public advertising, or data changes authorized by this report.

PR #13 mobile compatibility changes deployed to existing beta; no audit PR gameplay changes, DB migrations, manual live DB writes or new paid services. Normal startup/session cleanup may occur. Do not treat an isolated synthetic test as live load capacity.

## Stage 23 update (2026-12-01)
PR #15 exact head 1743e56c33a632273a1e99e86162acc89343b53a: regression 46690636878 and interface 46690636602 successful, 216/216, Chromium/WebKit; merged as 40ea141d8448f03d91f81c24b78a2b35d0c282ea. Player settings hide development controls and admin diagnostics, retain graphics and recovery; Stars catalog and /paysupport prepared, production checkout hard-disabled. Registration paused in Render (live deploy dep-dc7fe8l9el5s73dbm490, startup confirmed; existing accounts retain access), no invitations. New code deploy requested separately. Owner deferred Health Check. PR #16 provides an isolated test-only Stars runner and procedure; no actual Telegram test transaction or production refund. Owner backup/restore, public contact, approved invite IDs, test bot and payment/refund readiness remain open. No new paid services or commercial price configuration.

## Owner decision: open beta registration (2026-12-01)
The owner explicitly permits anyone to register and play; the earlier invite-only/paused registration decision is superseded. Render REGISTRATION_MODE changed to open; configuration deployment dep-dc7fgq97lnhs73bfa8o0 requested. No approved invite list is required for this open-registration policy. Existing account and admin authorization, real payment lock and free hosting remain unchanged. Backup/contact/operational risks remain documented, not silently marked complete. This is open access to the beta, not a claim of mass-launch capacity.
