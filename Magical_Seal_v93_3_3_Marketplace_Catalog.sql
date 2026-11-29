-- Staging migration after 93.3.1. Caller identity must come from verified session.
BEGIN;
CREATE INDEX market_recent_active ON magical_seal.market_listings(created_at DESC,id) WHERE status='active';
CREATE INDEX market_seller_history ON magical_seal.market_listings(seller,created_at DESC,id);
CREATE INDEX market_buyer_history ON magical_seal.market_listings(buyer,closed_at DESC,id);
CREATE FUNCTION magical_seal.market_catalog(p_player uuid,p_view text DEFAULT 'explore',p_shape text DEFAULT NULL,p_color text DEFAULT NULL,p_size integer DEFAULT NULL,p_class text DEFAULT NULL,p_sort text DEFAULT 'newest',p_offset integer DEFAULT 0,p_limit integer DEFAULT 30)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog,magical_seal AS $$
DECLARE u magical_seal.players%ROWTYPE; result jsonb;
BEGIN
 SELECT * INTO u FROM magical_seal.players WHERE id=p_player;
 IF NOT FOUND OR u.total_xp<122500 THEN RAISE EXCEPTION 'level 50 required'; END IF;
 IF p_view IS NULL OR p_view NOT IN ('explore','mine','history') OR p_sort IS NULL OR p_sort NOT IN ('newest','price_asc','price_desc','mastery') OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 50 OR (p_class IS NOT NULL AND p_class NOT IN ('ordinary','prismatic')) THEN RAISE EXCEPTION 'invalid catalog parameters'; END IF;
 WITH filtered AS (
 SELECT l.*, (l.snapshot->>'mastery_xp')::numeric AS xp,
 CASE WHEN p_view='history' THEN l.closed_at ELSE l.created_at END AS sort_date
 FROM magical_seal.market_listings l
 WHERE ((p_view='explore' AND l.status='active' AND l.seller<>p_player) OR (p_view='mine' AND l.status='active' AND l.seller=p_player) OR (p_view='history' AND l.status<>'active' AND (l.seller=p_player OR l.buyer=p_player)))
 AND (u.octagram OR l.snapshot->>'shape'<>'octagram')
 AND (p_shape IS NULL OR l.snapshot->>'shape'=p_shape)
 AND (p_color IS NULL OR l.snapshot->>'color'=p_color)
 AND (p_size IS NULL OR (l.snapshot->>'size')::integer=p_size)
 AND (p_class IS NULL OR (l.snapshot->>'color'='PRISMATIC')=(p_class='prismatic'))
 ), page AS (
 SELECT *, row_number() OVER (ORDER BY CASE WHEN p_sort='price_asc' THEN price_units END ASC, CASE WHEN p_sort='price_desc' THEN price_units END DESC, CASE WHEN p_sort='mastery' THEN xp END DESC,sort_date DESC,id) AS rn FROM filtered
 ORDER BY rn OFFSET p_offset LIMIT p_limit+1
 ) SELECT jsonb_build_object('items',coalesce(jsonb_agg(jsonb_build_object('id',id,'figure',snapshot-'id','price_units',price_units::text,'fee_units',((price_units+19)/20)::text,'status',status,'created_at',created_at,'closed_at',closed_at,'own_listing',seller=p_player,'purchased',buyer=p_player) ORDER BY rn) FILTER (WHERE rn<=p_offset+p_limit),'[]'::jsonb),'has_more',count(*)>p_limit,'next_offset',p_offset+p_limit) INTO result FROM page;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION magical_seal.market_catalog(uuid,text,text,text,integer,text,text,integer,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.market_catalog(uuid,text,text,text,integer,text,text,integer,integer) TO service_role;
COMMIT;
