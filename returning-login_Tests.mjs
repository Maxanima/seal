import test from 'node:test';
import assert from 'node:assert/strict';
import {createHmac} from 'node:crypto';
import {atomicLogin} from './Magical_Seal_v93_4_3_Database.mjs';
const bot='synthetic:token';
function proof(id=123){const fields={auth_date:String(Math.floor(Date.now()/1000)),query_id:'test',user:JSON.stringify({id})};const data=Object.entries(fields).sort().map(([k,v])=>k+'='+v).join('\n');return new URLSearchParams({...fields,hash:createHmac('sha256',createHmac('sha256','WebAppData').update(bot).digest()).update(data).digest('hex')}).toString();}
test('automatic login never creates new players or consumes their proof',async()=>{let calls=0;const login=atomicLogin({botToken:bot,accountExists:async()=>false,rpc:async()=>{calls++;}});assert.deepEqual(await login({initData:proof(),existingOnly:true,shapes:['circle','star','triangle','square']}),{onboarding_required:true});assert.equal(calls,0);});
test('returning player logs in with fresh signed Telegram proof and no starter changes',async()=>{let args;const login=atomicLogin({botToken:bot,accountExists:async id=>id==='123',rpc:async(name,a)=>{args=a;return {player_id:'existing'};}});const result=await login({initData:proof(),existingOnly:true,shapes:['circle']});assert.equal(result.account.player_id,'existing');assert.equal(args.p_shapes,null);assert.equal(args.p_telegram,'123');assert.equal(result.session.token.length,43);await assert.rejects(login({initData:proof().replace('test','tampered'),existingOnly:true}));});
