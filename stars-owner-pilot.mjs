import {authenticated,invoice} from './Magical_Seal_v93_2_2_Stars.mjs';
import {Rejected} from './audit-errors.mjs';
const request='00000000-0000-4000-8000-000000000001';
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export function pilotConfig(mode='0',id='',admins=new Set()){
 if(mode==='0')return null;
 if(mode!=='owner_pilot'||!/^\d{1,16}$/.test(id)||!Number.isSafeInteger(Number(id))||Number(id)<=0||String(Number(id))!==id||!admins.has(id))throw Error('Pilot requires one explicit administrator Telegram ID');
 return id;
}
export function starsPilot(pool,telegram,id){
 async function eligible(uid){
  if(!id||!uuid.test(uid||''))return false;
  return (await pool.query('SELECT 1 FROM magical_seal.players WHERE id=$1 AND telegram_id=$2',[uid,id])).rowCount===1;
 }
 async function available(uid){
  if(!await eligible(uid))return false;
  const r=await pool.query('SELECT charge_id,pilot_precheckout_id FROM magical_seal.star_orders WHERE player_id=$1 AND request_id=$2',[uid,request]);
  return !r.rows[0]||(!r.rows[0].charge_id&&!r.rows[0].pilot_precheckout_id);
 }
 async function order(uid,body){
  if(!await eligible(uid)||!telegram?.createInvoiceLink||!uuid.test(body?.request||'')||body.pack!==10||(body.product??'spheres')!=='spheres')throw new Rejected('Pilot checkout unavailable');
  await pool.query("INSERT INTO magical_seal.star_orders(player_id,request_id,telegram_id,pack,amount,product) SELECT id,$2,telegram_id,10,1,'spheres' FROM magical_seal.players WHERE id=$1 AND telegram_id=$3 ON CONFLICT(player_id,request_id) DO NOTHING",[uid,request,id]);
  const o=(await pool.query("SELECT id,pack,amount,product,charge_id,pilot_precheckout_id FROM magical_seal.star_orders WHERE player_id=$1 AND request_id=$2 AND telegram_id=$3 AND product='spheres' AND pack=10 AND amount=1",[uid,request,id])).rows[0];
  if(!o||o.charge_id||o.pilot_precheckout_id)throw new Rejected('Pilot purchase already submitted; contact Support');
  const link=await telegram.createInvoiceLink({...invoice(o),title:'Pilot: 10 Spheres',description:'One-time real payment test: 1 Telegram Star. Refund will be reviewed through Support.'});
  return {orderId:o.id,invoiceUrl:link};
 }
 async function precheckout(update,header,secret,active){
  if(!authenticated(secret,header))throw Error('Unauthorized');
  const q=update?.pre_checkout_query;
  if(!q||!telegram?.answerPreCheckoutQuery)throw Error('Checkout unavailable');
  const orderId=typeof q.invoice_payload==='string'&&q.invoice_payload.startsWith('MSX:')?q.invoice_payload.slice(4):'';
  let ok=false;
  if(active&&id&&String(q.from?.id)===id&&q.currency==='XTR'&&q.total_amount===1&&uuid.test(orderId)&&typeof q.id==='string'&&q.id.length>0&&q.id.length<=256){
   const r=await pool.query("UPDATE magical_seal.star_orders SET pilot_precheckout_id=$3 WHERE id=$1 AND telegram_id=$2 AND request_id=$4 AND product='spheres' AND pack=10 AND amount=1 AND charge_id IS NULL AND (pilot_precheckout_id IS NULL OR pilot_precheckout_id=$3) RETURNING id",[orderId,id,q.id,request]);
   ok=r.rowCount===1;
  }
  return telegram.answerPreCheckoutQuery(q.id,ok,ok?undefined:'Pilot checkout unavailable');
 }
 return {eligible,available,order,precheckout};
}
