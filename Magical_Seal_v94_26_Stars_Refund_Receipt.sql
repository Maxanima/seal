BEGIN;
SET LOCAL lock_timeout='3s';
ALTER TABLE magical_seal.star_orders
 ADD COLUMN refund_received_at timestamptz,
 ADD COLUMN refund_update_id bigint,
 ADD CONSTRAINT star_refund_valid CHECK ((refund_received_at IS NULL AND refund_update_id IS NULL) OR (refund_received_at IS NOT NULL AND refund_update_id IS NOT NULL AND refund_update_id>=0 AND charge_id IS NOT NULL AND paid_at IS NOT NULL));
CREATE UNIQUE INDEX star_refund_update_unique ON magical_seal.star_orders(refund_update_id) WHERE refund_update_id IS NOT NULL;
-- No new grants, public exposure, currency changes or financial mutation.
COMMIT;
