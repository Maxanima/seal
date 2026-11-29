import {test} from 'node:test';import assert from 'node:assert/strict';import {createGateway} from './Magical_Seal_v93_4_1_Gateway.mjs';
const uid='12345678-1234-1234-1234-123456789abc',token='a'.repeat(43);
function setup(){const calls=[];const g=createGateway({rpc:async(n,a)=>{calls.push([n,a]);return n==='session_lookup'?uid:n==='create_star_order'?{id:uid,pack:10,amount:20}:a},pool:{query:async()=>({rows:[{id:uid,telegram_id:123,amount:20}]})},telegram:{createInvoiceLink:async()=> 'invoice',answerPreCheckoutQuery:async(...a)=>a},webhookSecret:'secret',explore:async(...a)=>a.slice(1)});return {g,calls};}
test('APORIA ignores forged player and reward',async()=>{const {g}=setup();assert.deepEqual(await g.dispatch('/aporia',token,{request:uid,player:'fake',action:{type:'move',direction:2,reward:999}}),[uid,uid,{type:'move',direction:2}]);});
test('invalid move rejected',async()=>{await assert.rejects(setup().g.dispatch('/aporia',token,{request:uid,action:{type:'move',direction:9}}));});
test('Stars order server price',async()=>{const {g,calls}=setup();assert.equal((await g.dispatch('/stars/order',token,{request:uid,pack:10,amount:1})).invoiceUrl,'invoice');assert.deepEqual(calls.at(-1)[1],{p_player:uid,p_request:uid,p_pack:10});});
test('invalid pack',async()=>{await assert.rejects(setup().g.dispatch('/stars/order',token,{request:uid,pack:999}));});
test('webhook rejects invalid secret',async()=>{await assert.rejects(setup().g.starsWebhook({},'bad'));});
test('payment settles verified fields',async()=>{const {g,calls}=setup();await g.starsWebhook({message:{from:{id:123},successful_payment:{invoice_payload:'MSX:'+uid,currency:'XTR',total_amount:20,telegram_payment_charge_id:'charge'}}},'secret');assert.equal(calls.at(-1)[0],'settle_star_order');});
