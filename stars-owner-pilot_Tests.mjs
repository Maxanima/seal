import test from 'node:test';
import assert from 'node:assert/strict';
import {pilotConfig,starsPilot} from './stars-owner-pilot.mjs';
const uid='12345678-1234-1234-1234-123456789abc',orderId='12345678-1234-1234-1234-123456789abd',id='123';
test('pilot is disabled by default and requires explicit admin allowlist',()=>{
 assert.equal(pilotConfig(),null);assert.equal(pilotConfig('owner_pilot',id,new Set([id])),id);
 for(const [mode,who,admins] of [['1',id,new Set([id])],['owner_pilot','',new Set([id])],['owner_pilot',id,new Set(['456'])]])assert.throws(()=>pilotConfig(mode,who,admins));
});
test('only owner can create one-star sphere invoice; other packs rejected',async()=>{
 const calls=[];const pool={query:async(q,args)=>{calls.push([q,args]);if(q.startsWith('SELECT 1'))return {rowCount:args[0]===uid?1:0};if(q.startsWith('INSERT'))return {rowCount:1};return {rows:[{id:orderId,pack:10,amount:1,product:'spheres'}]};}};
 const invoices=[];const p=starsPilot(pool,{createInvoiceLink:async i=>{invoices.push(i);return 'https://t.me/$synthetic';}},id);
 await assert.rejects(p.order(orderId,{request:uid,pack:10}));await assert.rejects(p.order(uid,{request:uid,pack:25}));await assert.rejects(p.order(uid,{request:uid,product:'moves',pack:10}));
 assert.equal(invoices.length,0);const result=await p.order(uid,{request:uid,pack:10});assert.equal(result.orderId,orderId);assert.equal(invoices[0].currency,'XTR');assert.equal(invoices[0].prices[0].amount,1);assert.match(calls.find(x=>x[0].startsWith('INSERT'))[0],/ON CONFLICT\(player_id,request_id\) DO NOTHING/);
});
test('precheckout rejects other accounts, bad amounts and distinct second reservation',async()=>{
 let reserved;const p=starsPilot({query:async(q,args)=>{if(reserved&&reserved!==args[2])return {rowCount:0};reserved=args[2];return {rowCount:1};}},{answerPreCheckoutQuery:async(id,ok)=>ok},id);
 const update={pre_checkout_query:{id:'first',from:{id:123},currency:'XTR',total_amount:1,invoice_payload:'MSX:'+orderId}};
 assert.equal(await p.precheckout(update,'secret','secret',false),false);
 assert.equal(await p.precheckout({pre_checkout_query:{...update.pre_checkout_query,from:{id:456}}},'secret','secret',true),false);
 assert.equal(await p.precheckout({pre_checkout_query:{...update.pre_checkout_query,total_amount:50}},'secret','secret',true),false);
 await assert.rejects(p.precheckout(update,'wrong','secret',true));assert.equal(reserved,undefined);
 assert.equal(await p.precheckout(update,'secret','secret',true),true);assert.equal(await p.precheckout(update,'secret','secret',true),true);
 assert.equal(await p.precheckout({pre_checkout_query:{...update.pre_checkout_query,id:'second'}},'secret','secret',true),false);
});
