BEGIN;
-- Apply with application stopped. Existing RC3 routes are copied atomically;
-- malformed or inconsistent histories abort instead of silently dropping progress.
CREATE TABLE magical_seal.aporia_trace (
 player_id uuid NOT NULL,
 world_version integer NOT NULL CHECK(world_version=1),
 cell_a integer NOT NULL CHECK(cell_a BETWEEN 0 AND 999999),
 cell_b integer NOT NULL CHECK(cell_b BETWEEN 0 AND 999999),
 PRIMARY KEY(player_id,world_version,cell_a,cell_b),
 CHECK(cell_a<cell_b AND (cell_b-cell_a=1000 OR (cell_b-cell_a=1 AND cell_a/1000=cell_b/1000))),
 FOREIGN KEY(player_id,world_version,cell_a) REFERENCES magical_seal.aporia_visited(player_id,world_version,cell) ON DELETE CASCADE,
 FOREIGN KEY(player_id,world_version,cell_b) REFERENCES magical_seal.aporia_visited(player_id,world_version,cell) ON DELETE CASCADE
);
-- Second endpoint FK needs a matching index for cascades.
CREATE INDEX aporia_trace_endpoint_b ON magical_seal.aporia_trace(player_id,world_version,cell_b);
ALTER TABLE magical_seal.aporia_trace ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.aporia_trace FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,DELETE ON magical_seal.aporia_trace TO service_role;
DO $guard$
BEGIN
 IF EXISTS(SELECT 1 FROM magical_seal.aporia_state WHERE world_version<>1 OR state ?| ARRAY['visited','daily','paid','bonus','fates','activeFate','nextAt'] OR (state ? 'pending' AND state->'pending'<>'null'::jsonb) OR (state ? 'trace' AND jsonb_typeof(state->'trace')<>'array') OR (state ? 'claims' AND jsonb_typeof(state->'claims')<>'array')) THEN RAISE EXCEPTION 'APORIA state needs audited repair before RC4'; END IF;
 IF EXISTS(SELECT 1 FROM magical_seal.aporia_state s CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.state->'trace','[]'::jsonb)) e(value) WHERE jsonb_typeof(e.value)<>'string' OR (e.value#>>'{}') !~ '^(0|[1-9][0-9]{0,5}):(0|[1-9][0-9]{0,5})$') THEN RAISE EXCEPTION 'Invalid APORIA edge encoding'; END IF;
 IF EXISTS(SELECT 1 FROM magical_seal.aporia_state s WHERE coalesce((SELECT jsonb_agg(e.value ORDER BY e.value) FROM jsonb_array_elements(coalesce(s.state->'claims','[]'::jsonb)) e(value)),'[]'::jsonb) IS DISTINCT FROM coalesce((SELECT jsonb_agg(to_jsonb(c.cell) ORDER BY c.cell) FROM magical_seal.aporia_claims c WHERE c.player_id=s.player_id AND c.world_version=1),'[]'::jsonb)) THEN RAISE EXCEPTION 'APORIA claim history mismatch; audited repair required'; END IF;
END $guard$;
INSERT INTO magical_seal.aporia_trace(player_id,world_version,cell_a,cell_b)
 SELECT s.player_id,s.world_version,split_part(e.value,':',1)::integer,split_part(e.value,':',2)::integer
 FROM magical_seal.aporia_state s CROSS JOIN LATERAL jsonb_array_elements_text(coalesce(s.state->'trace','[]'::jsonb)) e(value);
ALTER TABLE magical_seal.aporia_claims ADD CONSTRAINT aporia_claim_visited_fk FOREIGN KEY(player_id,world_version,cell) REFERENCES magical_seal.aporia_visited(player_id,world_version,cell);
UPDATE magical_seal.aporia_state SET state=state-'trace'-'claims' WHERE state ?| ARRAY['trace','claims'];
ALTER TABLE magical_seal.aporia_state ADD CONSTRAINT aporia_no_duplicate_history CHECK(NOT (state ?| ARRAY['trace','claims']));
-- Preserve original client's full snapshot contract. Edges are an unordered set.
CREATE OR REPLACE FUNCTION magical_seal.aporia_legacy_view(p_player uuid) RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
 SELECT '{"opened":[],"keys":[],"pending":null}'::jsonb || s.state || jsonb_build_object('cell',s.cell,'visited',coalesce((SELECT jsonb_agg(v.cell ORDER BY v.cell) FROM magical_seal.aporia_visited v WHERE v.player_id=p_player AND v.world_version=1),'[]'::jsonb),'trace',coalesce((SELECT jsonb_agg(t.cell_a::text||':'||t.cell_b::text ORDER BY t.cell_a,t.cell_b) FROM magical_seal.aporia_trace t WHERE t.player_id=p_player AND t.world_version=1),'[]'::jsonb),'claims',coalesce((SELECT jsonb_agg(c.cell ORDER BY c.cell) FROM magical_seal.aporia_claims c WHERE c.player_id=p_player AND c.world_version=1),'[]'::jsonb),'daily',r.daily,'bonus',r.bonus,'paid',r.paid,'fates',r.fates,'activeFate',r.active_fate,'nextAt',floor(extract(epoch FROM r.next_at)*1000)::bigint) FROM magical_seal.aporia_state s JOIN magical_seal.aporia_reserve r USING(player_id) WHERE s.player_id=p_player AND s.world_version=1;
$$;
REVOKE ALL ON FUNCTION magical_seal.aporia_legacy_view(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.aporia_legacy_view(uuid) TO service_role;
COMMIT;
