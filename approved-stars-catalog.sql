-- Owner approved 1 Dec 2026. Configuration only; does not enable checkout.
BEGIN;
LOCK TABLE magical_seal.star_prices,magical_seal.star_orders IN SHARE ROW EXCLUSIVE MODE;
DO $catalog$
BEGIN
 IF EXISTS(SELECT 1 FROM magical_seal.star_orders) THEN RAISE EXCEPTION 'Existing orders require catalog change review'; END IF;
 IF EXISTS(SELECT product,pack,price FROM magical_seal.star_prices EXCEPT SELECT * FROM (VALUES ('spheres',10,50),('spheres',25,100),('spheres',50,175),('spheres',100,300),('spheres',250,650),('spheres',500,1000),('moves',5,50),('moves',15,125),('moves',30,225),('moves',75,500)) approved(product,pack,price)) THEN RAISE EXCEPTION 'Existing catalog differs; review before changing'; END IF;
 INSERT INTO magical_seal.star_prices(product,pack,price) VALUES ('spheres',10,50),('spheres',25,100),('spheres',50,175),('spheres',100,300),('spheres',250,650),('spheres',500,1000),('moves',5,50),('moves',15,125),('moves',30,225),('moves',75,500) ON CONFLICT(product,pack) DO NOTHING;
 IF (SELECT count(*) FROM magical_seal.star_prices)<>10 THEN RAISE EXCEPTION 'Incomplete catalog'; END IF;
END $catalog$;
COMMIT;
