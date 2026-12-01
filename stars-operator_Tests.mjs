import test from 'node:test';
import assert from 'node:assert/strict';
import {reconcile,refundReviewed,botCall} from './stars-operator.mjs';
const order={id:'12345678-1234-1234-1234-123456789abc',telegram_id:'123',product:'spheres',pack:10,amount:20,charge_id:'synthetic',paid_at:'2026-12-01T00:00:00Z'};
const source={type:'user',user:{id:123},transaction_type:'invoice_payment',invoice_payload:'MSX:'+order.id};
const incoming={id:order.charge_id,amount:20,source};
const outgoing={id:order.charge_id,amount:20,receiver:{type:'user',user:{id:123}}};
const history=(...transactions)=>async()=>({transactions});
test('Stars history matches invoice, owner and amount; refund is recognized',async()=>{
 assert.equal(await reconcile(order,history(incoming)),'paid');
 assert.equal(await reconcile(order,history(incoming,outgoing)),'refunded');
 assert.equal(await reconcile(order,history({...incoming,amount:21})),'review');
 assert.equal(await reconcile(order,history({...incoming,source:{...source,user:{id:456}}})),'review');
 assert.equal(await reconcile(order,history({...incoming,source:{...source,invoice_payload:'wrong'}})),'review');
 assert.equal(await reconcile(order,history()),'not_found');
 assert.equal(await reconcile(order,history(...Array.from({length:100},(_,i)=>({id:'other'+i}))),1),'history_incomplete');
});
test('Refund requires approval and exclusive record before financial call',async()=>{
 const sequence=[];
 const call=async(method,args)=>{sequence.push(method);if(method==='getStarTransactions')return {transactions:[incoming]};assert.deepEqual(args,{user_id:123,telegram_payment_charge_id:'synthetic'});return true;};
 const record=async status=>sequence.push(status);
 await assert.rejects(refundReviewed(order,{call,record,confirm:'wrong'}));
 assert.deepEqual(sequence,[]);
 assert.deepEqual(await refundReviewed(order,{call,record,confirm:order.id}),{status:'refund_confirmed',submitted:true});
 assert.deepEqual(sequence,['getStarTransactions','intent','refundStarPayment','confirmed']);
});
test('No second refund for refunded or uncertain history or existing intent',async()=>{
 for(const tx of [[incoming,outgoing],[]]){
  const result=await refundReviewed(order,{call:async m=>{assert.equal(m,'getStarTransactions');return {transactions:tx}},record:()=>assert.fail(),confirm:order.id});
  assert.equal(result.submitted,false);
 }
 await assert.rejects(refundReviewed(order,{call:async m=>{assert.equal(m,'getStarTransactions');return {transactions:[incoming]}},record:async()=>{throw Error('already exists')},confirm:order.id}));
});
test('Uncertain remote refund is not retried',async()=>{
 const calls=[],audit=[];
 const result=await refundReviewed(order,{call:async m=>{calls.push(m);if(m==='getStarTransactions')return {transactions:[incoming]};throw Error('timeout')},record:async s=>audit.push(s),confirm:order.id});
 assert.equal(result.status,'manual_reconciliation_required');assert.deepEqual(calls,['getStarTransactions','refundStarPayment']);assert.deepEqual(audit,['intent','unconfirmed']);
});
test('Existing bot API is allowlisted and redirects blocked',async()=>{
 const urls=[];const call=botCall('123456:abcdefghijklmnopqrstuvwxyz',async(url,opts)=>{urls.push(url);assert.equal(opts.redirect,'error');return {ok:true,json:async()=>({ok:true,result:true})}});
 await call('getMe');await assert.rejects(()=>call('sendInvoice'));assert.equal(urls.length,1);assert.match(urls[0],/\/getMe$/);
});
