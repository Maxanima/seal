import test from 'node:test';
import assert from 'node:assert/strict';
import {configurePaymentWebhook} from './stars-webhook-setup.mjs';
const origin='https://example.invalid',secret='test-secret',url=origin+'/stars/webhook',log=()=>{};
test('diagnoses absent webhook; repair retains queued updates and sets secret',async()=>{
 const calls=[];const t={call:async(m,b)=>{calls.push([m,b]);return m==='setWebhook'?true:{url:calls.length===1?'':url,allowed_updates:['message','pre_checkout_query']};}};
 const r=await configurePaymentWebhook(t,{origin,secret,repair:true,log});
 assert.equal(r.expectedURL,true);assert.equal(r.allowsPayment,true);assert.deepEqual(calls[1],[ 'setWebhook',{url,secret_token:secret,allowed_updates:['message','pre_checkout_query'],drop_pending_updates:false}]);
});
test('never replaces unrelated webhook and never sets webhook by default',async()=>{
 for(const current of ['https://other.invalid/webhook','']){let n=0;await configurePaymentWebhook({call:async()=>{n++;return {url:current};}},{origin,secret,repair:!!current,log});assert.equal(n,1);}
});
test('keeps existing event filters and adds payment events',async()=>{
 const calls=[];await configurePaymentWebhook({call:async(m,b)=>{calls.push([m,b]);return m==='setWebhook'?true:{url,allowed_updates:['callback_query']};}},{origin,secret,repair:true,log});assert.deepEqual(calls[1][1].allowed_updates,['callback_query','pre_checkout_query','message']);
});
