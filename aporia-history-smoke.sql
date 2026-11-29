-- Disposable database only. Roll back every fixture.
BEGIN;
DO $qa$
DECLARE u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); r jsonb;
BEGIN
 PERFORM magical_seal.provision_account(u,900000000041,ARRAY['circle','triangle','compass','star']);
 PERFORM magical_seal.provision_account(v,900000000042,ARRAY['circle','triangle','compass','star']);
 INSERT INTO magical_seal.aporia_visited(player_id,world_version,cell) VALUES(u,1,999998),(u,1,998999),(u,1,998998),(u,1,999000),(v,1,999998);
 INSERT INTO magical_seal.aporia_trace VALUES(u,1,999998,999999),(u,1,998999,999999);
 INSERT INTO magical_seal.aporia_trace VALUES(u,1,999998,999999) ON CONFLICT DO NOTHING;
 IF (SELECT count(*) FROM magical_seal.aporia_trace WHERE player_id=u)<>2 THEN RAISE EXCEPTION 'trace duplicate'; END IF;
 BEGIN INSERT INTO magical_seal.aporia_trace VALUES(u,1,999999,999998); RAISE EXCEPTION 'reverse edge accepted'; EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN INSERT INTO magical_seal.aporia_trace VALUES(u,1,998998,999999); RAISE EXCEPTION 'diagonal accepted'; EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN INSERT INTO magical_seal.aporia_trace VALUES(u,1,998999,999000); RAISE EXCEPTION 'row wrap accepted'; EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN INSERT INTO magical_seal.aporia_trace VALUES(u,1,999997,999998); RAISE EXCEPTION 'missing endpoint accepted'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 INSERT INTO magical_seal.aporia_claims VALUES(u,1,999998,'{"cell":999998,"event":"cache"}'::jsonb);
 BEGIN INSERT INTO magical_seal.aporia_claims VALUES(u,1,999998,'{}'::jsonb); RAISE EXCEPTION 'duplicate claim accepted'; EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN INSERT INTO magical_seal.aporia_claims VALUES(u,1,999997,'{}'::jsonb); RAISE EXCEPTION 'unvisited claim accepted'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN DELETE FROM magical_seal.aporia_visited WHERE player_id=u AND world_version=1 AND cell=999998; RAISE EXCEPTION 'claim visit deletion accepted'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN UPDATE magical_seal.aporia_state SET state=state||'{"trace":[]}'::jsonb WHERE player_id=u; RAISE EXCEPTION 'duplicate JSON accepted'; EXCEPTION WHEN check_violation THEN NULL; END;
 r:=magical_seal.aporia_legacy_view(u);
 IF r->'trace' IS DISTINCT FROM '["998999:999999","999998:999999"]'::jsonb OR r->'claims' IS DISTINCT FROM '[999998]'::jsonb THEN RAISE EXCEPTION 'legacy projection mismatch: %',r; END IF;
 r:=magical_seal.aporia_legacy_view(v);
 IF r->'trace' IS DISTINCT FROM '[]'::jsonb OR r->'claims' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'player isolation'; END IF;
 IF has_table_privilege('anon','magical_seal.aporia_trace','SELECT') OR has_table_privilege('authenticated','magical_seal.aporia_trace','SELECT') OR NOT has_table_privilege('service_role','magical_seal.aporia_trace','INSERT') THEN RAISE EXCEPTION 'trace ACL'; END IF;
 DELETE FROM magical_seal.players WHERE id=u;
 IF EXISTS(SELECT 1 FROM magical_seal.aporia_trace WHERE player_id=u) OR EXISTS(SELECT 1 FROM magical_seal.aporia_claims WHERE player_id=u) THEN RAISE EXCEPTION 'account cascade failed'; END IF;
END $qa$;
ROLLBACK;
