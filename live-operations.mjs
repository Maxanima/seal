// Read-only aggregate report. UTC calendar days, including the current partial day.
// Account activity is recorded actions (including passive credits), NOT online users.
export const liveOperationsSQL=`WITH bounds AS (
 SELECT now() AS as_of,(now() AT TIME ZONE 'UTC')::date AS today
), days AS (
 SELECT (b.today-n)::date AS day FROM bounds b CROSS JOIN generate_series(0,29) n
), act AS (
 SELECT a.player_id,a.action,a.created_at,(a.created_at AT TIME ZONE 'UTC')::date AS day
 FROM magical_seal.actions a CROSS JOIN bounds b
 WHERE a.created_at>=((b.today-29)::timestamp AT TIME ZONE 'UTC') AND a.created_at<=b.as_of
), daily_actions AS (
 SELECT day,count(DISTINCT player_id) AS active_accounts,count(*) FILTER(WHERE action='seal_generation_staging') AS generations,count(*) FILTER(WHERE action='mining') AS mines
 FROM act GROUP BY day
), daily_reg AS (
 SELECT (p.created_at AT TIME ZONE 'UTC')::date AS day,count(*) AS registrations FROM magical_seal.players p CROSS JOIN bounds b
 WHERE p.created_at>=((b.today-29)::timestamp AT TIME ZONE 'UTC') AND p.created_at<=b.as_of GROUP BY 1
), daily_ledger AS (
 SELECT (l.created_at AT TIME ZONE 'UTC')::date AS day,
 coalesce(sum(l.delta) FILTER(WHERE currency='SPHERES'),0) AS sphere_net,
 coalesce(sum(l.delta) FILTER(WHERE currency='SEAL_UNITS'),0) AS seal_net
 FROM magical_seal.ledger l CROSS JOIN bounds b WHERE l.created_at>=((b.today-29)::timestamp AT TIME ZONE 'UTC') AND l.created_at<=b.as_of GROUP BY 1
), daily_refs AS (
 SELECT (r.created_at AT TIME ZONE 'UTC')::date AS day,count(*) AS referrals FROM magical_seal.referrals r CROSS JOIN bounds b
 WHERE r.created_at>=((b.today-29)::timestamp AT TIME ZONE 'UTC') AND r.created_at<=b.as_of GROUP BY 1
), signals AS (
 SELECT player_id FROM act WHERE created_at>=now()-interval '24 hours' GROUP BY player_id HAVING
 count(*) FILTER(WHERE action='referral_registration' AND created_at>=now()-interval '1 hour')>=10 OR
 count(*) FILTER(WHERE action='referral_registration')>=30 OR
 count(*) FILTER(WHERE action='referral_level10' AND created_at>=now()-interval '1 hour')>=10 OR
 count(*) FILTER(WHERE action='seal_generation_staging' AND created_at>=now()-interval '1 hour')>=600 OR
 count(*) FILTER(WHERE action='redeem_promo')>=10
 UNION
 SELECT sponsor_id FROM magical_seal.referrals WHERE created_at>=now()-interval '7 days' GROUP BY sponsor_id HAVING count(*)>=20 OR count(*) FILTER(WHERE created_at>=now()-interval '24 hours')>=30 OR count(*) FILTER(WHERE created_at>=now()-interval '1 hour')>=10
), latest_review AS (
 SELECT DISTINCT ON(player_id) player_id,decision FROM magical_seal.fraud_review_events ORDER BY player_id,created_at DESC,request_id DESC
)
SELECT jsonb_build_object('as_of',b.as_of,'today',b.today,
 'players',(SELECT count(*) FROM magical_seal.players),
 'new_24h',(SELECT count(*) FROM magical_seal.players WHERE created_at>=b.as_of-interval '24 hours'),
 'active_24h',(SELECT count(DISTINCT player_id) FROM act WHERE created_at>=b.as_of-interval '24 hours'),
 'generations_24h',(SELECT count(*) FROM act WHERE created_at>=b.as_of-interval '24 hours' AND action='seal_generation_staging'),
 'spheres_supply',(SELECT coalesce(sum(spheres),0)::text FROM magical_seal.players),
 'seal_units_supply',(SELECT coalesce(sum(seal_units),0)::text FROM magical_seal.players),
 'risk_signals',(SELECT count(*) FROM signals),
 'escalated_reviews',(SELECT count(*) FROM latest_review WHERE decision='escalated'),
 'pending_referrals',(SELECT count(*) FROM magical_seal.referral_reward_holds WHERE released_at IS NULL),
 'restricted_accounts',(SELECT count(*) FROM magical_seal.account_restrictions WHERE until_at>b.as_of),
 'active_campaigns',(SELECT count(*) FROM magical_seal.promo_codes WHERE active AND (expires_at IS NULL OR expires_at>b.as_of) AND (max_uses IS NULL OR uses<max_uses)),
 'active_listings',(SELECT count(*) FROM magical_seal.market_listings WHERE status='active'),
 'days',(SELECT jsonb_agg(jsonb_build_object('day',d.day,'registrations',coalesce(r.registrations,0),'active_accounts',coalesce(a.active_accounts,0),'generations',coalesce(a.generations,0),'mines',coalesce(a.mines,0),'referrals',coalesce(f.referrals,0),'sphere_net',coalesce(l.sphere_net,0)::text,'seal_net',coalesce(l.seal_net,0)::text) ORDER BY d.day)
 FROM days d LEFT JOIN daily_actions a USING(day) LEFT JOIN daily_reg r USING(day) LEFT JOIN daily_ledger l USING(day) LEFT JOIN daily_refs f USING(day))
) AS result FROM bounds b`;
