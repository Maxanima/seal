-- Run only on isolated staging database, after migration-order.txt, using migration owner.
-- psql -v ON_ERROR_STOP=1 -f beta-smoke.sql. All fixture rows are rolled back.
BEGIN;
DO $$
DECLARE u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); r jsonb; first_result jsonb; n bigint; x numeric; rejected boolean:=false;
BEGIN
 INSERT INTO magical_seal.players(id,telegram_id,total_xp,spheres,seal_units) VALUES(u,900000000001,30000,100,123450000000),(v,900000000002,0,100,1);
 INSERT INTO magical_seal.figures(player_id,shape,color,size,speed,direction)
 SELECT u,s,'#39FF14',170,3,1 FROM unnest(ARRAY['circle','triangle','compass','star']) s;
 r:=magical_seal.lifetime_status(u);
 IF (r#>>'{progress,lq10}')::integer<>4 THEN RAISE EXCEPTION 'incorrect lifetime shape progress'; END IF;
 first_result:=magical_seal.claim_lifetime(u,req,'lq10');
 r:=magical_seal.claim_lifetime(u,req,'lq10');
 IF r IS DISTINCT FROM first_result THEN RAISE EXCEPTION 'replay changed result'; END IF;
 SELECT spheres,total_xp INTO n,x FROM magical_seal.players WHERE id=u;
 IF n<>120 OR x<>30080 THEN RAISE EXCEPTION 'wrong reward or double payout'; END IF;
 BEGIN PERFORM magical_seal.claim_lifetime(u,gen_random_uuid(),'lq10'); EXCEPTION WHEN raise_exception THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'second claim accepted'; END IF;
 rejected:=false;
 BEGIN PERFORM magical_seal.claim_lifetime(u,gen_random_uuid(),'lq1'); EXCEPTION WHEN raise_exception THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'incomplete ritual accepted'; END IF;
 r:=magical_seal.global_ranking(u,'seal');
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'rows') e WHERE (e->>'is_me')::boolean AND e->>'score'='123450000000') THEN RAISE EXCEPTION 'own ranking incorrect'; END IF;
 rejected:=false;
 BEGIN PERFORM magical_seal.global_ranking(v,'figures'); EXCEPTION WHEN raise_exception THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'ranking gate bypassed'; END IF;
 IF NOT (magical_seal.visual_snapshot(u)#>'{lifetime,claimed}') ? 'lq10' THEN RAISE EXCEPTION 'snapshot not updated'; END IF;
 RAISE NOTICE 'Lifetime replay, reward, rejection, ranking and snapshot smoke checks passed';
END $$;
ROLLBACK;
