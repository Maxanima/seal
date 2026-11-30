import {validPlayerId} from './snapshot-scope.mjs';
import {Rejected} from './audit-errors.mjs';
export const durations=[1,24,72,168,720];
export function restrictionInput(b){
 if(!validPlayerId(b?.request)||!validPlayerId(b.player_id)||!['restrict','lift'].includes(b.command)||typeof b.reason!=='string'||b.reason.trim().length<1||b.reason.trim().length>300)throw new Rejected('Invalid restriction request');
 const v={request:b.request.toLowerCase(),player_id:b.player_id.toLowerCase(),command:b.command,reason:b.reason.trim()};
 if(v.command==='restrict'){if(!durations.includes(b.hours))throw new Rejected('Invalid duration');v.hours=b.hours;}
 return v;
}
export const restrictionsSQL=`SELECT player_id,until_at,reason,updated_at FROM magical_seal.account_restrictions WHERE until_at>clock_timestamp() AND ($1::uuid IS NULL OR player_id>$1::uuid) ORDER BY player_id LIMIT 21`;
export async function restrictionList(pool,b={}){
 const cursor=b.cursor??null;if(cursor!==null&&!validPlayerId(cursor))throw new Rejected('Invalid cursor');
 const r=await pool.query({text:restrictionsSQL,values:[cursor],query_timeout:5000});const accounts=r.rows.slice(0,20);
 return {accounts,next_cursor:r.rows.length>20?accounts.at(-1).player_id:null};
}
export async function restrictionCommand(pool,actor,ids,b){
 const v=restrictionInput(b),payload=JSON.stringify(v);
 if(v.player_id===actor.toLowerCase())throw new Rejected('Cannot restrict own account');
 const c=await pool.connect();
 try{
  await c.query('BEGIN');await c.query("SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='10s'");
  await c.query("SELECT pg_advisory_xact_lock(hashtextextended('restriction-request:'||$1,0))",[v.request]);
  const prior=(await c.query('SELECT result,actor_id=$2::uuid AND payload=$3::jsonb AS matches FROM magical_seal.restriction_events WHERE request_id=$1',[v.request,actor,payload])).rows[0];
  if(prior){if(!prior.matches)throw new Rejected('Request conflict');await c.query('COMMIT');return prior.result;}
  await c.query("SELECT pg_advisory_xact_lock(hashtextextended('restriction:'||$1,0))",[v.player_id]);
  const target=(await c.query('SELECT telegram_id::text AS telegram_id FROM magical_seal.players WHERE id=$1',[v.player_id])).rows[0];
  if(!target||ids.has(target.telegram_id))throw new Rejected('Unknown or protected account');
  let r;
  if(v.command==='restrict'){
   r=await c.query(`INSERT INTO magical_seal.account_restrictions(player_id,until_at,reason) VALUES($1,clock_timestamp()+make_interval(hours=>$2),$3)
    ON CONFLICT(player_id) DO UPDATE SET until_at=EXCLUDED.until_at,reason=EXCLUDED.reason,updated_at=clock_timestamp() RETURNING player_id,until_at,reason,updated_at`,[v.player_id,v.hours,v.reason]);
  }else{
   r=await c.query('UPDATE magical_seal.account_restrictions SET until_at=clock_timestamp(),reason=$2,updated_at=clock_timestamp() WHERE player_id=$1 AND until_at>clock_timestamp() RETURNING player_id,until_at,reason,updated_at',[v.player_id,v.reason]);
  }
  if(!r.rows[0])throw new Rejected('No active restriction');
  const result={restriction:r.rows[0],active:v.command==='restrict'};
  await c.query('INSERT INTO magical_seal.restriction_events(request_id,actor_id,player_id,command,reason,payload,result) VALUES($1,$2,$3,$4,$5,$6::jsonb,$7::jsonb)',[v.request,actor,v.player_id,v.command,v.reason,payload,JSON.stringify(result)]);
  await c.query('COMMIT');return JSON.parse(JSON.stringify(result));
 }catch(e){try{await c.query('ROLLBACK');}catch{}throw e;}finally{c.release();}
}
