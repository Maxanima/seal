BEGIN;
SET LOCAL lock_timeout='3s';
ALTER TABLE magical_seal.star_orders ADD COLUMN public_precheckout_id text,ADD COLUMN purchase_terms_version text;
ALTER TABLE magical_seal.star_orders ADD CONSTRAINT public_precheckout_valid CHECK(public_precheckout_id IS NULL OR (length(public_precheckout_id) BETWEEN 1 AND 256 AND purchase_terms_version IS NOT NULL AND request_id<>'00000000-0000-4000-8000-000000000001'::uuid));
COMMIT;
