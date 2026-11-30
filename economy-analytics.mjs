// Currency quantities are exact integer base units, represented as strings at API boundaries.
export const economySQL=`WITH periods(days) AS (VALUES (1),(7),(30)), recent AS (
 SELECT l.currency,l.delta,l.created_at,coalesce(a.action,'unknown') AS action
 FROM magical_seal.ledger l LEFT JOIN magical_seal.actions a USING(player_id,request_id)
 WHERE l.created_at>=now()-interval '30 days'
), grouped AS (
 SELECT p.days,r.currency,r.action,count(*) AS entries,
 coalesce(sum(r.delta) FILTER(WHERE r.delta>0),0) AS credits,
 coalesce(-sum(r.delta) FILTER(WHERE r.delta<0),0) AS debits
 FROM periods p JOIN recent r ON r.created_at>=now()-make_interval(days=>p.days)
 GROUP BY p.days,r.currency,r.action
), totals AS (
 SELECT p.days,c.currency,coalesce(sum(g.credits),0) AS credits,coalesce(sum(g.debits),0) AS debits,
 coalesce(sum(g.credits-g.debits) FILTER(WHERE g.action IN ('market_buy','market_sale')),0) AS market_net
 FROM periods p CROSS JOIN (VALUES ('SPHERES'),('SEAL_UNITS')) c(currency)
 LEFT JOIN grouped g ON g.days=p.days AND g.currency=c.currency
 GROUP BY p.days,c.currency
), supply AS (
 SELECT count(*) AS players,coalesce(sum(spheres),0) AS spheres,coalesce(sum(seal_units),0) AS seal_units FROM magical_seal.players
)
SELECT jsonb_build_object('as_of',now(),'players',s.players,'spheres_supply',s.spheres::text,'seal_units_supply',s.seal_units::text,
 'periods',(SELECT jsonb_agg(jsonb_build_object('days',p.days,
 'new_players',(SELECT count(*) FROM magical_seal.players WHERE created_at>=now()-make_interval(days=>p.days)),
 'generations',(SELECT count(*) FROM magical_seal.actions WHERE action='seal_generation_staging' AND created_at>=now()-make_interval(days=>p.days)),
 'mines',(SELECT count(*) FROM magical_seal.actions WHERE action='mining' AND created_at>=now()-make_interval(days=>p.days)),
 'totals',(SELECT jsonb_agg(jsonb_build_object('currency',t.currency,'credits',t.credits::text,'debits',t.debits::text,'net',(t.credits-t.debits)::text,'market_net',t.market_net::text) ORDER BY t.currency) FROM totals t WHERE t.days=p.days),
 'sources',coalesce((SELECT jsonb_agg(jsonb_build_object('action',g.action,'currency',g.currency,'entries',g.entries,'credits',g.credits::text,'debits',g.debits::text) ORDER BY g.currency,g.action) FROM grouped g WHERE g.days=p.days),'[]'::jsonb)) ORDER BY p.days) FROM periods p)
) AS result FROM supply s`;
// Illustrative fixed-activity stress model, not a prediction or hard issuance limit.
// 1% new accounts/day, 50% referred, 20% of referred reach L10 in steady state,
// 10 generations/day, 2 mines/day, 10 other sphere rewards and 3 other sphere spending/day,
// 10% of newcomers redeem 500-sphere promo, 0.002 SEAL expected generation reward before boosts,
// all generation rewards treated as referral-eligible at 5% for conservative illustration.
// No boost/rune extras, marketplace fees or other SEAL rewards in this baseline.
export function economyScenario(active,days){
 if(![1000,10000,100000].includes(active)||![30,180,365].includes(days))throw Error('Invalid scenario');
 const a=BigInt(active),d=BigInt(days),newcomers=a/100n,ref=newcomers/2n,level=ref/5n,promo=newcomers/10n;
 const gen=a*10n,mines=a*2n;
 const credits=newcomers*100n+ref*200n+level*300n+promo*500n+a*10n;
 const debits=gen+a*3n;
 const mining=mines*1000000000n,generation=gen*20000000n,referral=generation/20n;
 return {active,days,new_accounts:(newcomers*d).toString(),sphere_credits:(credits*d).toString(),sphere_debits:(debits*d).toString(),sphere_net:((credits-debits)*d).toString(),seal_mining_units:(mining*d).toString(),seal_generation_units:(generation*d).toString(),seal_referral_units:(referral*d).toString(),seal_total_units:((mining+generation+referral)*d).toString()};
}
export function economyScenarios(){return [1000,10000,100000].flatMap(a=>[30,180,365].map(d=>economyScenario(a,d)));}
