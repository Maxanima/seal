import {validPlayerId} from './snapshot-scope.mjs';
import {Rejected} from './audit-errors.mjs';
export function releaseInput(b){
 if(!validPlayerId(b?.request)||!validPlayerId(b.friend_id)||typeof b.reason!=='string'||b.reason.trim().length<1||b.reason.trim().length>300)throw new Rejected('Invalid release request');
 return {request:b.request.toLowerCase(),friend_id:b.friend_id.toLowerCase(),reason:b.reason.trim()};
}
export const holdListSQL=`WITH pending AS (
 SELECT h.friend_id,r.sponsor_id,h.reason,h.created_at,200 AS spheres
 FROM magical_seal.referral_reward_holds h JOIN magical_seal.referrals r USING(friend_id) WHERE h.released_at IS NULL
), page AS (
 SELECT * FROM pending WHERE ($1::uuid IS NULL OR friend_id>$1::uuid) ORDER BY friend_id LIMIT 21
), history AS (
 SELECT h.friend_id,r.sponsor_id,h.released_at,h.released_by,h.release_reason,200 AS spheres
 FROM magical_seal.referral_reward_holds h JOIN magical_seal.referrals r USING(friend_id) WHERE h.released_at IS NOT NULL
 ORDER BY h.released_at DESC,h.friend_id LIMIT 20
)
SELECT jsonb_build_object('pending_count',(SELECT count(*) FROM pending),'pending_spheres',(SELECT (count(*)*200)::text FROM pending),
 'holds',coalesce((SELECT jsonb_agg(to_jsonb(p) ORDER BY friend_id) FROM page p),'[]'::jsonb),
 'history',coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY released_at DESC,friend_id) FROM history h),'[]'::jsonb)) AS result`;
export async function referralHolds(pool,b={}){
 const cursor=b.cursor??null;if(cursor!==null&&!validPlayerId(cursor))throw new Rejected('Invalid cursor');
 const data=(await pool.query({text:holdListSQL,values:[cursor],query_timeout:8000})).rows[0]?.result;if(!data)throw Error('Referral report unavailable');
 const holds=data.holds.slice(0,20);return {...data,holds,next_cursor:data.holds.length>20?holds.at(-1).friend_id:null};
}
export async function releaseReferral(pool,actor,b){
 const v=releaseInput(b),c=await pool.connect();
 try{
  await c.query('BEGIN');await c.query("SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='10s'");
  const link=(await c.query('SELECT sponsor_id FROM magical_seal.referrals WHERE friend_id=$1',[v.friend_id])).rows[0];
  if(!link)throw new Rejected('Unknown referral');
  // Same sponsor row lock as registration and ledger updates; stable lock order.
  await c.query('SELECT id FROM magical_seal.players WHERE id=$1 FOR UPDATE',[link.sponsor_id]);
  const h=(await c.query('SELECT * FROM magical_seal.referral_reward_holds WHERE friend_id=$1',[v.friend_id])).rows[0];
  if(!h)throw new Rejected('No pending reward');
  if(h.released_at){if(h.release_request!==v.request||h.released_by!==actor.toLowerCase()||h.release_reason!==v.reason)throw new Rejected('Already released');await c.query('COMMIT');return {friend_id:v.friend_id,sponsor_id:link.sponsor_id,spheres:200,released_at:new Date(h.released_at).toISOString()};}
  const update=(await c.query('UPDATE magical_seal.referral_reward_holds SET released_at=clock_timestamp(),released_by=$2,release_request=$3,release_reason=$4 WHERE friend_id=$1 AND released_at IS NULL RETURNING released_at',[v.friend_id,actor,v.request,v.reason])).rows[0];
  if(!update)throw new Rejected('Already released');
  await c.query("SELECT magical_seal.apply_currency_action($1,$2,'referral_registration',200,0)",[link.sponsor_id,h.reward_request]);
  await c.query('COMMIT');return {friend_id:v.friend_id,sponsor_id:link.sponsor_id,spheres:200,released_at:new Date(update.released_at).toISOString()};
 }catch(e){try{await c.query('ROLLBACK');}catch{}if(e.code==='23505')throw new Rejected('Request conflict');throw e;}finally{c.release();}
}
