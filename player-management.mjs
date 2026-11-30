import {validPlayerId} from './snapshot-scope.mjs';
import {Rejected} from './audit-errors.mjs';
export function directoryInput(body={}){
 const search=body.search??'',cursor=body.cursor??null;
 if(typeof search!=='string'||search.length>64||cursor!==null&&!validPlayerId(cursor))throw new Rejected('Invalid search');
 const s=search.trim();
 if(s&&cursor!==null)throw new Rejected('Search cannot be paginated');
 if(!s)return {mode:'directory',value:cursor};
 if(validPlayerId(s))return {mode:'uuid',value:s.toLowerCase()};
 if(/^[1-9][0-9]{0,15}$/.test(s)&&Number.isSafeInteger(Number(s)))return {mode:'telegram',value:s};
 throw new Rejected('Use exact player UUID or numeric Telegram ID');
}
const fields='p.id AS player_id,p.created_at,p.total_xp::text AS total_xp,p.spheres::text AS spheres,p.seal_units::text AS seal_units';
export const directorySQL={
 directory:`SELECT ${fields} FROM magical_seal.players p WHERE ($1::uuid IS NULL OR p.id>$1::uuid) ORDER BY p.id LIMIT 21`,
 uuid:`SELECT ${fields} FROM magical_seal.players p WHERE p.id=$1::uuid`,
 telegram:`SELECT ${fields} FROM magical_seal.players p WHERE p.telegram_id=$1::bigint`
};
export async function playerDirectory(pool,body){
 const {mode,value}=directoryInput(body);
 const r=await pool.query({text:directorySQL[mode],values:[value],query_timeout:5000});
 const rows=r.rows.slice(0,20);
 return {players:rows,next_cursor:mode==='directory'&&r.rows.length>20?rows.at(-1).player_id:null};
}
export const playerSQL=`SELECT jsonb_build_object(
 'player_id',p.id,'telegram_id',p.telegram_id::text,'created_at',p.created_at,'total_xp',p.total_xp::text,
 'spheres',p.spheres::text,'seal_units',p.seal_units::text,
 'figures',(SELECT count(*) FROM magical_seal.figures WHERE player_id=p.id),
 'generations',(SELECT count(*) FROM magical_seal.actions WHERE player_id=p.id AND action='seal_generation_staging'),
 'mines',coalesce((SELECT total_mines FROM magical_seal.mining_state WHERE player_id=p.id),0)::text,
 'last_action_at',(SELECT max(created_at) FROM magical_seal.actions WHERE player_id=p.id),
 'referrals',(SELECT count(*) FROM magical_seal.referrals WHERE sponsor_id=p.id),
 'level10_referrals',(SELECT count(*) FROM magical_seal.referrals WHERE sponsor_id=p.id AND level10_paid),
 'sponsor',(SELECT sponsor_id FROM magical_seal.referrals WHERE friend_id=p.id),
 'friends',coalesce((SELECT jsonb_agg(to_jsonb(f) ORDER BY f.created_at DESC,f.friend_id) FROM
 (SELECT friend_id,created_at,level10_paid FROM magical_seal.referrals WHERE sponsor_id=p.id ORDER BY created_at DESC,friend_id LIMIT 20) f),'[]'::jsonb),
 'operations',coalesce((SELECT jsonb_agg(jsonb_build_object('action',a.action,'created_at',a.created_at,'request_id',a.request_id,
 'movements',coalesce((SELECT jsonb_agg(jsonb_build_object('currency',l.currency,'delta',l.delta::text) ORDER BY l.currency) FROM magical_seal.ledger l WHERE l.player_id=p.id AND l.request_id=a.request_id),'[]'::jsonb)) ORDER BY a.created_at DESC,a.request_id DESC)
 FROM (SELECT action,created_at,request_id FROM magical_seal.actions WHERE player_id=p.id ORDER BY created_at DESC,request_id DESC LIMIT 30) a),'[]'::jsonb),
 'restriction',(SELECT jsonb_build_object('active',until_at>clock_timestamp(),'until_at',until_at,'reason',reason) FROM magical_seal.account_restrictions WHERE player_id=p.id),
 'restriction_history',coalesce((SELECT jsonb_agg(to_jsonb(e) ORDER BY created_at DESC,request_id DESC) FROM (SELECT request_id,command,reason,created_at,result->'restriction'->>'until_at' AS until_at FROM magical_seal.restriction_events WHERE player_id=p.id ORDER BY created_at DESC,request_id DESC LIMIT 20) e),'[]'::jsonb),
 'reviews',coalesce((SELECT jsonb_agg(to_jsonb(v) ORDER BY v.created_at DESC,v.request_id DESC) FROM
 (SELECT request_id,decision,reason,created_at FROM magical_seal.fraud_review_events WHERE player_id=p.id ORDER BY created_at DESC,request_id DESC LIMIT 20) v),'[]'::jsonb)
 ) AS result FROM magical_seal.players p WHERE p.id=$1::uuid`;
export async function playerDetail(pool,body){
 if(!validPlayerId(body?.player_id))throw new Rejected('Invalid player ID');
 const r=await pool.query({text:playerSQL,values:[body.player_id.toLowerCase()],query_timeout:8000});
 return {player:r.rows[0]?.result??null};
}
