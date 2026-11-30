import {validPlayerId} from './snapshot-scope.mjs';
import {Rejected} from './audit-errors.mjs';
const fail=()=>{throw new Rejected('Invalid announcement request');};
export function announcementInput(b){
 if(!validPlayerId(b?.request)||!['create','publish','archive'].includes(b.command))fail();
 const v={command:b.command};
 if(b.command==='create'){
  if(typeof b.title!=='string'||typeof b.body!=='string'||typeof b.pinned!=='boolean'||!['news','update','event','maintenance'].includes(b.category))fail();
  v.title=b.title.trim();v.body=b.body.trim();v.category=b.category;v.pinned=b.pinned;
  if(!v.title||v.title.length>100||!v.body||v.body.length>2000||/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/.test(v.title+v.body))fail();
 }else{if(!validPlayerId(b.id))fail();v.id=b.id.toLowerCase();}
 return {request:b.request.toLowerCase(),payload:v};
}
const fields='id,title,body,category,pinned,status,created_at,published_at';
export const feedSQL=`SELECT id,title,body,category,pinned,published_at FROM magical_seal.announcements WHERE status='published' ORDER BY pinned DESC,published_at DESC,id LIMIT 20`;
export function announcementService(pool,{now=Date.now}={}){
 let cache=null,pending=null,version=0;
 async function feed(){if(cache&&now()-cache.at<30000)return cache.data;if(pending)return pending;const v=version;const task=(async()=>{const r=await pool.query({text:feedSQL,query_timeout:5000});const data={items:r.rows};if(v===version)cache={at:now(),data};return data;})();pending=task;try{return await task;}finally{if(pending===task)pending=null;}}
 async function list(body={}){const offset=body.offset??0;if(!Number.isSafeInteger(offset)||offset<0||offset>10000)fail();const r=await pool.query({text:`SELECT ${fields} FROM magical_seal.announcements ORDER BY created_at DESC,id OFFSET $1 LIMIT 21`,values:[offset],query_timeout:5000});return {items:r.rows.slice(0,20),next_offset:r.rows.length>20?offset+20:null};}
 async function history(body){if(!validPlayerId(body?.id))fail();const r=await pool.query({text:'SELECT command,actor_id,created_at FROM magical_seal.announcement_events WHERE announcement_id=$1 ORDER BY created_at DESC,request_id LIMIT 50',values:[body.id],query_timeout:5000});return {events:r.rows};}
 async function write(uid,b){const v=announcementInput(b);const r=await pool.query('SELECT magical_seal.announcement_command($1,$2,$3::jsonb) AS result',[uid,v.request,JSON.stringify(v.payload)]);version++;cache=null;pending=null;return r.rows[0].result;}
 return {feed,list,history,write};
}
