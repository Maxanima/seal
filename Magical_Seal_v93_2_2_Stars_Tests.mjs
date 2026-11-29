import {test} from 'node:test';import assert from 'node:assert/strict';import {invoice,handleStars} from './Magical_Seal_v93_2_2_Stars.mjs';
const o={id:'12345678-1234-1234-1234-123456789abc',telegram_id:'123',amount:50,pack:10};const p={invoice_payload:'MSX:'+o.id,currency:'XTR',total_amount:50,telegram_payment_charge_id:'charge'};const deps={secret:'secret',loadOrder:async()=>o,settle:async(...a)=>a,answer:async(id,ok)=>ok};const pay=(x=p,user=123)=>({message:{from:{id:user},successful_payment:x}});
test('invoice',()=>assert.equal(invoice(o).currency,'XTR'));
test('valid payment',async()=>assert.deepEqual(await handleStars(pay(),'secret',deps),[o.id,123,'XTR',50,'charge']));
for(const [name,x,user] of [['amount',{...p,total_amount:1},123],['currency',{...p,currency:'TON'},123],['user',p,124],['payload',{...p,invoice_payload:'bad'},123]])test(name,async()=>assert.rejects(handleStars(pay(x,user),'secret',deps)));
test('webhook secret',async()=>assert.rejects(handleStars(pay(),'wrong',deps)));
test('precheckout',async()=>assert.equal(await handleStars({pre_checkout_query:{...p,id:'q',from:{id:123}}},'secret',deps),true));
test('paid order precheckout rejected',async()=>assert.equal(await handleStars({pre_checkout_query:{...p,id:'q',from:{id:123}}},'secret',{...deps,loadOrder:async()=>({...o,charge_id:'charge'})}),false));
