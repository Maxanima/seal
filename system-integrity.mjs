// Read-only consistency checks. A mismatch is a review signal, not proof of fraud.
export const integritySQL=`WITH sums AS (
 SELECT player_id,coalesce(sum(delta) FILTER(WHERE currency='SPHERES'),0) AS spheres,
 coalesce(sum(delta) FILTER(WHERE currency='SEAL_UNITS'),0) AS seal
 FROM magical_seal.ledger GROUP BY player_id
)
SELECT jsonb_build_object('as_of',now(),
 'database_bytes',pg_database_size(current_database())::text,
 'balance_mismatches',(SELECT count(*) FROM magical_seal.players p LEFT JOIN sums s ON s.player_id=p.id WHERE p.spheres<>100+coalesce(s.spheres,0) OR p.seal_units<>coalesce(s.seal,0)),
 'negative_balances',(SELECT count(*) FROM magical_seal.players WHERE spheres<0 OR seal_units<0),
 'orphan_reservations',(SELECT count(*) FROM magical_seal.figures f WHERE f.market_reserved AND NOT EXISTS(SELECT 1 FROM magical_seal.market_listings m WHERE m.figure_id=f.id AND m.status='active')),
 'invalid_listings',(SELECT count(*) FROM magical_seal.market_listings m LEFT JOIN magical_seal.figures f ON f.id=m.figure_id WHERE m.status='active' AND (f.id IS NULL OR NOT f.market_reserved OR f.player_id<>m.seller)),
 'invalid_reserves',(SELECT count(*) FROM magical_seal.aporia_reserve WHERE daily<0 OR daily>20 OR bonus<0 OR paid<0 OR fates<0),
 'expired_sessions',(SELECT count(*) FROM magical_seal.sessions WHERE expires_at<=now())
) AS result`;
export function systemReport(data,pool,uptime){
 return {...data,process_uptime_seconds:Math.floor(uptime()),pool:{total:pool.totalCount??null,idle:pool.idleCount??null,waiting:pool.waitingCount??null}};
}
