-- Disposable database only. Roll back fixtures. Compare old and new projections under the runtime role.
BEGIN;
DO $seed$ BEGIN
 PERFORM magical_seal.provision_account('94050000-0000-4000-8000-000000000001',900000000051,ARRAY['circle','triangle','compass','star']);
 INSERT INTO magical_seal.aporia_visited(player_id,world_version,cell) SELECT '94050000-0000-4000-8000-000000000001',1,g FROM generate_series(0,9999) g;
 INSERT INTO magical_seal.aporia_visited(player_id,world_version,cell) VALUES('94050000-0000-4000-8000-000000000001',1,999998);
 INSERT INTO magical_seal.aporia_trace VALUES('94050000-0000-4000-8000-000000000001',1,999998,999999);
 INSERT INTO magical_seal.aporia_claims VALUES('94050000-0000-4000-8000-000000000001',1,999998,'{"cell":999998,"event":"cache"}'::jsonb);
END $seed$;
SET LOCAL ROLE service_role;
DO $qa$ DECLARE u uuid:='94050000-0000-4000-8000-000000000001'; m jsonb; f jsonb; BEGIN
 m:=magical_seal.visual_snapshot_main(u); f:=magical_seal.visual_snapshot(u);
 IF m ?| ARRAY['aporia','aporia_records'] OR m IS DISTINCT FROM f-'aporia'-'aporia_records' THEN RAISE EXCEPTION 'snapshot parity'; END IF;
 IF jsonb_array_length(f#>'{aporia,visited}')<>10002 OR f#>'{aporia,trace}' IS DISTINCT FROM '["999998:999999"]'::jsonb OR jsonb_array_length(f->'aporia_records')<>1 THEN RAISE EXCEPTION 'full history lost'; END IF;
 IF has_function_privilege('anon','magical_seal.visual_snapshot_main(uuid)','EXECUTE') OR has_function_privilege('authenticated','magical_seal.visual_snapshot_main(uuid)','EXECUTE') THEN RAISE EXCEPTION 'unsafe grants'; END IF;
END $qa$;
RESET ROLE;
ROLLBACK;
