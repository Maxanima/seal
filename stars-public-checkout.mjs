import {authenticated} from './Magical_Seal_v93_2_2_Stars.mjs';
export const termsVersion='2026-12-02-v1';
const pilotRequest='00000000-0000-4000-8000-000000000001';
export function publicCheckoutConfig(mode,contact,address,approval){
 if(mode!=='public')return false;
 if(!contact?.operator||!contact?.email||typeof address!=='string'||address.trim().length<8||address.length>500||/[\x00-\x1f\x7f]/.test(address)||approval!==termsVersion)throw Error('Public checkout requires seller details and approved purchase terms');
 return true;
}
export async function publicPrecheckout(pool,telegram,update,header,secret){
 if(!authenticated(secret,header))throw Error('Unauthorized');
 const q=update?.pre_checkout_query;if(!q||!telegram?.answerPreCheckoutQuery)throw Error('Checkout unavailable');
 const match=/^MSX:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i.exec(q.invoice_payload??'');
 let ok=false;
 if(match&&q.currency==='XTR'&&Number.isSafeInteger(q.from?.id)&&q.from.id>0&&Number.isSafeInteger(q.total_amount)&&q.total_amount>0&&typeof q.id==='string'&&q.id.length>0&&q.id.length<=256){
  const r=await pool.query("UPDATE magical_seal.star_orders SET public_precheckout_id=$4 WHERE id=$1 AND telegram_id=$2 AND amount=$3 AND request_id<>$5 AND charge_id IS NULL AND purchase_terms_version=$6 AND (public_precheckout_id IS NULL OR public_precheckout_id=$4) RETURNING id",[match[1],q.from.id,q.total_amount,q.id,pilotRequest,termsVersion]);ok=r.rowCount===1;
 }
 return telegram.answerPreCheckoutQuery(q.id,ok,ok?undefined:'Order unavailable. Reopen Magical Seal or contact Support.');
}
