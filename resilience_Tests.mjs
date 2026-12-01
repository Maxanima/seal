import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {EventEmitter} from 'node:events';
import {httpServer,transientFailure} from './Magical_Seal_v93_4_2_Server.mjs';
import {requestGuard} from './request-guard.mjs';

test('transient database failures are separated from permanent application errors',()=>{
 for(const code of ['08006','57P01','53300','40001','40P01','57014','ECONNRESET'])assert.equal(transientFailure({code}),true,code);
 for(const code of ['42501','P0001','22023','MS_RATE_LIMIT','MS_FORBIDDEN','PZ423'])assert.equal(transientFailure({code}),false,code);
 assert.equal(transientFailure(Error('Connection terminated unexpectedly')),true);
 assert.equal(transientFailure(Error('Unauthorized')),false);
});
test('HTTP transient database error is 503 with retry guidance and no automatic retry',async()=>{
 let calls=0,code='08006';
 const server=httpServer({dispatch:async()=>{calls++;throw Object.assign(Error('private details'),{code});}},{origin:'https://local.example'});
 await new Promise(r=>server.listen(0,'127.0.0.1',r));
 try{
  const post=()=>fetch('http://127.0.0.1:'+server.address().port+'/action',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+'a'.repeat(43)},body:'{}'});
  let r=await post();assert.equal(r.status,503);assert.equal(r.headers.get('retry-after'),'3');assert.doesNotMatch(JSON.stringify(await r.json()),/private details/);assert.equal(calls,1);
  code='42501';r=await post();assert.equal(r.status,500);await r.json();
  code='P0001';r=await post();assert.equal(r.status,422);await r.json();assert.equal(calls,3);
 }finally{await new Promise(r=>server.close(r));}
});
test('short concurrency overload and longer rate limits have distinct retry advice',async()=>{
 const guard=requestGuard({maxConcurrent:1,ipLimit:1});
 const req={method:'POST',url:'/action',socket:{remoteAddress:'local'},headers:{}};
 function response(){const r=new EventEmitter();r.writeHead=(s,h)=>{r.status=s;r.headers=h};r.end=()=>r.emit('finish');return r;}
 let settle;const first=response(),task=guard(req,first,()=>new Promise(r=>settle=r));
 first.emit('close');const busy=response();guard(req,busy,()=>assert.fail('slot still active'));
 assert.equal(busy.status,429);assert.equal(busy.headers['Retry-After'],'2');
 settle();await task;const limited=response();guard(req,limited,()=>assert.fail('IP limit still active'));
 assert.equal(limited.status,429);assert.equal(limited.headers['Retry-After'],'60');
});
test('actual inline client retains original operation after 503 or lost response and prevents duplicate intent',async()=>{
 const html=readFileSync(new URL('./index.html',import.meta.url),'utf8');
 const start=html.indexOf(' async function api(path,b={},auth=token)');
 const end=html.indexOf('\n const ids=new Map()',start);
 assert.ok(start>=0&&end>start);
 const api=html.slice(start,end),read=html.split('\n').find(l=>l.startsWith(' function readPending()')),mutate=html.split('\n').find(l=>l.startsWith(' async function mutate(path,b)'));
 assert.ok(read&&mutate);
 const make=new Function('fetch','navigator','localStorage','refresh','notice','AbortController','setTimeout','clearTimeout',
  "let token='token',uid='uid',inFlight=false,stale=false,maintenanceActive=false;const maintenanceNotice='Scheduled maintenance';const showMaintenance=active=>maintenanceActive=active;const pendingKey=()=> 'pending';"+api+'\n'+read+'\n'+mutate+'\nreturn {api,mutate,readPending};');
 const map=new Map(),storage={getItem:k=>map.get(k),setItem:(k,v)=>map.set(k,v),removeItem:k=>map.delete(k)};
 const nav={onLine:true,locks:{request:async(k,cb)=>cb()}};let mode=503,refreshFails=false;const calls=[];
 const mock=async(path,o)=>{calls.push(JSON.parse(o.body));if(mode==='network')throw Error('network');return {ok:mode===200,status:mode,headers:{get:()=> '3'},json:async()=>({result:'confirmed'})};};
 const c=make(mock,nav,storage,async()=>{if(refreshFails)throw Error('refresh');},()=>{},AbortController,()=>0,()=>{});
 const body={request:'12345678-1234-4234-9234-123456789abc',action:'mine',args:{}};
 nav.onLine=false;await assert.rejects(c.mutate('/action',body),/No connection/);assert.equal(c.readPending(),null);assert.equal(calls.length,0);
 nav.onLine=true;await assert.rejects(c.mutate('/action',body),e=>e.status===503);assert.deepEqual(c.readPending().b,body);
 await assert.rejects(c.mutate('/action',{...body,request:'new'}),/Recover previous/);assert.equal(calls.length,1);
 mode='network';await assert.rejects(c.mutate('/action',body),/not confirmed/);assert.deepEqual(c.readPending().b,body);
 mode=200;refreshFails=true;await c.mutate('/action',body);assert.equal(c.readPending(),null);assert.ok(calls.every(b=>b.request===body.request));
 mode=422;await assert.rejects(c.mutate('/action',body),e=>e.status===422);assert.equal(c.readPending(),null);
 // Corrupt or malicious records are not replayed or silently overwritten.
 const count=calls.length;
 for(const invalid of ['{bad','null','[]',JSON.stringify({path:'/admin/review',b:body}),JSON.stringify({path:'/action',b:{request:'invalid'}})]){
  map.set('pending',invalid);assert.throws(()=>c.readPending(),/damaged/);await assert.rejects(c.mutate('/action',body),/damaged/);assert.equal(map.get('pending'),invalid);
 }
 map.delete('pending');assert.equal(calls.length,count);
 nav.locks=undefined;await assert.rejects(c.mutate('/action',body),/Web Locks/);assert.equal(calls.length,count);
 nav.locks={request:async(k,cb)=>cb()};storage.setItem=()=>{};await assert.rejects(c.mutate('/action',body),/No action sent/);assert.equal(calls.length,count);
 storage.getItem=()=>{throw Error('disabled')};assert.throws(()=>c.readPending(),/storage is unavailable/);await assert.rejects(c.mutate('/action',body),/storage is unavailable/);assert.equal(calls.length,count);

});
