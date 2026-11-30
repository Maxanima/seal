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
const count=100;
try{
 for(let i=0;i<count;i++){
  const uid=randomUUID(),token=randomBytes(32).toString('base64url');
  await pool.query('SELECT magical_seal.provision_account($1,$2,$3)',[uid,String(920000000001+i),['circle','triangle','compass','star']]);
  await pool.query('SELECT magical_seal.session_issue($1,$2,$3)',[uid,hash(token),3600]);
  if(i<10)await pool.query('SELECT magical_seal.inventory_action($1,$2,$3,$4)',[uid,randomUUID(),'open_case',JSON.stringify({item:'figure_case'})]);
  players.push({uid,token});
 }
 app=buildApp({pool,botToken:'LOCAL_ONLY',origin:'https://local.example',log:e=>console.error('load diagnostic',e)});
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
  console.log('LOAD '+JSON.stringify({label,requests:rows.length,status:counts,p50_ms:Math.round(ms[Math.ceil(ms.length*.5)-1]),p95_ms:Math.round(ms[Math.ceil(ms.length*.95)-1]),max_ms:Math.round(ms.at(-1))}));
  assert.ok(rows.every(r=>[200,429].includes(r.status)),label+' unexpected HTTP failure');
 }
 for(const n of [10,25,100]){
  const rows=await Promise.all(players.slice(0,n).map(p=>post(p,'/snapshot',{snapshot_scope:'main'})));
  report('simultaneous snapshots '+n,rows);
  assert.ok(rows.some(r=>r.status===200));if(n===10)assert.ok(rows.every(r=>r.status===200));
 }
 const steady=[];
 for(let i=0;i<count;i+=10)steady.push(...await Promise.all(players.slice(i,i+10).map(p=>post(p,'/snapshot',{snapshot_scope:'main'}))));
 report('100 players, batches of 10',steady);assert.ok(steady.every(r=>r.status===200));
 const requests=players.slice(0,10).map(p=>({p,body:{request:randomUUID(),action:'generate',args:{}}}));
 const first=await Promise.all(requests.map(x=>post(x.p,'/action',x.body)));
 report('10 simultaneous generations',first);assert.ok(first.every(r=>r.status===200&&r.body.figures.length===4));
 const again=await Promise.all(requests.map(x=>post(x.p,'/action',x.body)));
 assert.ok(again.every((r,i)=>r.status===200&&JSON.stringify(r.body)===JSON.stringify(first[i].body)));
 console.log('LOAD PASS: bounded overload, 100 batched players, generation replay; disposable database only');
}finally{if(app?.listening)await new Promise(r=>app.close(r));await pool.end();}
