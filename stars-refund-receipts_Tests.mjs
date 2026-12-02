import test from 'node:test';
import assert from 'node:assert/strict';
import {recordRefundReceipt,refundReceipt} from './stars-refund-receipts.mjs';
import {buildApp} from './app.mjs';
const id='12345678-1234-1234-1234-123456789abc';
const update={update_id:99,message:{chat:{id:123,type:'private'},from:{id:999,is_bot:true},refunded_payment:{invoice_payload:'MSX:'+id,currency:'XTR',total_amount:50,telegram_payment_charge_id:'charge'}}};
test('Refund receipt uses private chat identity, validates all fields',()=>{
 assert.deepEqual(refundReceipt(update),[id,123,50,'charge',99]);assert.equal(refundReceipt({}),null);
 for(const patch of [{currency:'TON'},{total_amount:0},{total_amount:1.2},{invoice_payload:'bad'},{telegram_payment_charge_id:''}])assert.throws(()=>refundReceipt({...update,message:{...update.message,refunded_payment:{...update.message.refunded_payment,...patch}}}));
 assert.throws(()=>refundReceipt({...update,update_id:-1}));assert.throws(()=>refundReceipt({...update,message:{...update.message,chat:{id:123,type:'group'}}}));
});
test('Refund receipt requires webhook authentication and exact database match',async()=>{
 const calls=[],pool={query:async q=>{calls.push(q);return {rowCount:1};}};
 await assert.rejects(recordRefundReceipt(pool,update,'wrong','secret'));assert.equal(calls.length,0);
 assert.deepEqual(await recordRefundReceipt(pool,update,'secret','secret'),{ok:true});
 assert.deepEqual(calls[0].values,[id,123,50,'charge',99]);
 assert.match(calls[0].text,/coalesce\(refund_received_at,clock_timestamp\(\)\)/);
 await assert.rejects(recordRefundReceipt({query:async()=>({rowCount:0})},update,'secret','secret'));
});
test('Authenticated refund notices persist even with checkout disabled',async()=>{
 const calls=[],app=buildApp({pool:{query:async q=>{calls.push(q);return {rowCount:1};}},botToken:'fake',origin:'https://game.example',webhookSecret:'secret',checkoutEnabled:false,log:()=>{}});
 await new Promise(r=>app.listen(0,'127.0.0.1',r));const url='http://127.0.0.1:'+app.address().port+'/stars/webhook';
 const send=secret=>fetch(url,{method:'POST',headers:{'content-type':'application/json','x-telegram-bot-api-secret-token':secret},body:JSON.stringify(update)});
 try{assert.equal((await send('wrong')).status,401);assert.equal(calls.length,0);assert.equal((await send('secret')).status,200);assert.equal(calls.length,1);}finally{await new Promise(r=>app.close(r));}
});
