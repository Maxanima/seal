import {authenticated} from './Magical_Seal_v93_2_2_Stars.mjs';
const payload=/^MSX:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i;
export function refundReceipt(update){
 const m=update?.message,r=m?.refunded_payment;
 if(!r)return null;
 const order=typeof r.invoice_payload==='string'?payload.exec(r.invoice_payload)?.[1]:null;
 const user=m.chat?.id;
 if(!order||m.chat?.type!=='private'||!Number.isSafeInteger(user)||user<=0||r.currency!=='XTR'||!Number.isSafeInteger(r.total_amount)||r.total_amount<=0||typeof r.telegram_payment_charge_id!=='string'||!r.telegram_payment_charge_id||r.telegram_payment_charge_id.length>512||!Number.isSafeInteger(update.update_id)||update.update_id<0)throw Error('Refund receipt requires review');
 return [order,user,r.total_amount,r.telegram_payment_charge_id,update.update_id];
}
export async function recordRefundReceipt(pool,update,header,secret){
 if(!authenticated(secret,header))throw Error('Unauthorized');
 const args=refundReceipt(update);if(!args)return null;
 // All identity checks are in the atomic write; a repeated notice preserves the first receipt.
 const r=await pool.query({text:`UPDATE magical_seal.star_orders SET refund_received_at=coalesce(refund_received_at,clock_timestamp()),refund_update_id=coalesce(refund_update_id,$5::bigint) WHERE id=$1::uuid AND telegram_id=$2::bigint AND amount=$3::integer AND charge_id=$4::text AND paid_at IS NOT NULL RETURNING id`,values:args,query_timeout:5000});
 if(r.rowCount!==1)throw Error('Refund receipt requires review');
 return {ok:true};
}
export async function paymentReview(pool){
 const r=await pool.query({text:`SELECT jsonb_build_object('as_of',now(),'paid_orders',(count(*) FILTER(WHERE paid_at IS NOT NULL))::text,'paid_stars',coalesce(sum(amount) FILTER(WHERE paid_at IS NOT NULL),0)::text,'refund_receipts',(count(*) FILTER(WHERE refund_received_at IS NOT NULL))::text,'refunded_stars',coalesce(sum(amount) FILTER(WHERE refund_received_at IS NOT NULL),0)::text,'recent_refunds',coalesce((SELECT jsonb_agg(x ORDER BY x.refund_received_at DESC,x.id) FROM (SELECT id,product,pack,amount,paid_at,refund_received_at FROM magical_seal.star_orders WHERE refund_received_at IS NOT NULL ORDER BY refund_received_at DESC,id LIMIT 50) x),'[]'::jsonb)) AS result FROM magical_seal.star_orders`,query_timeout:5000});
 if(!r.rows[0]?.result)throw Error('Payment review unavailable');return r.rows[0].result;
}
