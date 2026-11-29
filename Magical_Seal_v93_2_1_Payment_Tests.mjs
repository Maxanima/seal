import {test} from 'node:test';
import assert from 'node:assert/strict';
import {verifyPayment} from './Magical_Seal_v93_2_1_Payment_Verifier.mjs';
const id='12345678-1234-1234-1234-123456789abc', h='a'.repeat(64), a='0:'+'b'.repeat(64);
const now=Date.now(), iso=x=>new Date(x).toISOString();
const order={id,network:'mainnet',recipient:a,amount_nano:'1000000000',created_at:iso(now-60000),expires_at:iso(now+60000)};
const tx={finalized:true,success:true,internal:true,bounced:false,network:'mainnet',hash:h,recipient:a,comment:`MS:${id}`,amountNano:'1000000000',timestamp:iso(now-1000)};
function run(patch={},op={}) {return verifyPayment({orderId:id,txHash:h,merchantAddress:a,loadOrder:async()=>({...order,...op}),readFinalizedTransaction:async()=>({...tx,...patch}),settle:async x=>x});}
test('valid payment',async()=>assert.equal((await run()).p_order,id));
for(const [name,patch] of Object.entries({comment:{comment:'wrong'},amount:{amountNano:'1'},network:{network:'testnet'},finality:{finalized:false},failure:{success:false},bounce:{bounced:true},recipient:{recipient:'0:'+'c'.repeat(64)},expired:{timestamp:iso(now+120000)},early:{timestamp:iso(now-120000)},hash:{hash:'c'.repeat(64)}})) test(name,async()=>assert.rejects(run(patch)));
test('testnet order',async()=>assert.rejects(run({},{network:'testnet'})));
