// Actual HTTP + PostgreSQL acceptance test. Only run against a fresh disposable LOCAL database.
// Uses synthetic Telegram identities signed with a fake bot token; no Telegram calls or real payments.
import assert from 'node:assert/strict';
import {randomUUID,createHmac} from 'node:crypto';
import {buildApp} from './app.mjs';
import {loginCleanup} from './account-security.mjs';
import world from './Magical_Seal_v93_0_5_2_World_Engine.cjs';
import exploration from './Magical_Seal_v93_0_5_3_Secure_Exploration.cjs';
const {MIGRATION_DATABASE_URL,DATABASE_URL,CONFIRM_DISPOSABLE_TEST}=process.env;
function local(s){const u=new URL(s);return ['localhost','127.0.0.1','[::1]'].includes(u.hostname)&&u.pathname==='/magical_seal_test';}
if(CONFIRM_DISPOSABLE_TEST!=='YES'||!MIGRATION_DATABASE_URL||!DATABASE_URL||!local(MIGRATION_DATABASE_URL)||!local(DATABASE_URL))throw Error('Local disposable database magical_seal_test only; set CONFIRM_DISPOSABLE_TEST=YES');
const {default:pg}=await import('pg');
const admin=new pg.Pool({connectionString:MIGRATION_DATABASE_URL,max:2,connectionTimeoutMillis:5000,statement_timeout:15000});
const pool=new pg.Pool({connectionString:DATABASE_URL,max:8,connectionTimeoutMillis:5000,statement_timeout:15000});
const token='123456:LOCAL_FAKE_BOT_TOKEN'; const ids=['910000000001','910000000002','910000000003'];
const shapes=['circle','triangle','compass','star'];
let server;
function proof(id){const p=new URLSearchParams({auth_date:String(Math.floor(Date.now()/1000)),query_id:randomUUID(),user:JSON.stringify({id:Number(id)})});const check=[...p].sort(([a],[b])=>a<b?-1:a>b?1:0).map(([k,v])=>`${k}=${v}`).join('\n');p.set('hash',createHmac('sha256',createHmac('sha256','WebAppData').update(token).digest()).update(check).digest('hex'));return p.toString();}
const check=msg=>console.log('PASS '+msg);
try{
 assert.equal((await admin.query('SELECT count(*)::int AS n FROM magical_seal.players')).rows[0].n,0,'Database must be fresh; test fixtures are retained');
 const role=(await pool.query("SELECT current_user AS name, (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) AS super, (SELECT rolbypassrls FROM pg_roles WHERE rolname=current_user) AS bypass, pg_has_role(current_user,'service_role','USAGE') AS service")).rows[0];assert.equal(role.name,'ms_runtime');assert.equal(role.super,false);assert.equal(role.bypass,true);assert.equal(role.service,true);
 for(const r of ['anon','authenticated']){const c=await admin.connect();try{await c.query('BEGIN');await c.query('SET LOCAL ROLE '+r);await assert.rejects(c.query('SELECT * FROM magical_seal.players LIMIT 1'),e=>e.code==='42501');}finally{await c.query('ROLLBACK');c.release();}}check('actual anon/authenticated access denied; runtime is not superuser');
 server=buildApp({pool,botToken:token,origin:'https://local.example',webhookSecret:'local_test_only',allowedTelegramIds:new Set(ids),adminTelegramIds:new Set([ids[0]]),checkoutEnabled:false,log:e=>console.error('HTTP diagnostic',e),telegram:{answerPreCheckoutQuery:async()=>{throw Error('Unexpected Telegram call')}}});
 await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',resolve)});
 const url='http://127.0.0.1:'+server.address().port;
 async function post(path,body={},session){const r=await fetch(url+path,{method:'POST',headers:{'content-type':'application/json',...(session?{authorization:'Bearer '+session}:{})},body:JSON.stringify(body),signal:AbortSignal.timeout(20000)});return {status:r.status,body:await r.json()};}
 async function ok(path,body,session){const r=await post(path,body,session);assert.equal(r.status,200,`${path}: ${JSON.stringify(r.body)}`);return r.body;}
 const act=(s,action,request=randomUUID(),args={})=>ok('/action',{action,request,args},s);
 const snap=s=>ok('/snapshot',{},s);
 const market=(s,kind,id,price,request=randomUUID())=>post('/market',{op:'action',kind,id,price,request},s);
 assert.equal((await fetch(url)).status,200);assert.equal((await post('/snapshot')).status,401);assert.equal((await post('/login',{initData:proof('910000000004'),shapes})).status,401);
 const logins=[];for(const id of ids){const initData=proof(id);const l=await ok('/login',{initData,shapes});assert.equal(l.account.created,true);assert.notEqual((await post('/login',{initData,shapes})).status,200);logins.push(l);}
 const [seller,buyer,other]=logins.map(l=>l.account.player_id);const [s,b,c]=logins.map(l=>l.session.token);
 const again=await ok('/login',{initData:proof(ids[0]),shapes:['ring','diamond','tri','pentagon']});assert.equal(again.account.player_id,seller);assert.equal(again.account.created,false);
 // Session management: authenticate by bearer only, never trust player_id in body.
 assert.equal((await post('/account/sessions')).status,401);
 assert.deepEqual(await ok('/account/sessions',{player_id:buyer},s),{active:2,other:1});
 assert.deepEqual(await ok('/account/revoke-others',{player_id:buyer,token:b},s),{revoked:1});
 assert.equal((await post('/snapshot',{},again.session.token)).status,401);
 assert.deepEqual(await ok('/account/sessions',{},s),{active:1,other:0});
 assert.deepEqual(await ok('/account/sessions',{},b),{active:1,other:0});
 assert.deepEqual(await ok('/account/revoke-others',{},s),{revoked:0});
 const expiredHash='e'.repeat(64),expiredProof='f'.repeat(64),validProof='d'.repeat(64);
 await admin.query("INSERT INTO magical_seal.sessions(token_hash,player_id,expires_at) VALUES($1,$2,now()-interval '1 hour')",[expiredHash,seller]);
 await admin.query("INSERT INTO magical_seal.telegram_login_proofs(proof,expires_at) VALUES($1,now()-interval '1 hour'),($2,now()+interval '4 minutes')",[expiredProof,validProof]);
 const clean=loginCleanup(pool);assert.equal(await clean(),true);assert.equal(await clean(),false);
 const cleaned=(await admin.query("SELECT EXISTS(SELECT 1 FROM magical_seal.sessions WHERE token_hash=$1) AS expired_session, EXISTS(SELECT 1 FROM magical_seal.telegram_login_proofs WHERE proof=$2) AS expired_proof, EXISTS(SELECT 1 FROM magical_seal.telegram_login_proofs WHERE proof=$3) AS valid_proof",[expiredHash,expiredProof,validProof])).rows[0];
 assert.deepEqual(cleaned,{expired_session:false,expired_proof:false,valid_proof:true});
 assert.deepEqual(await ok('/account/sessions',{},s),{active:1,other:0});assert.deepEqual(await ok('/account/sessions',{},c),{active:1,other:0});
 check('session isolation, selective revocation, expired proof/session cleanup; active sessions retained');
 const initial=await snap(s);assert.equal(initial.spheres,'100');assert.equal(initial.figures.length,4);check('signed registration, replay rejection, allowlist, account recovery');
 assert.equal((await post('/action',{request:randomUUID(),action:'generate',args:{}},s)).status,422);await act(s,'open_case',randomUUID(),{item:'figure_case'});assert.equal((await snap(s)).figures.length,5);const gen=randomUUID();const gr=await act(s,'generate',gen);assert.equal(gr.figures.length,4);assert.deepEqual(await act(s,'generate',gen),gr);assert.equal((await snap(s)).spheres,'99');check('generation and exactly-once sphere debit');
 const mine=randomUUID();const beforeSnap=await snap(s);const before=BigInt(beforeSnap.seal_units);const casesBefore=BigInt(beforeSnap.inventory?.figure_case??0);const mr=await act(s,'mine',mine);assert.deepEqual(await act(s,'mine',mine),mr);const afterMine=await snap(s);assert.equal(BigInt(afterMine.seal_units)-before,1000000000n);assert.equal(BigInt(afterMine.inventory?.figure_case??0),casesBefore);assert.equal((await post('/action',{action:'mine',request:randomUUID(),args:{}},s)).status,422);check('mining and cooldown, exactly-once reward');
 const current=(await snap(s)).aporia;const direction=world.dirs(current.cell).find(d=>exploration.canPass(current,current.cell,d));assert.notEqual(direction,undefined);const move=randomUUID();const step=await ok('/aporia',{request:move,action:{type:'move',direction}},s);assert.deepEqual(await ok('/aporia',{request:move,action:{type:'move',direction}},s),step);assert.equal(step.reserve.daily,4);check('APORIA real persisted movement and replay');
 const visited=step.visited_added;assert.equal(visited.length,1);assert.equal(step.world_version,1);
 const reserve=(await admin.query('SELECT daily,paid FROM magical_seal.aporia_reserve WHERE player_id=$1',[seller])).rows[0];assert.equal(reserve.daily,4);
 const cell=visited[0];const map=await ok('/aporia/map',{x:Math.floor((cell%1000)/32),y:Math.floor(Math.floor(cell/1000)/32),p_player:buyer},s);assert.ok(map.chunks.some(ch=>ch.cells.includes(cell)));assert.equal((await post('/aporia/map',{x:32,y:0},s)).status,422);
 const otherMap=await ok('/aporia/map',{x:Math.floor((cell%1000)/32),y:Math.floor(Math.floor(cell/1000)/32)},b);assert.ok(!otherMap.chunks.some(ch=>ch.cells.includes(cell)));check('RC2 normalized reserve and authenticated map isolation');
 const edge=(await admin.query('SELECT cell_a,cell_b FROM magical_seal.aporia_trace WHERE player_id=$1',[seller])).rows;assert.deepEqual(edge,[{cell_a:Math.min(current.cell,cell),cell_b:Math.max(current.cell,cell)}]);const oldState=(await admin.query('SELECT state FROM magical_seal.aporia_state WHERE player_id=$1',[seller])).rows[0].state;assert.ok(!Object.hasOwn(oldState,'trace')&&!Object.hasOwn(oldState,'claims'));assert.ok((await snap(s)).aporia.trace.includes(edge[0].cell_a+':'+edge[0].cell_b));check('RC4 trace persisted and legacy projection retained');

 assert.equal((await post('/stars/order',{request:randomUUID(),pack:10},s)).status,422);check('real payment creation disabled');
 assert.equal((await post('/admin/payments',{},b)).status,403);
 const paymentReport=await ok('/admin/payments',{},s);assert.equal(paymentReport.paid_orders,'0');assert.equal(paymentReport.refund_receipts,'0');
 // Roll back synthetic receipts and orders: no fixture remains in the backup source.
 const receiptClient=await admin.connect();
 try{
  await receiptClient.query('BEGIN');
  const receiptId=randomUUID(),charge='synthetic-refund-'+randomUUID();
  await receiptClient.query("INSERT INTO magical_seal.star_orders(id,player_id,request_id,telegram_id,product,pack,amount,charge_id,paid_at) VALUES($1,$2,$3,$4,'spheres',10,50,$5,clock_timestamp())",[receiptId,seller,randomUUID(),ids[0],charge]);
  const {recordRefundReceipt,paymentReview}=await import('./stars-refund-receipts.mjs');
  const notice={update_id:999991,message:{chat:{type:'private',id:Number(ids[0])},refunded_payment:{currency:'XTR',invoice_payload:'MSX:'+receiptId,total_amount:50,telegram_payment_charge_id:charge}}};
  await receiptClient.query('SET LOCAL ROLE ms_runtime');
  await recordRefundReceipt(receiptClient,notice,'secret','secret');
  await recordRefundReceipt(receiptClient,{...notice,update_id:999992},'secret','secret');
  const saved=(await receiptClient.query('SELECT refund_update_id,refund_received_at FROM magical_seal.star_orders WHERE id=$1',[receiptId])).rows[0];assert.equal(saved.refund_update_id,'999991');assert.ok(saved.refund_received_at);
  const report=await paymentReview(receiptClient);assert.equal(report.refund_receipts,'1');assert.equal(report.refunded_stars,'50');assert.equal(report.recent_refunds[0].id,receiptId);
  await assert.rejects(recordRefundReceipt(receiptClient,{...notice,message:{...notice.message,refunded_payment:{...notice.message.refunded_payment,total_amount:51}}},'secret','secret'));
 }finally{await receiptClient.query('ROLLBACK');receiptClient.release();}
 check('real SQL refund receipt replay and authenticated admin review; rolled back');

 // Privileged fixture setup solely on the disposable database: marketplace gate and funded buyers.
 await admin.query('UPDATE magical_seal.players SET total_xp=122500 WHERE id=ANY($1::uuid[])',[[seller,buyer,other]]);
 // Fund synthetic marketplace fixtures through the ledger, not an unrecorded balance edit.
 for(const uid of [seller,buyer,other]){
  const current=BigInt((await admin.query('SELECT seal_units FROM magical_seal.players WHERE id=$1',[uid])).rows[0].seal_units);
  const delta=20000000000n-current;
  if(delta!==0n)await admin.query("SELECT magical_seal.apply_currency_action($1,$2,'test_fixture_funding',0,$3)",[uid,randomUUID(),delta.toString()]);
 }
 const f=(await admin.query("INSERT INTO magical_seal.figures(player_id,shape,color,size,speed,direction,mastery_xp,seals_generated,resonance_claimed) VALUES($1,'ring','#39FF14',170,3,1,500,40,true),($1,'diamond','#FFD300',170,3,1,500,40,true) RETURNING id",[seller])).rows.map(r=>r.id);
 const price='10000000000';const listed=await market(s,'list',f[0],price);assert.equal(listed.status,200,JSON.stringify(listed.body));const lid=listed.body.listing.id;
 const catalogue=await ok('/market',{op:'catalog',view:'explore'},b);assert.ok(catalogue.items.some(x=>x.id===lid));
 const rb=randomUUID(),rc=randomUUID();const race=await Promise.all([market(b,'buy',lid,price,rb),market(c,'buy',lid,price,rc)]);assert.deepEqual(race.map(x=>x.status).sort(),[200,422]);const wi=race.findIndex(x=>x.status===200);const winning=[buyer,other][wi],winningSession=[b,c][wi],winningReq=[rb,rc][wi],losingSession=[c,b][wi];assert.deepEqual((await market(winningSession,'buy',lid,price,winningReq)).body,race[wi].body);assert.equal((await snap(winningSession)).seal_units,'10000000000');assert.equal((await snap(losingSession)).seal_units,'20000000000');assert.equal((await snap(s)).seal_units,'29500000000');
 const transferred=(await admin.query('SELECT player_id,mastery_xp::text,seals_generated::text,resonance_claimed,market_reserved FROM magical_seal.figures WHERE id=$1',[f[0]])).rows[0];assert.equal(transferred.player_id,winning);assert.equal(Number(transferred.mastery_xp),500);assert.equal(transferred.seals_generated,'40');assert.equal(transferred.resonance_claimed,true);assert.equal(transferred.market_reserved,false);check('concurrent buy/buy, one buyer, 5% fee, mastery and request replay');
 const l2=await market(s,'list',f[1],price);assert.equal(l2.status,200,JSON.stringify(l2.body));const lid2=l2.body.listing.id;const race2=await Promise.all([market(s,'cancel',lid2,null),market(losingSession,'buy',lid2,price)]);assert.deepEqual(race2.map(x=>x.status).sort(),[200,422]);const sold=race2[1].status===200;const row=(await admin.query('SELECT status FROM magical_seal.market_listings WHERE id=$1',[lid2])).rows[0];assert.equal(row.status,sold?'sold':'cancelled');assert.equal((await snap(s)).seal_units,sold?'39000000000':'29500000000');assert.equal((await snap(losingSession)).seal_units,sold?'10000000000':'20000000000');const finalFigure=(await admin.query('SELECT player_id,market_reserved FROM magical_seal.figures WHERE id=$1',[f[1]])).rows[0];assert.equal(finalFigure.player_id,sold?[other,buyer][wi]:seller);assert.equal(finalFigure.market_reserved,false);check('concurrent buy/cancel, no double settlement or stuck reservation');
 // News and Support regression: local role inherits service_role/BYPASSRLS, so
 // assert explicit grants and policies independently of effective privileges.
 const direct=await admin.query(`SELECT c.relname, c.relrowsecurity,
 EXISTS(SELECT 1 FROM pg_policy p WHERE p.polrelid=c.oid AND p.polname='ms_runtime_access' AND (SELECT oid FROM pg_roles WHERE rolname='ms_runtime')=ANY(p.polroles)) AS runtime_policy,
 ARRAY(SELECT a.privilege_type FROM aclexplode(c.relacl) a WHERE a.grantee=(SELECT oid FROM pg_roles WHERE rolname='ms_runtime') ORDER BY a.privilege_type) AS grants
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='magical_seal' AND c.relname IN ('announcements','announcement_events','support_tickets','support_messages','support_requests')`);
 assert.equal(direct.rows.length,5);
 for(const x of direct.rows){assert.equal(x.relrowsecurity,true);assert.equal(x.runtime_policy,true);assert.deepEqual(x.grants,['announcements','support_tickets'].includes(x.relname)?['INSERT','SELECT','UPDATE']:['INSERT','SELECT']);}
 const funcs=await admin.query(`SELECT p.proname,EXISTS(SELECT 1 FROM aclexplode(p.proacl) a WHERE a.grantee=(SELECT oid FROM pg_roles WHERE rolname='ms_runtime') AND a.privilege_type='EXECUTE') AS direct FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='magical_seal' AND p.proname IN ('announcement_command','support_command')`);
 assert.equal(funcs.rows.length,2);assert.ok(funcs.rows.every(x=>x.direct));
 assert.equal((await post('/announcements')).status,401);
 assert.equal((await post('/admin/announcements',{},b)).status,403);
 assert.equal((await post('/admin/support/list',{},b)).status,403);
 const news={request:randomUUID(),command:'create',title:'Synthetic release test',body:'Test',category:'update',pinned:false};
 const draft=await ok('/admin/announcement-write',news,s);const nid=draft.item.id;
 assert.ok(!(await ok('/announcements',{},b)).items.some(x=>x.id===nid));
 await ok('/admin/announcement-write',{request:randomUUID(),command:'publish',id:nid},s);
 assert.ok((await ok('/announcements',{},b)).items.some(x=>x.id===nid));
 await ok('/admin/announcement-write',{request:randomUUID(),command:'archive',id:nid},s);
 assert.ok(!(await ok('/announcements',{},b)).items.some(x=>x.id===nid));
 const ticket={request:randomUUID(),command:'create',category:'bug',subject:'Synthetic support',body:'Test'};
 const created=await ok('/support/write',ticket,b);const tid=created.id;
 assert.deepEqual(await ok('/support/write',ticket,b),created);
 assert.equal((await post('/support/detail',{id:tid},c)).status,422);
 await ok('/admin/support/write',{request:randomUUID(),command:'note',id:tid,body:'Internal only'},s);
 await ok('/admin/support/write',{request:randomUUID(),command:'reply',id:tid,body:'Public answer'},s);
 const detail=await ok('/support/detail',{id:tid},b);
 assert.equal(detail.ticket.status,'awaiting_player');assert.equal(detail.messages.length,2);
 assert.ok(detail.messages.every(m=>m.kind!=='note'&&!Object.hasOwn(m,'actor_id')));
 assert.equal((await ok('/support/counts',{},b)).unread,1);
 await ok('/support/seen',{id:tid,version:detail.ticket.reply_version},b);
 assert.equal((await ok('/support/counts',{},b)).unread,0);
 await ok('/admin/support/write',{request:randomUUID(),command:'status',id:tid,status:'resolved'},s);
 assert.equal((await ok('/support/detail',{id:tid},b)).ticket.status,'resolved');
 check('News/Support HTTP lifecycle, cache invalidation, authorization, privacy, unread and direct runtime ACL');
 await ok('/logout',{},s);assert.equal((await post('/snapshot',{},s)).status,401);check('logout revokes persistent session');
 console.log('ALL LOCAL ACCEPTANCE CHECKS PASSED. Synthetic fixtures retained; discard the dedicated test database before repeating.');
}catch(e){console.error('ACCEPTANCE FAILED:',e);process.exitCode=1;}finally{if(server?.listening)await new Promise(r=>server.close(r));await Promise.all([pool.end(),admin.end()]);}
