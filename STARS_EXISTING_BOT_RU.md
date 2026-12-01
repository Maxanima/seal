# Telegram Stars — existing bot rollout

Owner decision: use the existing Magical Seal bot; no separate Telegram test bot required. Open registration remains unchanged. The existing app has real checkout hard-disabled and no live configured price packs. This PR does not change that switch.

## Owner-only reconciliation and refunds
Run stars-operator.mjs on a trusted owner-controlled computer, not in a public web endpoint or CI. Use the existing bot token locally (never paste into chat or GitHub); set EXPECTED_BOT_ID to its numeric bot ID, EXPECTED_WEBHOOK_URL to the known /stars/webhook address. Use a verified-TLS read-only PostgreSQL connection for STARS_READONLY_DATABASE_URL and trusted CA configuration. Restrict operator access and protect local records.

- node stars-operator.mjs webhook-info — read-only checks expected URL, pending updates, error flag and allowed updates; no webhook changes.
- Set STARS_ORDER_ID to the actual paid order UUID from the support case. node stars-operator.mjs inspect checks the original Telegram transaction, account, amount, invoice payload and refund status against the database. No balance changes. Incomplete or conflicting history must be manually reviewed.
- Only after approving a legitimate refund and recording the decision in the support ticket, use CONFIRM_STARS_REFUND equal to that exact order UUID and STARS_AUDIT_DIR pointing to an owner-only private directory on a durable local filesystem. node stars-operator.mjs refund submits the original charge ID and user ID to refundStarPayment. Use one operator and one persistent audit directory; preserve and back up intent records. Never delete an intent to retry. If the response is uncertain, inspect Telegram history and reconcile manually.
- This tool never claws back game items or alters game balances. Adopt an explicit policy for unused and already-spent items, repeated abuse, externally initiated chargebacks, and record game-side reconciliation in Support before commercial rollout. No automatic confiscation or negative balances. Refunds not initiated with this script require reconciliation too.

## Activation
1. Owner approves exact XTR prices and applicable purchase/refund terms and genuine public support contact.
2. Verify existing webhook delivery and /paysupport on the actual bot. No new bot. Test with mocked payment events first; no real charges.
3. Approve controlled live pilot (existing bot, restricted checkout access, not registration). A real low-value purchase/refund requires separate approval and real Stars; a refunded transaction is not a guarantee of zero cost. Check grant exactly once, receipt, refund and support record before enabling checkout for all.
4. Implement/approve refund accounting and reconcile external chargebacks, complete owner backup. Production switch remains disabled pending these requirements.

No real Telegram API call, refund, payment or price write performed for this PR. The test runner from PR #16 is optional and no longer required for the chosen workflow.
