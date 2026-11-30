-- Run on isolated staging AFTER migration-order.txt, as migration owner; no fixtures retained.
BEGIN;
DO $$
DECLARE seller uuid:=gen_random_uuid(); buyer uuid:=gen_random_uuid(); fid uuid; lid uuid; buy_req uuid:=gen_random_uuid(); gen_req uuid:=gen_random_uuid(); price bigint:=10000000000; before_s bigint; before_b bigint; after_s bigint; after_b bigint; r jsonb; first_buy jsonb; blocked boolean:=false;
BEGIN
 IF has_schema_privilege('anon','magical_seal','USAGE') OR has_schema_privilege('authenticated','magical_seal','USAGE') THEN RAISE EXCEPTION 'legacy client schema access'; END IF;
 IF has_function_privilege('anon','magical_seal.visual_snapshot(uuid)','EXECUTE') OR has_function_privilege('authenticated','magical_seal.visual_snapshot(uuid)','EXECUTE') THEN RAISE EXCEPTION 'legacy direct snapshot access'; END IF;
 INSERT INTO magical_seal.players(id,telegram_id,total_xp,spheres,seal_units) VALUES(seller,900000000021,122500,100,0),(buyer,900000000022,122500,100,20000000000);
 INSERT INTO magical_seal.figures(player_id,shape,color,size,speed,direction) SELECT seller,s,'#39FF14',170,3,1 FROM unnest(ARRAY['circle','triangle','compass','star','ring','diamond']) s;
 INSERT INTO magical_seal.figures(player_id,shape,color,size,speed,direction) SELECT buyer,s,'#00FFCC',170,3,1 FROM unnest(ARRAY['circle','triangle','compass','star']) s;
 SELECT id INTO STRICT fid FROM magical_seal.figures WHERE player_id=seller AND shape='ring';
 UPDATE magical_seal.figures SET mastery_xp=500,seals_generated=40,resonance_claimed=true WHERE id=fid;
 r:=magical_seal.market_action(seller,gen_random_uuid(),'list',fid,price);lid:=(r#>>'{listing,id}')::uuid;
 IF NOT EXISTS(SELECT 1 FROM magical_seal.figures WHERE id=fid AND market_reserved) THEN RAISE EXCEPTION 'reservation missing'; END IF;
 r:=magical_seal.generate_seal_staging(seller,gen_req,NULL);
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'figures') f WHERE f->>'id'=fid::text) THEN RAISE EXCEPTION 'reserved figure generated'; END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(magical_seal.visual_snapshot(seller)->'gallery') g WHERE g->>'request_id'=gen_req::text) THEN RAISE EXCEPTION 'rare generation missing from gallery'; END IF;
 SELECT seal_units INTO before_s FROM magical_seal.players WHERE id=seller;
 SELECT seal_units INTO before_b FROM magical_seal.players WHERE id=buyer;
 first_buy:=magical_seal.market_action(buyer,buy_req,'buy',lid,price);
 r:=magical_seal.market_action(buyer,buy_req,'buy',lid,price);
 IF r IS DISTINCT FROM first_buy THEN RAISE EXCEPTION 'purchase replay changed'; END IF;
 SELECT seal_units INTO after_s FROM magical_seal.players WHERE id=seller;
 SELECT seal_units INTO after_b FROM magical_seal.players WHERE id=buyer;
 IF after_s-before_s<>price-price/20 OR before_b-after_b<>price THEN RAISE EXCEPTION 'incorrect fee or repeat debit'; END IF;
 IF NOT EXISTS(SELECT 1 FROM magical_seal.figures WHERE id=fid AND player_id=buyer AND NOT market_reserved AND mastery_xp=500 AND seals_generated=40 AND resonance_claimed) THEN RAISE EXCEPTION 'figure data lost'; END IF;
 BEGIN PERFORM magical_seal.market_action(buyer,gen_random_uuid(),'buy',lid,price); EXCEPTION WHEN raise_exception THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'sold listing bought again'; END IF;
 RAISE NOTICE 'Access, reserved generation, gallery, transfer, fee and replay smoke checks passed';
END $$;
ROLLBACK;
