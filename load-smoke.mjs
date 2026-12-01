// Isolated localhost only; synthetic accounts in disposable database. No Telegram calls.
import assert from 'node:assert/strict';
import {randomUUID,randomBytes,createHash} from 'node:crypto';
import {performance} from 'node:perf_hooks';
import pg from 'pg';
import {buildApp} from './app.mjs';
const db=process.env.DATABASE_URL;
if(process.env.CONFIRM_DISPOSABLE_TEST!=='YES'||!db)throw Error('Disposable test confirmation required');
const u=new URL(db);
if(!['localhost','127.0.0.1','[::1]'].includes(u.hostname)||u.pathname!=='/magical_seal_test')throw Error('Local disposable DB only');
const pool=new pg.Pool({connectionString:db,max:10,connectionTimeoutMillis:5000,statement_timeout:15000});
const players=[];let app;
const hash=t=>createHash('sha256').update(t).digest('hex');
const count=1000;
try{
 for(let i=0;i<count;i++){
  const uid=randomUUID(),token=randomBytes(32).toString('base64url');
  await pool.query('SELECT magical_seal.provision_account($1,$2,$3)',[uid,String(920000000001+i),['circle','triangle','compass','star']]);
  await pool.query('SELECT magical_seal.session_issue($1,$2,$3)',[uid,hash(token),3600]);
  if(i<10)await pool.query('SELECT magical_seal.inventory_action($1,$2,$3,$4)',[uid,randomUUID(),'open_case',JSON.stringify({item:'figure_case'})]);
  players.push({uid,token});
 }
 app=buildApp({pool,botToken:'LOCAL_ONLY',origin:'https://local.example',guardOptions:{ipLimit:12000},log:e=>console.error('load diagnostic',e)});
 await new Promise(r=>app.listen(0,'127.0.0.1',r));
 const url='http://127.0.0.1:'+app.address().port;
 async function post(player,path,body={}){
  const begin=performance.now();
  const r=await fetch(url+path,{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+player.token},body:JSON.stringify(body),signal:AbortSignal.timeout(20000)});
  return {status:r.status,ms:performance.now()-begin,body:await r.json()};
 }
 function report(label,rows){
  const ms=rows.map(r=>r.ms).sort((a,b)=>a-b),counts={};
  for(const r of rows)counts[r.status]=(counts[r.status]||0)+1;
  const accepted=rows.filter(r=>r.status===200).map(r=>r.ms).sort((a,b)=>a-b);
  const percentile=(a,p)=>a.length?Math.round(a[Math.ceil(a.length*p)-1]):null;
  console.log('LOAD '+JSON.stringify({label,requests:rows.length,status:counts,p50_ms:percentile(ms,.5),p95_ms:percentile(ms,.95),max_ms:Math.round(ms.at(-1)),success_p95_ms:percentile(accepted,.95),rejected_429:counts[429]||0}));
  assert.ok(rows.every(r=>[200,429].includes(r.status)),label+' unexpected HTTP failure');
 }
 // Artificial shared loopback IP cap relaxed only for benchmark; real production cap remains 600/min.
 console.log('LOAD CONFIG: 1000 synthetic players, local loopback IP cap 12000/min, normal concurrency cap 24');
 for(const n of [10,25,100,500,1000]){
  const rows=await Promise.all(players.slice(0,n).map(p=>post(p,'/snapshot',{snapshot_protocol:1,snapshot_scope:'main',known:{}})));
  report('simultaneous snapshots '+n,rows);
  assert.ok(rows.some(r=>r.status===200));if(n===10)assert.ok(rows.every(r=>r.status===200));
 }
 const steady=[];const steadyStart=performance.now();
 for(let i=0;i<count;i+=10)steady.push(...await Promise.all(players.slice(i,i+10).map(p=>post(p,'/snapshot',{snapshot_protocol:1,snapshot_scope:'main',known:{}}))));
 report('1000 players, batches of 10',steady);console.log('LOAD STEADY '+JSON.stringify({requests:steady.length,elapsed_ms:Math.round(performance.now()-steadyStart),requests_per_second:Math.round(steady.length*1000/(performance.now()-steadyStart))}));assert.ok(steady.every(r=>r.status===200));
 // Realistic mixed reads; bounded groups of ten, no production service or account.
 const mixed=[];const mixedStart=performance.now();
 for(let i=0;i<count;i+=10) mixed.push(...await Promise.all(players.slice(i,i+10).map((p,j)=>{
  const kind=(i+j)%3;
  return kind===0?post(p,'/snapshot',{snapshot_protocol:1,snapshot_scope:'main',known:{}}):post(p,kind===1?'/announcements':'/support/counts',{});
 })));
 report('1000 mixed reads, batches of 10',mixed);
 assert.ok(mixed.every(r=>r.status===200),'Mixed reads must succeed after burst');
 assert.ok(mixed.every((r,i)=>i%3===0|| (i%3===1?Array.isArray(r.body.items):Number.isInteger(r.body.unread))));
 console.log('LOAD MIXED '+JSON.stringify({requests:mixed.length,elapsed_ms:Math.round(performance.now()-mixedStart)}));
 const [burst,ready]=await Promise.all([Promise.all(players.slice(0,100).map(p=>post(p,'/snapshot',{snapshot_protocol:1,snapshot_scope:'main',known:{}}))),fetch(url+'/ready',{signal:AbortSignal.timeout(10000)})]);
 report('100 snapshots plus readiness probe',burst);assert.equal(ready.status,200);assert.equal((await ready.json()).ok,true);
 const recovery=await Promise.all(players.slice(0,10).map(p=>post(p,'/snapshot',{snapshot_protocol:1,snapshot_scope:'main',known:{}})));
 report('recovery after burst',recovery);assert.ok(recovery.every(r=>r.status===200));
 const requests=players.slice(0,10).map(p=>({p,body:{request:randomUUID(),action:'generate',args:{}}}));
 const first=await Promise.all(requests.map(x=>post(x.p,'/action',x.body)));
 report('10 simultaneous generations',first);assert.ok(first.every(r=>r.status===200&&r.body.figures.length===4));
 const again=await Promise.all(requests.map(x=>post(x.p,'/action',x.body)));
 assert.ok(again.every((r,i)=>r.status===200&&JSON.stringify(r.body)===JSON.stringify(first[i].body)));
 console.log('LOAD PASS: bounded overload, 1000 batched players, generation replay; disposable database only');
}finally{if(app?.listening)await new Promise(r=>app.close(r));await pool.end();}
