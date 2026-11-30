BEGIN;
ALTER TABLE magical_seal.promo_codes ADD COLUMN spheres integer NOT NULL DEFAULT 0 CHECK(spheres BETWEEN 0 AND 100000);
ALTER TABLE magical_seal.promo_codes DROP CONSTRAINT promo_codes_check;
ALTER TABLE magical_seal.promo_codes ADD CONSTRAINT promo_codes_reward_check CHECK(spheres+traversal_seals+fate_seals>0);
CREATE OR REPLACE FUNCTION magical_seal.redeem_profile_promo(uid uuid, req uuid, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'magical_seal'
AS $function$
DECLARE k text:=upper(btrim(p_code)); p magical_seal.promo_codes%ROWTYPE; old magical_seal.actions%ROWTYPE; r jsonb; b bigint; f bigint; rev bigint; balance bigint;
BEGIN
 IF uid IS NULL OR req IS NULL OR k IS NULL OR k !~ '^[A-Z0-9_-]{4,48}$' THEN RAISE EXCEPTION 'invalid promo code' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=uid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player' USING ERRCODE='22023'; END IF;
 SELECT * INTO old FROM magical_seal.actions WHERE player_id=uid AND request_id=req;
 IF FOUND THEN
  IF old.action<>'redeem_promo' OR old.input<>jsonb_build_object('code',k) THEN RAISE EXCEPTION 'request conflict' USING ERRCODE='22023'; END IF;
  RETURN old.result;
 END IF;
 SELECT * INTO p FROM magical_seal.promo_codes WHERE code=k FOR UPDATE;
 IF NOT FOUND OR NOT p.active OR (p.expires_at IS NOT NULL AND p.expires_at<=clock_timestamp()) OR (p.max_uses IS NOT NULL AND p.uses>=p.max_uses) OR EXISTS(SELECT 1 FROM magical_seal.promo_redemptions WHERE code=k AND player_id=uid) THEN
  RAISE EXCEPTION 'promo unavailable' USING ERRCODE='22023';
 END IF;
 UPDATE magical_seal.aporia_reserve SET bonus=bonus+p.traversal_seals,fates=fates+p.fate_seals WHERE player_id=uid RETURNING bonus,fates INTO b,f;
 IF NOT FOUND THEN RAISE EXCEPTION 'APORIA unavailable' USING ERRCODE='22023'; END IF;
 UPDATE magical_seal.promo_codes SET uses=uses+1 WHERE code=k;
 INSERT INTO magical_seal.promo_redemptions(code,player_id,request_id) VALUES(k,uid,req);
 UPDATE magical_seal.players SET spheres=spheres+p.spheres,revision=revision+1 WHERE id=uid RETURNING revision,spheres INTO rev,balance;
 r:=jsonb_build_object('request_id',req,'revision',rev::text,'spheres',p.spheres,'sphere_balance',balance::text,'traversal_seals',p.traversal_seals,'fate_seals',p.fate_seals,'bonus',b,'fates',f);
 INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(uid,req,'redeem_promo',jsonb_build_object('code',k),r);
 IF p.spheres>0 THEN INSERT INTO magical_seal.ledger(player_id,request_id,currency,delta,balance_after) VALUES(uid,req,'SPHERES',p.spheres,balance); END IF;
 RETURN r;
END $function$;
INSERT INTO magical_seal.promo_codes(code,spheres) VALUES('SEAL500',500);
COMMIT;
