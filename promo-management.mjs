import {validPlayerId} from './snapshot-scope.mjs';
import {Rejected} from './audit-errors.mjs';
const reject=()=>{throw new Rejected('Invalid promo request');};
export function promoCode(value){if(typeof value!=='string'||value.length>64)reject();const code=value.trim().toUpperCase();if(!/^[A-Z0-9_-]{4,48}$/.test(code))reject();return code;}
export function promoInput(b){
 if(!validPlayerId(b?.request)||!['create','disable','enable'].includes(b.command))reject();
 const v={request:b.request.toLowerCase(),command:b.command,code:promoCode(b.code)};
 if(b.command==='create'){
  for(const [key,max] of [['spheres',100000],['traversal_seals',10000],['fate_seals',1000],['max_uses',100000]]){
   const n=b[key];if(!Number.isSafeInteger(n)||n<(key==='max_uses'?1:0)||n>max)reject();v[key]=n;
  }
  if(v.spheres+v.traversal_seals+v.fate_seals===0)reject();
  if(b.expires_at!==null&&(typeof b.expires_at!=='string'||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(b.expires_at)||!Number.isFinite(Date.parse(b.expires_at))||new Date(b.expires_at).toISOString()!==b.expires_at))reject();
  v.expires_at=b.expires_at;
 }
 return v;
}
const fields='code,spheres,traversal_seals,fate_seals,max_uses,uses,active,expires_at,created_at';
export const promoListSQL=`SELECT ${fields},CASE WHEN NOT active THEN 'disabled' WHEN expires_at<=now() THEN 'expired' WHEN uses>=max_uses THEN 'exhausted' ELSE 'active' END AS status FROM magical_seal.promo_codes WHERE ($1::text IS NULL OR code>$1) ORDER BY code LIMIT 21`;
export async function promoList(pool,b={}){
 const cursor=b.cursor==null?null:promoCode(b.cursor);
 const r=await pool.query({text:promoListSQL,values:[cursor],query_timeout:5000});
 const codes=r.rows.slice(0,20);return {codes,next_cursor:r.rows.length>20?codes.at(-1).code:null};
}
export const promoDetailSQL=`SELECT jsonb_build_object('campaign',to_jsonb(p),'redemptions',coalesce((SELECT jsonb_agg(to_jsonb(r) ORDER BY redeemed_at DESC,player_id) FROM (SELECT player_id,redeemed_at FROM magical_seal.promo_redemptions WHERE code=p.code ORDER BY redeemed_at DESC,player_id LIMIT 30) r),'[]'::jsonb),'history',coalesce((SELECT jsonb_agg(to_jsonb(h) ORDER BY created_at DESC,request_id DESC) FROM (SELECT request_id,actor_id,command,created_at FROM magical_seal.promo_admin_events WHERE code=p.code ORDER BY created_at DESC,request_id DESC LIMIT 20) h),'[]'::jsonb)) AS result FROM (SELECT ${fields},CASE WHEN NOT active THEN 'disabled' WHEN expires_at<=now() THEN 'expired' WHEN uses>=max_uses THEN 'exhausted' ELSE 'active' END AS status FROM magical_seal.promo_codes WHERE code=$1) p`;
export async function promoDetail(pool,b){const r=await pool.query({text:promoDetailSQL,values:[promoCode(b?.code)],query_timeout:5000});return {detail:r.rows[0]?.result??null};}
export async function promoCommand(pool,actor,body){
 const v=promoInput(body),payload=JSON.stringify(v),c=await pool.connect();
 try{
  await c.query('BEGIN');await c.query("SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='10s'");
  await c.query('SELECT pg_advisory_xact_lock(hashtextextended($1,0))',[v.request]);
  const prior=(await c.query('SELECT result,actor_id=$2::uuid AND payload=$3::jsonb AS matches FROM magical_seal.promo_admin_events WHERE request_id=$1',[v.request,actor,payload])).rows[0];
  if(prior){if(!prior.matches)throw new Rejected('Request conflict');await c.query('COMMIT');return prior.result;}
  let r;
  if(v.command==='create'){
   if(v.expires_at!==null&&Date.parse(v.expires_at)<=Date.now())reject();
   r=await c.query(`INSERT INTO magical_seal.promo_codes(code,spheres,traversal_seals,fate_seals,max_uses,expires_at) VALUES($1,$2,$3,$4,$5,$6) ON CONFLICT(code) DO NOTHING RETURNING ${fields}`,[v.code,v.spheres,v.traversal_seals,v.fate_seals,v.max_uses,v.expires_at]);
  }else{
   r=await c.query(`UPDATE magical_seal.promo_codes SET active=$2 WHERE code=$1 AND (NOT $2::boolean OR ((expires_at IS NULL OR expires_at>clock_timestamp()) AND (max_uses IS NULL OR uses<max_uses))) RETURNING ${fields}`,[v.code,v.command==='enable']);
  }
  if(!r.rows[0])throw new Rejected('Code exists, unavailable or expired');
  const result={campaign:r.rows[0]};
  await c.query('INSERT INTO magical_seal.promo_admin_events(request_id,actor_id,code,command,payload,result) VALUES($1,$2,$3,$4,$5::jsonb,$6::jsonb)',[v.request,actor,v.code,v.command,payload,JSON.stringify(result)]);
  await c.query('COMMIT');return JSON.parse(JSON.stringify(result));
 }catch(e){try{await c.query('ROLLBACK');}catch{}throw e;}finally{c.release();}
}
