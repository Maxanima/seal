import {validPlayerId} from './snapshot-scope.mjs';
import {Rejected} from './audit-errors.mjs';
export const categories=['mining','account','currency','collection','marketplace','aporia','referrals','bug','suggestions','other'];
export const statuses=['new','in_progress','awaiting_player','resolved'];
const fail=()=>{throw new Rejected('Invalid support request');};
function text(v,max){if(typeof v!=='string'||!v.trim()||v.trim().length>max||/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/.test(v))fail();return v.trim();}
export function supportInput(b,admin=false){
 if(!validPlayerId(b?.request)||!(admin?['reply','note','status']:['create','reply']).includes(b.command))fail();
 const p={command:b.command};
 if(b.command==='create'){if(!categories.includes(b.category))fail();p.category=b.category;p.subject=text(b.subject,100);p.body=text(b.body,2000);}
 else{if(!validPlayerId(b.id))fail();p.id=b.id.toLowerCase();if(b.command==='status'){if(!statuses.includes(b.status))fail();p.status=b.status;}else p.body=text(b.body,2000);}
 return {request:b.request.toLowerCase(),payload:p};
}
const fields='id,category,subject,status,created_at,updated_at,reply_version,seen_version';
export function supportService(pool){
 async function list(uid,b={},admin=false){
  const offset=b.offset??0,filter=b.status??null;if(!Number.isSafeInteger(offset)||offset<0||offset>10000||(filter!==null&&!statuses.includes(filter)))fail();
  const r=await pool.query({text:`SELECT ${fields}${admin?',player_id':''} FROM magical_seal.support_tickets WHERE ($2::boolean OR player_id=$1) AND ($3::text IS NULL OR status=$3) ORDER BY updated_at DESC,id OFFSET $4 LIMIT 21`,values:[uid,admin,filter,offset],query_timeout:5000});
  return {items:r.rows.slice(0,20),next_offset:r.rows.length>20?offset+20:null};
 }
 async function counts(uid,admin=false){
  const r=await pool.query({text:`SELECT count(*) FILTER(WHERE status='new')::integer AS new,count(*) FILTER(WHERE status='in_progress')::integer AS in_progress,count(*) FILTER(WHERE status='awaiting_player')::integer AS awaiting_player,count(*) FILTER(WHERE status='resolved')::integer AS resolved,count(*) FILTER(WHERE reply_version>seen_version)::integer AS unread FROM magical_seal.support_tickets WHERE ($2::boolean OR player_id=$1)`,values:[uid,admin],query_timeout:5000});return r.rows[0];
 }
 async function detail(uid,b,admin=false){
  if(!validPlayerId(b?.id))fail();const offset=b.offset??0;if(!Number.isSafeInteger(offset)||offset<0||offset>10000)fail();
  const r=await pool.query({text:`SELECT jsonb_build_object('ticket',to_jsonb(t),'messages',coalesce((SELECT jsonb_agg(to_jsonb(m) ORDER BY m.created_at,m.id) FROM (SELECT id,kind,body,created_at${admin?',actor_id':''} FROM magical_seal.support_messages WHERE ticket_id=t.id AND ($3::boolean OR kind<>'note') ORDER BY created_at DESC,id DESC OFFSET $4 LIMIT 50) m),'[]'::jsonb)) AS result FROM (SELECT ${fields}${admin?',player_id':''} FROM magical_seal.support_tickets WHERE id=$2 AND ($3::boolean OR player_id=$1)) t`,values:[uid,b.id,admin,offset],query_timeout:5000});
  if(!r.rows[0])throw new Rejected('Ticket unavailable');return r.rows[0].result;
 }
 async function seen(uid,b){if(!validPlayerId(b?.id)||!Number.isSafeInteger(b.version)||b.version<0||b.version>2147483647)fail();const r=await pool.query('UPDATE magical_seal.support_tickets SET seen_version=greatest(seen_version,$3) WHERE id=$2 AND player_id=$1 AND reply_version>=$3 RETURNING id',[uid,b.id,b.version]);if(!r.rows.length)throw new Rejected('Ticket unavailable');return {ok:true};}
 async function write(uid,b,admin=false){const v=supportInput(b,admin);const r=await pool.query('SELECT magical_seal.support_command($1,$2,$3,$4::jsonb) AS result',[uid,v.request,admin,JSON.stringify(v.payload)]);return r.rows[0].result;}
 return {list,counts,detail,seen,write};
}
