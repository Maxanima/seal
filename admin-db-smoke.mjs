// Local disposable DB only. Real SQL report with synthetic fraud signals.
import assert from 'node:assert/strict';
import pg from 'pg';
import {randomUUID} from 'node:crypto';
import {adminConsole,adminIds} from './admin-console.mjs';
const db=new URL(process.env.DATABASE_URL);
if(process.env.CONFIRM_DISPOSABLE_TEST!=='YES'||!['localhost','127.0.0.1','[::1]'].includes(db.hostname)||db.pathname!=='/magical_seal_test')throw Error('Disposable local database only');
const pool=new pg.Pool({connectionString:db.href,max:2});
try{
 const uid=randomUUID(),other=randomUUID();
 await pool.query('SELECT magical_seal.provision_account($1,$2,$3)',[uid,'930000000001',['circle','triangle','star','ring']]);
 await pool.query('SELECT magical_seal.provision_account($1,$2,$3)',[other,'930000000002',['circle','triangle','star','ring']]);
 for(let i=0;i<10;i++)await pool.query("SELECT magical_seal.apply_currency_action($1,$2,'referral_registration',200,0)",[uid,randomUUID()]);
 const admin=adminConsole(pool,adminIds('930000000001'));
 await assert.rejects(admin.overview(other),e=>e.code==='MS_FORBIDDEN');
 const r=await admin.overview(uid);assert.ok(r.players>=2);assert.ok(r.referral_registrations_24h>=10);assert.ok(r.review.some(v=>v.player_id===uid&&Number(v.referrals_hour)===10));
 assert.ok(!r.review.some(v=>v.player_id===other));assert.ok(!JSON.stringify(r).includes('telegram_id'));
 const e=await admin.economy(uid);await assert.rejects(admin.economy(other),x=>x.code==='MS_FORBIDDEN');assert.equal(e.periods.length,3);
 for(const p of e.periods){const v=p.sources.find(x=>x.action==='referral_registration'&&x.currency==='SPHERES');assert.ok(BigInt(v.credits)>=2000n);for(const t of p.totals){assert.equal(BigInt(t.net),BigInt(t.credits)-BigInt(t.debits));const rows=p.sources.filter(x=>x.currency===t.currency);assert.equal(BigInt(t.credits),rows.reduce((sum,x)=>sum+BigInt(x.credits),0n));assert.equal(BigInt(t.debits),rows.reduce((sum,x)=>sum+BigInt(x.debits),0n));}}
 const health=await admin.system(uid);await assert.rejects(admin.system(other),x=>x.code==='MS_FORBIDDEN');assert.equal(Number(health.negative_balances),0);assert.equal(Number(health.invalid_reserves),0);assert.equal(Number(health.orphan_reservations),0);assert.ok(BigInt(health.database_bytes)>0n);
 const queue=await admin.fraud(uid);assert.ok(queue.queue.some(x=>x.player_id===uid&&x.current_signal));await assert.rejects(admin.fraud(other),x=>x.code==='MS_FORBIDDEN');
 const before=(await pool.query('SELECT spheres,seal_units,revision FROM magical_seal.players WHERE id=$1',[other])).rows[0];
 const review={request:randomUUID(),player_id:other,decision:'monitor',reason:'Synthetic review'};
 await assert.rejects(admin.review(other,review),x=>x.code==='MS_FORBIDDEN');const saved=await admin.review(uid,review);assert.deepEqual(await admin.review(uid,review),saved);await assert.rejects(admin.review(uid,{...review,decision:'escalated'}));
 const q2=await admin.fraud(uid);assert.ok(q2.queue.some(x=>x.player_id===other&&x.decision==='monitor'&&!x.current_signal));assert.equal(q2.history.filter(x=>x.request_id===review.request).length,1);
 await admin.review(uid,{...review,request:randomUUID(),decision:'cleared'});assert.ok(!(await admin.fraud(uid)).queue.some(x=>x.player_id===other));
 assert.deepEqual((await pool.query('SELECT spheres,seal_units,revision FROM magical_seal.players WHERE id=$1',[other])).rows[0],before);
 const dir=await admin.players(uid,{});assert.equal(dir.players.length,20);assert.ok(dir.next_cursor);const next=await admin.players(uid,{cursor:dir.next_cursor});assert.ok(next.players.every(x=>!dir.players.some(y=>y.player_id===x.player_id)));
 const exact=await admin.players(uid,{search:'930000000002'});assert.equal(exact.players[0].player_id,other);assert.equal(exact.players.length,1);
 const found=await admin.player(uid,{player_id:other});assert.equal(found.player.player_id,other);assert.equal(found.player.spheres,before.spheres);assert.equal(found.player.reviews.length,2);
 const owner=await admin.player(uid,{player_id:uid});assert.ok(owner.player.operations.some(x=>x.action==='referral_registration'&&x.movements.some(l=>l.delta==='200')));
 assert.ok(!JSON.stringify(found).includes('token_hash'));assert.ok(!JSON.stringify(found).includes('invite_code'));await assert.rejects(admin.players(other,{}),x=>x.code==='MS_FORBIDDEN');await assert.rejects(admin.player(other,{player_id:uid}),x=>x.code==='MS_FORBIDDEN');
 const code='ADMINTEST2026',create={request:randomUUID(),command:'create',code,spheres:25,traversal_seals:2,fate_seals:1,max_uses:1,expires_at:null};
 await assert.rejects(admin.promoWrite(other,create),x=>x.code==='MS_FORBIDDEN');
 const campaign=await admin.promoWrite(uid,create);assert.deepEqual(await admin.promoWrite(uid,create),campaign);await assert.rejects(admin.promoWrite(uid,{...create,spheres:26}));await assert.rejects(admin.promoWrite(uid,{...create,request:randomUUID()}));
 assert.ok((await admin.promos(uid,{})).codes.some(x=>x.code===code));
 const claim=await pool.query('SELECT magical_seal.redeem_profile_promo($1,$2,$3) AS result',[other,randomUUID(),code]);assert.equal(claim.rows[0].result.spheres,25);assert.equal(claim.rows[0].result.traversal_seals,2);assert.equal(claim.rows[0].result.fate_seals,1);
 await assert.rejects(pool.query('SELECT magical_seal.redeem_profile_promo($1,$2,$3)',[uid,randomUUID(),code]));
 const detail=await admin.promo(uid,{code});assert.equal(detail.detail.campaign.status,'exhausted');assert.equal(detail.detail.redemptions.length,1);assert.equal(detail.detail.history.length,1);
 await admin.promoWrite(uid,{request:randomUUID(),command:'disable',code});await assert.rejects(admin.promoWrite(uid,{request:randomUUID(),command:'enable',code}));assert.equal((await admin.promo(uid,{code})).detail.campaign.active,false);
 const second='ADMINDISABLE2026';await admin.promoWrite(uid,{...create,code:second,request:randomUUID(),max_uses:2});await admin.promoWrite(uid,{request:randomUUID(),code:second,command:'disable'});await assert.rejects(pool.query('SELECT magical_seal.redeem_profile_promo($1,$2,$3)',[uid,randomUUID(),second]));await admin.promoWrite(uid,{request:randomUUID(),code:second,command:'enable'});assert.equal((await admin.promo(uid,{code:second})).detail.campaign.status,'active');
 console.log('PROMO DB PASS: creation, retry, cap, real redemption, disable/enable, audit history, authorization');
 console.log('PLAYER MANAGEMENT DB PASS: paginated directory, exact search, ledger, review history, access control');
 console.log('FRAUD DB PASS: real queue, durable review, duplicate protection, no balance changes');
 console.log('SYSTEM DB PASS: actual integrity checks and authorization');
 console.log('ECONOMY DB PASS: actual ledger, 3 periods, exact totals and authorization');
 console.log('ADMIN DB PASS: real aggregation, risk threshold, authorization, no Telegram IDs exposed');
}finally{await pool.end();}
