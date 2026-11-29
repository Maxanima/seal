import {timingSafeEqual} from 'node:crypto';
const payload = /^MSX:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i;
export function invoice(o){if(!Number.isSafeInteger(o.amount)||o.amount<1||!payload.test('MSX:'+o.id))throw Error('invalid order');const label=o.product==='moves'?'APORIA moves':'Spheres';return {title:`${o.pack} ${label}`,description:o.product==='moves'?'Magical Seal exploration moves':'Magical Seal currency',payload:'MSX:'+o.id,provider_token:'',currency:'XTR',prices:[{label,amount:o.amount}]};}
export function authenticated(secret,header){if(typeof secret!=='string'||!secret||typeof header!=='string')return false;const a=Buffer.from(secret),b=Buffer.from(header);return a.length===b.length&&timingSafeEqual(a,b);}
export async function handleStars(update,header,{secret,loadOrder,settle,answer}){
 if(!authenticated(secret,header))throw Error('unauthorized');
 const q=update.pre_checkout_query,p=update.message?.successful_payment;
 if(!q&&!p)return null;
 const x=q??p, id=payload.exec(x.invoice_payload)?.[1], user=q?.from?.id??update.message?.from?.id;
 const o=id?await loadOrder(id):null;
 const valid=!!o&&Number.isSafeInteger(user)&&String(user)===String(o.telegram_id)&&x.currency==='XTR'&&Number.isSafeInteger(x.total_amount)&&x.total_amount===o.amount;
 if(q){const ok=valid&&!o.charge_id;return answer(q.id,ok,ok?undefined:'Order unavailable');}
 if(!valid||typeof p.telegram_payment_charge_id!=='string'||!p.telegram_payment_charge_id)throw Error('payment requires review');
 return settle(id,user,'XTR',p.total_amount,p.telegram_payment_charge_id);
}
