import {createHash} from 'node:crypto';
// uid is supplied only by verified server session authentication.
const digest=t=>createHash('sha256').update(t).digest('hex');
export function accountSecurity(pool){
 async function sessions(uid,token){
  const {rows}=await pool.query("SELECT count(*)::integer AS active, count(*) FILTER (WHERE token_hash=$2)::integer AS current FROM magical_seal.sessions WHERE player_id=$1 AND expires_at>clock_timestamp()",[uid,digest(token)]);
  return {active:rows[0].active,other:Math.max(0,rows[0].active-rows[0].current)};
 }
 async function revokeOthers(uid,token){
  const result=await pool.query("DELETE FROM magical_seal.sessions WHERE player_id=$1 AND token_hash<>$2 AND expires_at>clock_timestamp()",[uid,digest(token)]);
  return {revoked:result.rowCount};
 }
 return {sessions,revokeOthers};
}
// Existing restricted cleanup RPC removes only expired sessions/proofs.
// Coalesce work and retry later after failures; no additional DB role privileges.
export function loginCleanup(pool,{now=Date.now,interval=900000,log=()=>{}}={}){
 let last=-Infinity,pending=null;
 return async function cleanup(){
  if(pending)return pending;
  const t=now();if(t-last<interval)return false;last=t;
  pending=(async()=>{try{await pool.query({text:'SELECT magical_seal.cleanup_login_state()',query_timeout:5000});return true;}catch(e){log({event:'login_cleanup_failed',code:e.code||'cleanup_error'});return false;}})();
  try{return await pending;}finally{pending=null;}
 };
}
