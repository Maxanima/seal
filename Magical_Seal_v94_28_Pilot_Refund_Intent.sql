BEGIN;
SET LOCAL lock_timeout='3s';
ALTER TABLE magical_seal.star_orders ADD COLUMN pilot_refund_intent_at timestamptz,
 ADD CONSTRAINT pilot_refund_intent_valid CHECK(pilot_refund_intent_at IS NULL OR (request_id='00000000-0000-4000-8000-000000000001'::uuid AND product='spheres' AND pack=10 AND amount=1 AND paid_at IS NOT NULL AND charge_id IS NOT NULL));
COMMIT;
