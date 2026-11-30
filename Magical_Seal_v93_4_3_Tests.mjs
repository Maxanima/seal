import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHmac,createHash} from 'node:crypto';
import {atomicLogin} from './Magical_Seal_v93_4_3_Database.mjs';
const botToken='test-secret';
function proof(id=123){const p=new URLSearchParams({auth_date:String(Math.floor(Date.now()/1000)),user:JSON.stringify({id})});const s=[...p].sort().map(([k,v])=>`${k}=${v}`).join('\n');p.set('hash',createHmac('sha256',createHmac('sha256','WebAppData').update(botToken).digest()).update(s).digest('hex'));return p.toString();}
test('single atomic RPC and hashed session',async()=>{let calls=0,args;const login=atomicLogin({botToken,rpc:async(n,a)=>{calls++;assert.equal(n,'exchange_telegram_login');args=a;return {player_id:'test'};}});const r=await login({initData:proof(),shapes:['circle','star','ring','tri'],telegramId:999});assert.equal(calls,1);assert.equal(args.p_telegram,'123');assert.equal(args.p_hash,createHash('sha256').update(r.session.token).digest('hex'));assert.equal(r.session.expires_in,86400);});
test('invalid signature never reaches database',async()=>{const login=atomicLogin({botToken,rpc:async()=>assert.fail()});await assert.rejects(login({initData:proof().replace('123','456')}));});
test('database failure does not issue token',async()=>{const login=atomicLogin({botToken,rpc:async()=>{throw Error('rollback');}});await assert.rejects(login({initData:proof()}),/rollback/);});
test('returning player can omit starter shapes',async()=>{const login=atomicLogin({botToken,rpc:async(n,a)=>{assert.equal(a.p_shapes,null);return {created:false};}});assert.equal((await login({initData:proof()})).account.created,false);});

test('open beta: new signed account selects starters then registers; returning account resumes its own profile',async()=>{
 const accounts=new Map();const shapes=['circle','star','ring','tri'];let writes=0;
 const login=atomicLogin({botToken,allowedTelegramIds:null,accountExists:async id=>accounts.has(id),rpc:async(n,a)=>{
  assert.equal(n,'exchange_telegram_login');writes++;
  if(accounts.has(a.p_telegram))return {player_id:accounts.get(a.p_telegram),created:false};
  assert.deepEqual(a.p_shapes,shapes);const id='player-'+a.p_telegram;accounts.set(a.p_telegram,id);return {player_id:id,created:true};
 }});
 for(const id of [123,456]){const data=proof(id);assert.deepEqual(await login({initData:data}),{onboarding_required:true});const r=await login({initData:data,shapes});assert.equal(r.account.player_id,'player-'+id);assert.equal(r.account.created,true);}
 assert.equal(writes,2);const r=await login({initData:proof(456)});assert.equal(r.account.player_id,'player-456');assert.equal(r.account.created,false);
});
test('closed mode still rejects unapproved valid Telegram account',async()=>{const login=atomicLogin({botToken,allowedTelegramIds:new Set(['123']),rpc:async()=>assert.fail()});await assert.rejects(login({initData:proof(456)}),/Unauthorized/);});
