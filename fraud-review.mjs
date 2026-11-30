import {validPlayerId} from './snapshot-scope.mjs';
import {Rejected} from './audit-errors.mjs';
// Signals from successful server operations, not proof of abuse.
export const fraudSQL=`WITH action_counts AS (
 SELECT player_id,
 count(*) FILTER(WHERE action='referral_registration' AND created_at>=now()-interval '1 hour') AS referrals_hour,
 count(*) FILTER(WHERE action='referral_registration') AS referrals_day,
 count(*) FILTER(WHERE action='referral_level10' AND created_at>=now()-interval '1 hour') AS level10_hour,
 count(*) FILTER(WHERE action='seal_generation_staging' AND created_at>=now()-interval '1 hour') AS generations_hour,
 count(*) FILTER(WHERE action='redeem_promo') AS promos_day
 FROM magical_seal.actions WHERE created_at>=now()-interval '24 hours' GROUP BY player_id
), link_counts AS (
 SELECT sponsor_id AS player_id,count(*) FILTER(WHERE created_at>=now()-interval '1 hour') AS referrals_hour,count(*) FILTER(WHERE created_at>=now()-interval '24 hours') AS referrals_day,count(*) AS referrals_week
 FROM magical_seal.referrals WHERE created_at>=now()-interval '7 days' GROUP BY sponsor_id
), counts AS (
 SELECT coalesce(a.player_id,r.player_id) AS player_id,
 greatest(coalesce(a.referrals_hour,0),coalesce(r.referrals_hour,0)) AS referrals_hour,
 greatest(coalesce(a.referrals_day,0),coalesce(r.referrals_day,0)) AS referrals_day,
 coalesce(r.referrals_week,0) AS referrals_week,
 coalesce(a.level10_hour,0) AS level10_hour,coalesce(a.generations_hour,0) AS generations_hour,coalesce(a.promos_day,0) AS promos_day
 FROM action_counts a FULL JOIN link_counts r USING(player_id)
), latest AS (
 SELECT DISTINCT ON (player_id) player_id,decision,reason,created_at FROM magical_seal.fraud_review_events
 ORDER BY player_id,created_at DESC,request_id DESC
), scored AS (
 SELECT *,least(100, (CASE WHEN referrals_hour>=10 OR referrals_day>=30 OR referrals_week>=60 THEN 50 WHEN referrals_week>=20 THEN 30 ELSE 0 END) + (CASE WHEN level10_hour>=10 THEN 25 ELSE 0 END) + (CASE WHEN generations_hour>=600 THEN 20 ELSE 0 END) + (CASE WHEN promos_day>=10 THEN 20 ELSE 0 END)) AS risk_score FROM counts
), signals AS (
 SELECT * FROM scored WHERE risk_score>=30 OR level10_hour>=10 OR generations_hour>=600 OR promos_day>=10
), candidates AS (
 SELECT player_id FROM signals UNION SELECT player_id FROM latest WHERE decision IN ('monitor','escalated')
), queue AS (
 SELECT p.id AS player_id,p.total_xp::text AS total_xp,p.created_at,
 coalesce(c.referrals_hour,0) AS referrals_hour,coalesce(c.referrals_day,0) AS referrals_day,coalesce(c.referrals_week,0) AS referrals_week,coalesce(c.risk_score,0) AS risk_score,
 coalesce(c.level10_hour,0) AS level10_hour,coalesce(c.generations_hour,0) AS generations_hour,coalesce(c.promos_day,0) AS promos_day,
 (s.player_id IS NOT NULL) AS current_signal,coalesce(l.decision,'unreviewed') AS decision,l.reason,l.created_at AS reviewed_at
 FROM candidates k JOIN magical_seal.players p ON p.id=k.player_id
 LEFT JOIN scored c ON c.player_id=p.id LEFT JOIN signals s ON s.player_id=p.id LEFT JOIN latest l ON l.player_id=p.id
), limited AS (
 SELECT * FROM queue ORDER BY (decision='escalated') DESC,current_signal DESC,risk_score DESC,referrals_hour DESC,referrals_day DESC,generations_hour DESC,player_id LIMIT 50
), history AS (
 SELECT request_id,player_id,actor_id,decision,reason,created_at FROM magical_seal.fraud_review_events ORDER BY created_at DESC,request_id DESC LIMIT 50
)
SELECT jsonb_build_object('as_of',now(),'current_signals',(SELECT count(*) FROM signals),'queue_total',(SELECT count(*) FROM queue),
 'queue',coalesce((SELECT jsonb_agg(to_jsonb(q) ORDER BY (decision='escalated') DESC,current_signal DESC,risk_score DESC,referrals_hour DESC,referrals_day DESC,generations_hour DESC,player_id) FROM limited q),'[]'::jsonb),
 'history',coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY created_at DESC,request_id DESC) FROM history h),'[]'::jsonb)) AS result`;
export function validateReview(body){
 const {request,player_id,decision,reason}=body||{};
 if(!validPlayerId(request)||!validPlayerId(player_id)||!['monitor','cleared','escalated'].includes(decision)||typeof reason!=='string'||reason.trim().length<1||reason.trim().length>300)throw new Rejected('Invalid review');
 return {request:request.toLowerCase(),player_id:player_id.toLowerCase(),decision,reason:reason.trim()};
}
export async function recordReview(pool,actor,body){
 const v=validateReview(body);
 if(v.player_id===actor.toLowerCase())throw new Rejected('Cannot review own account');
 const args=[v.request,v.player_id,actor,v.decision,v.reason];
 const inserted=await pool.query(`INSERT INTO magical_seal.fraud_review_events(request_id,player_id,actor_id,decision,reason)
 SELECT $1::uuid,p.id,$3::uuid,$4,$5 FROM magical_seal.players p WHERE p.id=$2::uuid
 ON CONFLICT(request_id) DO NOTHING RETURNING *`,args);
 const r=inserted.rows[0]||(await pool.query('SELECT * FROM magical_seal.fraud_review_events WHERE request_id=$1',[v.request])).rows[0];
 if(!r||r.player_id!==v.player_id||r.actor_id!==actor.toLowerCase()||r.decision!==v.decision||r.reason!==v.reason)throw new Rejected('Unknown account or request conflict');
 return {request_id:r.request_id,player_id:r.player_id,decision:r.decision,reason:r.reason,created_at:r.created_at};
}
