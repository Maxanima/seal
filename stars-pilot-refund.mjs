import {refundReviewed} from './stars-operator.mjs';
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export async function refundPilot(pool,telegram,{orderId,ownerId,admins,log=console.log}){
 if(!uuid.test(orderId||'')||!admins.has(ownerId))throw Error('Explicit owner/order required');
 const r=await pool.query("SELECT id,telegram_id,product,pack,amount,charge_id,paid_at,refund_received_at,pilot_refund_intent_at FROM magical_seal.star_orders WHERE id=$1 AND telegram_id=$2 AND request_id='00000000-0000-4000-8000-000000000001' AND product='spheres' AND pack=10 AND amount=1 AND paid_at IS NOT NULL",[orderId,ownerId]);
 const o=r.rows[0];if(!o)throw Error('Paid pilot order not found');
 if(o.refund_received_at){log({event:'pilot_refund',status:'receipt_recorded'});return;}
 if(o.pilot_refund_intent_at){log({event:'pilot_refund',status:'intent_exists_no_retry'});return;}
 const result=await refundReviewed(o,{confirm:orderId,call:(method,body)=>telegram.call(method,body),record:async(status)=>{
  if(status==='intent'){
   const claim=await pool.query('UPDATE magical_seal.star_orders SET pilot_refund_intent_at=clock_timestamp() WHERE id=$1 AND telegram_id=$2 AND charge_id=$3 AND pilot_refund_intent_at IS NULL AND refund_received_at IS NULL RETURNING id',[orderId,ownerId,o.charge_id]);
   if(claim.rowCount!==1)throw Error('Refund already claimed');
  }
  log({event:'pilot_refund_audit',status});
 }});
 log({event:'pilot_refund',status:result.status,submitted:result.submitted});
 return result;
}
