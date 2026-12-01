// Owner-operated refund and reconciliation; never imported by the game server.
import {createHash} from 'node:crypto';
import {open,lstat} from 'node:fs/promises';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import pg from 'pg';

export function validateOrder(o){
 if(!o||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(o.id)||!o.paid_at||typeof o.charge_id!=='string'||!o.charge_id||o.charge_id.length>512||!Number.isSafeInteger(o.amount)||o.amount<1||!Number.isSafeInteger(Number(o.telegram_id))||Number(o.telegram_id)<=0||!['spheres','moves'].includes(o.product))throw Error('Settled order required');
 return o;
}
export async function reconcile(order,call,maxPages=20){
 const o=validateOrder(order);
 let incoming=0,outgoing=0,mismatch=false,complete=false;
 for(let page=0;page<maxPages;page++){
  const data=await call('getStarTransactions',{offset:page*100,limit:100});
  if(!Array.isArray(data?.transactions)||data.transactions.length>100)throw Error('Invalid Stars history');
  for(const t of data.transactions){
   if(t.id!==o.charge_id)continue;
   const p=t.source||t.receiver;
   if(!p||p.type!=='user'||String(p.user?.id)!==String(o.telegram_id)||t.amount!==o.amount||(t.nanostar_amount??0)!==0){mismatch=true;continue;}
   if(t.source&&!t.receiver&&p.transaction_type==='invoice_payment'&&p.invoice_payload==='MSX:'+o.id)incoming++;
   else if(t.receiver&&!t.source)outgoing++;
   else mismatch=true;
  }
  if(data.transactions.length<100){complete=true;break;}
 }
 if(mismatch||incoming>1||outgoing>1)return 'review';
 if(outgoing===1)return 'refunded';
 if(!complete)return 'history_incomplete';
 return incoming===1?'paid':'not_found';
}
export async function refundReviewed(order,{call,record,confirm}){
 const o=validateOrder(order);
 if(confirm!==o.id)throw Error('Explicit matching order approval required');
 const before=await reconcile(o,call);
 if(before!=='paid')return {status:before,submitted:false};
 // The exclusive durable intent MUST be recorded before the remote mutation.
 await record('intent',o);
 try{
  const result=await call('refundStarPayment',{user_id:Number(o.telegram_id),telegram_payment_charge_id:o.charge_id});
  if(result!==true)throw Error('Refund not confirmed');
  await record('confirmed',o);
  return {status:'refund_confirmed',submitted:true};
 }catch{
  // Never auto-retry a remote financial mutation after uncertain response.
  await record('unconfirmed',o).catch(()=>{});
  return {status:'manual_reconciliation_required',submitted:true};
 }
}
export function botCall(token,request=fetch){
 if(!/^\d{5,16}:[A-Za-z0-9_-]{20,100}$/.test(token||''))throw Error('Bot token required');
 return async(method,body={})=>{
  if(!['getMe','getWebhookInfo','getStarTransactions','refundStarPayment'].includes(method))throw Error('Unsupported method');
  const r=await request('https://api.telegram.org/bot'+token+'/'+method,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000),redirect:'error'});
  const j=await r.json();if(!r.ok||!j.ok)throw Error('Telegram API request failed');
  return j.result;
 };
}
async function main(env,action){
 const call=botCall(env.BOT_TOKEN),me=await call('getMe');
 if(String(me.id)!==env.EXPECTED_BOT_ID||!me.is_bot)throw Error('Unexpected bot');
 if(action==='webhook-info'){
  const x=await call('getWebhookInfo');
  console.log({expectedURL:x.url===env.EXPECTED_WEBHOOK_URL,pending:x.pending_update_count,hasError:!!x.last_error_message,allowedUpdates:x.allowed_updates??null});return;
 }
 if(!['inspect','refund'].includes(action)||!/^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i.test(env.STARS_ORDER_ID||''))throw Error('Specify order UUID and action');
 const db=new URL(env.STARS_READONLY_DATABASE_URL);
 if(!['postgres:','postgresql:'].includes(db.protocol)||db.searchParams.get('sslmode')!=='verify-full')throw Error('Verified TLS read-only DB connection required');
 const pool=new pg.Pool({connectionString:db.href,max:1,connectionTimeoutMillis:5000,statement_timeout:10000});
 let order;
 try{
  const c=await pool.connect();
  try{await c.query('BEGIN READ ONLY');order=(await c.query('SELECT id,telegram_id,product,pack,amount,charge_id,paid_at FROM magical_seal.star_orders WHERE id=$1',[env.STARS_ORDER_ID])).rows[0];await c.query('COMMIT');}catch(e){await c.query('ROLLBACK').catch(()=>{});throw e;}finally{c.release();}
 }finally{await pool.end();}
 validateOrder(order);
 if(action==='inspect'){console.log({orderId:order.id,product:order.product,pack:order.pack,stars:order.amount,status:await reconcile(order,call)});return;}
 const dir=env.STARS_AUDIT_DIR;
 if(!dir)throw Error('Private audit directory required');
 const ds=await lstat(dir);if(!ds.isDirectory()||ds.isSymbolicLink()||(ds.mode&0o077)!==0||(process.getuid&&ds.uid!==process.getuid()))throw Error('Audit directory must be owner-only');
 const base=join(dir,createHash('sha256').update(String(me.id)+':'+order.charge_id).digest('hex'));
 const record=async(status,o)=>{
  // Exclusive files prevent retry or overwrite even after a crash.
  const f=await open(base+'.'+status+'.json','wx',0o600);
  try{await f.writeFile(JSON.stringify({status,orderId:o.id,product:o.product,pack:o.pack,stars:o.amount,at:new Date().toISOString()})+'\n');await f.sync();}finally{await f.close();}
  const d=await open(dir,'r');try{await d.sync();}finally{await d.close();}
 };
 if(env.CONFIRM_STARS_REFUND!==order.id)throw Error('Confirm exact order ID after human review');
 console.log(await refundReviewed(order,{call,record,confirm:env.CONFIRM_STARS_REFUND}));
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)main(process.env,process.argv[2]).catch(()=>{console.error('Stars operation stopped. Verify configuration and review audit/history; do not retry uncertain refunds.');process.exitCode=1;});
