import test from 'node:test';
import assert from 'node:assert/strict';
import {refundPilot} from './stars-pilot-refund.mjs';
const id='12345678-1234-1234-1234-123456789abc',owner='123';
const order={id,telegram_id:owner,product:'spheres',pack:10,amount:1,paid_at:new Date(),charge_id:'synthetic-charge'};
test('pilot refund claims durable intent before remote refund, never repeats',async()=>{
 let claimed=false,refunds=0;
 const pool={query:async(q)=>q.startsWith('SELECT')?{rows:[{...order,pilot_refund_intent_at:claimed?new Date():null}]}:(claimed?{rowCount:0}:(claimed=true,{rowCount:1}))};
 const telegram={call:async(m,b)=>{if(m==='getStarTransactions')return {transactions:[{id:order.charge_id,amount:1,source:{type:'user',user:{id:123},transaction_type:'invoice_payment',invoice_payload:'MSX:'+id}}]};assert.equal(m,'refundStarPayment');assert.equal(claimed,true);assert.equal(b.user_id,123);refunds++;return true;}};
 const options={orderId:id,ownerId:owner,admins:new Set([owner]),log:()=>{}};
 await assert.rejects(refundPilot(pool,telegram,{...options,ownerId:'456'}));
 assert.equal((await refundPilot(pool,telegram,options)).status,'refund_confirmed');
 await refundPilot(pool,telegram,options);assert.equal(refunds,1);
});
test('no refund when history cannot match',async()=>{
 const pool={query:async q=>{assert.match(q,/^SELECT/);return {rows:[order]};}};
 const result=await refundPilot(pool,{call:async m=>{assert.equal(m,'getStarTransactions');return {transactions:[]};}},{orderId:id,ownerId:owner,admins:new Set([owner]),log:()=>{}});
 assert.equal(result.status,'not_found');assert.equal(result.submitted,false);
});
