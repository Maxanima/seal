BEGIN;
CREATE OR REPLACE FUNCTION magical_seal.exchange_referral_login(p_telegram bigint,p_proof text,p_auth_date bigint,p_shapes text[],p_hash text,p_ttl integer,p_invite uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE a jsonb; friend uuid; sponsor uuid;
BEGIN
 a:=magical_seal.exchange_telegram_login(p_telegram,p_proof,p_auth_date,p_shapes,p_hash,p_ttl);
 IF (a->>'created')::boolean THEN
  friend:=(a->>'player_id')::uuid;
  SELECT id INTO sponsor FROM magical_seal.players WHERE invite_code=p_invite AND total_xp>=300 AND id<>friend;
  IF FOUND THEN
   INSERT INTO magical_seal.referrals(friend_id,sponsor_id) VALUES(friend,sponsor);
   PERFORM magical_seal.apply_currency_action(sponsor,gen_random_uuid(),'referral_registration',200,0);
  END IF;
 END IF;
 RETURN a;
END $$;
-- Only first crossing, regardless of the operation awarding XP. No retroactive attachment.
CREATE OR REPLACE FUNCTION magical_seal.referral_level_reward() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
DECLARE sponsor uuid;
BEGIN
 IF OLD.total_xp<4500 AND NEW.total_xp>=4500 THEN
  UPDATE magical_seal.referrals SET level10_paid=true WHERE friend_id=NEW.id AND NOT level10_paid RETURNING sponsor_id INTO sponsor;
  IF FOUND THEN PERFORM magical_seal.apply_currency_action(sponsor,gen_random_uuid(),'referral_level10',300,0); END IF;
 END IF;
 RETURN NEW;
END $$;
COMMIT;
