-- Profile-only APORIA promo rewards; no active codes seeded.
BEGIN;
CREATE TABLE magical_seal.promo_codes (
 code text PRIMARY KEY CHECK(code ~ '^[A-Z0-9_-]{4,48}$'),
 traversal_seals integer NOT NULL DEFAULT 0 CHECK(traversal_seals BETWEEN 0 AND 10000),
 fate_seals integer NOT NULL DEFAULT 0 CHECK(fate_seals BETWEEN 0 AND 1000),
 active boolean NOT NULL DEFAULT true,
 expires_at timestamptz,
 max_uses integer CHECK(max_uses>0),
 uses integer NOT NULL DEFAULT 0 CHECK(uses>=0),
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(traversal_seals+fate_seals>0),
 CHECK(max_uses IS NULL OR uses<=max_uses)
);
CREATE TABLE magical_seal.promo_redemptions (
 code text NOT NULL REFERENCES magical_seal.promo_codes(code),
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 request_id uuid NOT NULL,
 redeemed_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(code,player_id),
 UNIQUE(player_id,request_id)
);
ALTER TABLE magical_seal.promo_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.promo_redemptions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.promo_codes,magical_seal.promo_redemptions FROM PUBLIC,anon,authenticated,service_role;
DO $roles$ BEGIN
 IF to_regrole('ms_runtime') IS NOT NULL THEN REVOKE ALL ON magical_seal.promo_codes,magical_seal.promo_redemptions FROM ms_runtime; END IF;
 IF to_regrole('ms_beta_login') IS NOT NULL THEN REVOKE ALL ON magical_seal.promo_codes,magical_seal.promo_redemptions FROM ms_beta_login; END IF;
END $roles$;
CREATE FUNCTION magical_seal.redeem_profile_promo(uid uuid,req uuid,p_code text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $fn$
DECLARE k text:=upper(btrim(p_code)); p magical_seal.promo_codes%ROWTYPE; old magical_seal.actions%ROWTYPE; r jsonb; b bigint; f bigint; rev bigint;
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
 UPDATE magical_seal.players SET revision=revision+1 WHERE id=uid RETURNING revision INTO rev;
 r:=jsonb_build_object('request_id',req,'revision',rev::text,'traversal_seals',p.traversal_seals,'fate_seals',p.fate_seals,'bonus',b,'fates',f);
 INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(uid,req,'redeem_promo',jsonb_build_object('code',k),r);
 RETURN r;
END $fn$;
REVOKE ALL ON FUNCTION magical_seal.redeem_profile_promo(uuid,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.redeem_profile_promo(uuid,uuid,text) TO service_role;
COMMIT;
