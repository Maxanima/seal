import test from 'node:test';
import assert from 'node:assert/strict';
import {publicCheckoutConfig,publicPrecheckout,termsVersion} from './stars-public-checkout.mjs';
test('public mode requires seller contact and exact owner-approved terms version',()=>{
 const contact={operator:'Test Seller',email:'test@example.invalid'};
 assert.equal(publicCheckoutConfig('0',null),false);
 assert.throws(()=>publicCheckoutConfig('public',contact,'',termsVersion));
 assert.throws(()=>publicCheckoutConfig('public',contact,'1 Test Road, Test City',''));
 assert.equal(publicCheckoutConfig('public',contact,'1 Test Road, Test City',termsVersion),true);
});
test('public checkout reserves exact authenticated price and declines another query for same order',async()=>{
 let reservation;const calls=[];
 const pool={query:async(sql,args)=>{calls.push(args);assert.match(sql,/charge_id IS NULL/);assert.match(sql,/request_id<>/);assert.match(sql,/purchase_terms_version/);if(reservation&&reservation!==args[3])return {rowCount:0};reservation=args[3];return {rowCount:1};}};
 const telegram={answerPreCheckoutQuery:async(id,ok)=>ok};
 const q={id:'first',from:{id:123},currency:'XTR',total_amount:50,invoice_payload:'MSX:12345678-1234-1234-1234-123456789abc'};
 await assert.rejects(publicPrecheckout(pool,telegram,{pre_checkout_query:q},'wrong','secret'));
 assert.equal(await publicPrecheckout(pool,telegram,{pre_checkout_query:{...q,currency:'USD'}},'secret','secret'),false);
 assert.equal(calls.length,0);
 assert.equal(await publicPrecheckout(pool,telegram,{pre_checkout_query:q},'secret','secret'),true);
 assert.equal(calls[0][2],50);assert.equal(calls[0][5],termsVersion);
 assert.equal(await publicPrecheckout(pool,telegram,{pre_checkout_query:q},'secret','secret'),true);
 assert.equal(await publicPrecheckout(pool,telegram,{pre_checkout_query:{...q,id:'another'}},'secret','secret'),false);
});
