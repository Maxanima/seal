BEGIN;
SET LOCAL lock_timeout='3s';
ALTER TABLE magical_seal.star_orders ADD COLUMN pilot_precheckout_id text,
 ADD CONSTRAINT stars_pilot_precheckout_valid CHECK(pilot_precheckout_id IS NULL OR (request_id='00000000-0000-4000-8000-000000000001'::uuid AND product='spheres' AND pack=10 AND amount=1 AND length(pilot_precheckout_id) BETWEEN 1 AND 256));
COMMIT;
