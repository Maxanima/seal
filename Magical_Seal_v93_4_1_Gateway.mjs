import {termsVersion} from './stars-public-checkout.mjs';
import {Rejected,isAporiaRejection} from './audit-errors.mjs';
import {createGateway as baseGateway} from './Magical_Seal_v93_4_Gateway.mjs';
import aporia from './Magical_Seal_v93_0_7_1_Aporia_Integration.cjs';
import {invoice,handleStars} from './Magical_Seal_v93_2_2_Stars.mjs';
const uuid=v=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export function createGateway({rpc,login,pool,telegram,webhookSecret,publicCheckout=false,explore=aporia.execute}){
 const base=baseGateway({rpc,login});
 return {...base,async dispatch(path,token,body={}){
 if(path==='/aporia/map'){const uid=await base.sessions.authenticate(token);if(!uuid(uid))throw Error('Unauthorized');if(!Number.isInteger(body?.x)||!Number.isInteger(body?.y)||body.x<0||body.x>31||body.y<0||body.y>31)throw new Rejected('invalid chunk');return rpc('aporia_map_neighborhood',{p_player:uid,p_x:body.x,p_y:body.y});}
 if(!['/aporia','/stars/order'].includes(path))return base.dispatch(path,token,body);
 const uid=await base.sessions.authenticate(token);
 if(!uuid(uid)||!body||typeof body!=='object'||Array.isArray(body)||!uuid(body.request))throw Error('Invalid request');
 if(path==='/aporia'){if(!pool)throw Error('APORIA unavailable');try{return await explore(pool,uid,body.request,aporia.input(body.action));}catch(e){if(isAporiaRejection(e))throw new Rejected(e.message);throw e;}}
 if(!telegram||!webhookSecret)throw Error('Checkout unavailable');
 const product=body.product??'spheres';
 if(!['spheres','moves'].includes(product)||!(product==='moves'?[5,15,30,75]:[10,25,50,100,250,500]).includes(body.pack))throw Error('Invalid pack');
 if(publicCheckout&&(body.termsVersion!==termsVersion||!Number.isSafeInteger(body.quotedAmount)||body.quotedAmount<1||body.request==='00000000-0000-4000-8000-000000000001'))throw new Rejected('Review the purchase terms and displayed price');
 const order=await rpc(product==='moves'?'create_product_order':'create_star_order',{p_player:uid,p_request:body.request,p_pack:body.pack,...(product==='moves'?{p_product:product}:{})});
 if(order.charge_id)return {orderId:order.id,paid:true};
 if(publicCheckout){if(order.amount!==body.quotedAmount)throw new Rejected('Price changed; refresh the shop');const saved=await pool.query('UPDATE magical_seal.star_orders SET purchase_terms_version=$3 WHERE id=$1 AND player_id=$2 AND charge_id IS NULL AND public_precheckout_id IS NULL AND (purchase_terms_version IS NULL OR purchase_terms_version=$3) RETURNING id',[order.id,uid,termsVersion]);if(saved.rowCount!==1)throw new Rejected('Order already submitted; contact Support if payment is missing');}
 return {orderId:order.id,invoiceUrl:await telegram.createInvoiceLink(invoice(order))};
 },async starsWebhook(update,header){
 if(!telegram||!pool||!webhookSecret)throw Error('Checkout unavailable');
 return handleStars(update,header,{secret:webhookSecret,loadOrder:async id=>(await pool.query('SELECT id,telegram_id,amount,charge_id FROM magical_seal.star_orders WHERE id=$1',[id])).rows[0],settle:(id,user,currency,amount,charge)=>rpc('settle_star_order',{p_order:id,p_telegram:user,p_currency:currency,p_amount:amount,p_charge:charge}),answer:(...args)=>telegram.answerPreCheckoutQuery(...args)});
 }};
}
