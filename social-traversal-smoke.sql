-- Run on empty isolated staging after all migrations; fixture effects rolled back.
BEGIN;
DO $$
DECLARE sponsor uuid:=gen_random_uuid(); friend uuid; code uuid; a jsonb; ts bigint:=extract(epoch from now())::bigint; r jsonb; o jsonb; req uuid:=gen_random_uuid(); n bigint; x bigint; st jsonb; bad boolean:=false;
BEGIN
 INSERT INTO magical_seal.players(id,telegram_id,total_xp) VALUES(sponsor,900000000011,300) RETURNING invite_code INTO code;
 a:=magical_seal.exchange_referral_login(900000000012,repeat('a',64),ts,ARRAY['circle','triangle','star','ring'],repeat('b',64),86400,code);
 friend:=(a->>'player_id')::uuid;
 SELECT spheres INTO n FROM magical_seal.players WHERE id=sponsor; IF n<>150 THEN RAISE EXCEPTION 'registration payout'; END IF;
 a:=magical_seal.exchange_referral_login(900000000012,repeat('c',64),ts,NULL,repeat('d',64),86400,code);
 SELECT spheres INTO n FROM magical_seal.players WHERE id=sponsor; IF n<>150 THEN RAISE EXCEPTION 'repeat registration payout'; END IF;
 UPDATE magical_seal.players SET total_xp=4500 WHERE id=friend;
 UPDATE magical_seal.players SET total_xp=4501 WHERE id=friend;
 SELECT spheres INTO n FROM magical_seal.players WHERE id=sponsor; IF n<>250 THEN RAISE EXCEPTION 'level payout'; END IF;
 PERFORM magical_seal.apply_currency_action(friend,req,'seal_generation_staging',0,10000000);
 PERFORM magical_seal.apply_currency_action(friend,req,'seal_generation_staging',0,10000000);
 SELECT seal_units INTO x FROM magical_seal.players WHERE id=sponsor; IF x<>500000 THEN RAISE EXCEPTION 'generation payout'; END IF;
 PERFORM magical_seal.claim_mining(friend,gen_random_uuid());
 r:=magical_seal.referral_status(sponsor); IF (r->>'active')::int<>1 THEN RAISE EXCEPTION 'active referral count'; END IF;
 r:=magical_seal.claim_mining(sponsor,gen_random_uuid()); IF (r->>'reward_units')::bigint<>1010000000 THEN RAISE EXCEPTION 'mining bonus'; END IF;
 INSERT INTO magical_seal.star_prices(product,pack,price) VALUES('moves',15,12) ON CONFLICT(product,pack) DO UPDATE SET price=EXCLUDED.price;
 o:=magical_seal.create_product_order(friend,gen_random_uuid(),15,'moves');
 BEGIN PERFORM magical_seal.settle_star_order((o->>'id')::uuid,900000000012,'XTR',11,'bad');EXCEPTION WHEN raise_exception THEN bad:=true;END;
 IF NOT bad THEN RAISE EXCEPTION 'wrong payment accepted'; END IF;
 r:=magical_seal.settle_star_order((o->>'id')::uuid,900000000012,'XTR',12,'smoke-charge');
 PERFORM magical_seal.settle_star_order((o->>'id')::uuid,900000000012,'XTR',12,'smoke-charge');
 SELECT to_jsonb(ar) INTO st FROM magical_seal.aporia_reserve ar WHERE player_id=friend; IF (st->>'paid')::int<>15 OR (st->>'daily')::int<>5 THEN RAISE EXCEPTION 'move credit or replay'; END IF;
 RAISE NOTICE 'Registration, level reward, generation share, mining bonus, verified move payment and replay checks passed';
END $$;
ROLLBACK;
