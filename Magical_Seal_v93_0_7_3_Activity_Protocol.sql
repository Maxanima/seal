-- Staging migration. Requires schema and secure economy migrations.
BEGIN;
CREATE INDEX IF NOT EXISTS protocol_actions_cursor ON magical_seal.actions(player_id,created_at DESC,request_id DESC);
-- Only the authenticated account can read its own history. No caller-supplied player ID.
CREATE OR REPLACE FUNCTION magical_seal.activity_protocol(
 p_limit integer DEFAULT 30, p_before timestamptz DEFAULT NULL, p_request uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, magical_seal AS $$
DECLARE uid uuid := auth.uid(); answer jsonb;
BEGIN
 IF uid IS NULL THEN RAISE EXCEPTION 'authentication required' USING ERRCODE='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR (p_before IS NULL) <> (p_request IS NULL) THEN
 RAISE EXCEPTION 'invalid pagination' USING ERRCODE='22023'; END IF;
 WITH page AS (
 SELECT a.request_id,a.created_at,a.action,a.result FROM magical_seal.actions a
 WHERE a.player_id=uid AND (p_before IS NULL OR (a.created_at,a.request_id)<(p_before,p_request))
 ORDER BY a.created_at DESC,a.request_id DESC LIMIT p_limit
 ), entries AS (
 SELECT p.created_at,p.request_id,jsonb_build_object(
 'request_id',p.request_id,'created_at',p.created_at,'action',p.action,
 'xp_gain',p.result->'xp_gain','target',p.result->'target','ritual',p.result->'ritual',
 'rarity',p.result#>'{classification,rarity}', 'discovery',p.result#>'{discovery,type}',
 'currency',coalesce((SELECT jsonb_agg(jsonb_build_object('currency',l.currency,'delta',l.delta::text,'balance_after',l.balance_after::text) ORDER BY l.currency) FROM magical_seal.ledger l WHERE l.player_id=uid AND l.request_id=p.request_id),'[]'::jsonb)
 ) AS entry FROM page p
 ) SELECT coalesce(jsonb_agg(entry ORDER BY created_at DESC,request_id DESC),'[]'::jsonb) INTO answer FROM entries;
 RETURN answer;
END $$;
REVOKE ALL ON FUNCTION magical_seal.activity_protocol(integer,timestamptz,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.activity_protocol(integer,timestamptz,uuid) TO authenticated;
COMMIT;
