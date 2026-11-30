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
 console.log('ADMIN DB PASS: real aggregation, risk threshold, authorization, no Telegram IDs exposed');
}finally{await pool.end();}
