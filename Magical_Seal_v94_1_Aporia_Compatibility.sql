BEGIN;
-- Refuse legacy data rather than silently lose visits or paid balances.
-- This candidate requires a fresh staging database or a separately audited backfill.
DO $guard$
BEGIN
 IF EXISTS (SELECT 1 FROM magical_seal.aporia_state WHERE state ?| ARRAY['visited','paid','daily','bonus','fates','activeFate','nextAt']) THEN
  RAISE EXCEPTION 'Legacy APORIA state requires audited backfill before RC2';
 END IF;
END $guard$;
CREATE OR REPLACE FUNCTION magical_seal.settle_star_order(p_order uuid,p_telegram bigint,p_currency text,p_amount integer,p_charge text) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE o magical_seal.star_orders%ROWTYPE; r jsonb; paid_total bigint; owner_id uuid;
BEGIN
 SELECT player_id INTO owner_id FROM magical_seal.star_orders WHERE id=p_order;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown order'; END IF;
 PERFORM 1 FROM magical_seal.players WHERE id=owner_id FOR UPDATE;
 SELECT * INTO STRICT o FROM magical_seal.star_orders WHERE id=p_order FOR UPDATE;
 IF p_telegram IS DISTINCT FROM o.telegram_id OR p_currency IS DISTINCT FROM 'XTR' OR p_amount IS DISTINCT FROM o.amount OR p_charge IS NULL OR length(p_charge) NOT BETWEEN 1 AND 512 THEN RAISE EXCEPTION 'payment mismatch'; END IF;
 IF o.charge_id IS NOT NULL THEN
  IF o.charge_id<>p_charge THEN RAISE EXCEPTION 'duplicate payment requires review'; END IF;
  SELECT result INTO STRICT r FROM magical_seal.actions WHERE player_id=o.player_id AND request_id=o.id;
  RETURN r||jsonb_build_object('order_id',o.id,'pack',o.pack,'product',o.product);
 END IF;
 UPDATE magical_seal.star_orders SET charge_id=p_charge,paid_at=clock_timestamp() WHERE id=o.id;
 IF o.product='spheres' THEN r:=magical_seal.apply_currency_action(o.player_id,o.id,'stars_purchase',o.pack,0);
 ELSIF o.product='moves' THEN
  PERFORM magical_seal.aporia_init(o.player_id);
  UPDATE magical_seal.aporia_reserve SET paid=paid+o.pack WHERE player_id=o.player_id RETURNING paid INTO STRICT paid_total;
  UPDATE magical_seal.players SET revision=revision+1 WHERE id=o.player_id;
  r:=jsonb_build_object('paid_moves',paid_total,'moves_added',o.pack);
  INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(o.player_id,o.id,'stars_moves',jsonb_build_object('pack',o.pack),r);
 ELSE RAISE EXCEPTION 'unknown product';
 END IF;
 RETURN r||jsonb_build_object('order_id',o.id,'pack',o.pack,'product',o.product);
END $$;
CREATE OR REPLACE FUNCTION magical_seal.aporia_refresh(p uuid) RETURNS magical_seal.aporia_reserve LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE r magical_seal.aporia_reserve%ROWTYPE; cap integer; t timestamptz:=clock_timestamp();
BEGIN
 PERFORM magical_seal.aporia_init(p);
 SELECT magical_seal.aporia_capacity(count(*)) INTO cap FROM (SELECT 1 FROM magical_seal.aporia_visited WHERE player_id=p AND world_version=1 LIMIT 2000) q;
 SELECT * INTO r FROM magical_seal.aporia_reserve WHERE player_id=p FOR UPDATE;
 WHILE r.next_at<=t AND r.daily<cap LOOP
 r.daily:=least(cap,r.daily+5); r.next_at:=r.next_at+interval '24 hours'; END LOOP;
 IF r.daily>=cap AND r.next_at<=t THEN r.next_at:=t+interval '24 hours'; END IF;
 UPDATE magical_seal.aporia_reserve SET daily=r.daily,next_at=r.next_at WHERE player_id=p RETURNING * INTO r;
 RETURN r;
END $$;
CREATE OR REPLACE FUNCTION magical_seal.aporia_map_chunk(p_player uuid,p_x integer,p_y integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE cells jsonb;
BEGIN
 IF p_player IS NULL OR p_x IS NULL OR p_y IS NULL OR p_x NOT BETWEEN 0 AND 31 OR p_y NOT BETWEEN 0 AND 31 THEN RAISE EXCEPTION 'invalid chunk' USING ERRCODE='22023'; END IF;
 IF NOT EXISTS(SELECT 1 FROM magical_seal.players WHERE id=p_player) THEN RAISE EXCEPTION 'unknown player' USING ERRCODE='22023'; END IF;
 SELECT coalesce(jsonb_agg(v.cell ORDER BY v.cell),'[]'::jsonb) INTO cells FROM generate_series(p_y*32,least(999,p_y*32+31)) r(y) CROSS JOIN LATERAL (SELECT cell FROM magical_seal.aporia_visited WHERE player_id=p_player AND world_version=1 AND cell BETWEEN r.y*1000+p_x*32 AND r.y*1000+least(999,p_x*32+31)) v;
 RETURN jsonb_build_object('world_version',1,'x',p_x,'y',p_y,'cells',cells);
END $$;
CREATE OR REPLACE FUNCTION magical_seal.aporia_map_neighborhood(p_player uuid,p_x integer,p_y integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE chunks jsonb;
BEGIN
 IF p_player IS NULL OR p_x IS NULL OR p_y IS NULL OR p_x NOT BETWEEN 0 AND 31 OR p_y NOT BETWEEN 0 AND 31 THEN RAISE EXCEPTION 'invalid chunk' USING ERRCODE='22023'; END IF;
 IF NOT EXISTS(SELECT 1 FROM magical_seal.players WHERE id=p_player) THEN RAISE EXCEPTION 'unknown player' USING ERRCODE='22023'; END IF;
 SELECT jsonb_agg(magical_seal.aporia_map_chunk(p_player,x,y) ORDER BY y,x) INTO chunks FROM generate_series(greatest(0,p_y-1),least(31,p_y+1)) ys(y) CROSS JOIN generate_series(greatest(0,p_x-1),least(31,p_x+1)) xs(x);
 RETURN jsonb_build_object('world_version',1,'x',p_x,'y',p_y,'chunks',chunks);
END $$;
-- Compatibility projection for original client; not a bounded map response.
CREATE OR REPLACE FUNCTION magical_seal.aporia_legacy_view(p_player uuid) RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
 SELECT '{"trace":[],"opened":[],"keys":[],"pending":null}'::jsonb || s.state || jsonb_build_object('cell',s.cell,'visited',coalesce((SELECT jsonb_agg(v.cell ORDER BY v.cell) FROM magical_seal.aporia_visited v WHERE v.player_id=p_player AND v.world_version=1),'[]'::jsonb),'daily',r.daily,'bonus',r.bonus,'paid',r.paid,'fates',r.fates,'activeFate',r.active_fate,'nextAt',floor(extract(epoch FROM r.next_at)*1000)::bigint) FROM magical_seal.aporia_state s JOIN magical_seal.aporia_reserve r USING(player_id) WHERE s.player_id=p_player AND s.world_version=1;
$$;
REVOKE ALL ON FUNCTION magical_seal.aporia_map_chunk(uuid,integer,integer),magical_seal.aporia_map_neighborhood(uuid,integer,integer),magical_seal.aporia_legacy_view(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.aporia_map_chunk(uuid,integer,integer),magical_seal.aporia_map_neighborhood(uuid,integer,integer),magical_seal.aporia_legacy_view(uuid) TO service_role;
ALTER FUNCTION magical_seal.visual_snapshot(uuid) RENAME TO visual_snapshot_v938;
CREATE FUNCTION magical_seal.visual_snapshot(uid uuid) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,magical_seal AS $$
 SELECT magical_seal.visual_snapshot_v938(uid) || jsonb_build_object('aporia',coalesce(magical_seal.aporia_legacy_view(uid),'{}'::jsonb));
$$;
REVOKE ALL ON FUNCTION magical_seal.visual_snapshot(uuid),magical_seal.visual_snapshot_v938(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.visual_snapshot(uuid) TO service_role;
COMMIT;
