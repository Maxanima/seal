import test from 'node:test';
import assert from 'node:assert/strict';
import {testDatabaseURL,testTelegram,testConfig} from './stars-test-only.mjs';
const db='postgresql://user:pass@127.0.0.1/magical_seal_stars_test';
const env={CONFIRM_STARS_TEST_ONLY:'YES',TEST_DATABASE_URL:db,TEST_APP_ORIGIN:'https://test.example',TEST_TELEGRAM_ID:'123',TEST_WEBHOOK_SECRET:'a'.repeat(32),TEST_BOT_TOKEN:'123456:abcdefghijklmnopqrstuvwxyz'};
test('Stars runner rejects remote and non-test databases',()=>{
 assert.equal(testDatabaseURL(db),db);
 for(const u of ['postgresql://user:pass@remote.example/magical_seal_stars_test','postgresql://user:pass@localhost/postgres','postgresql://user:pass@localhost/magical_seal_stars_test?host=remote.example','https://user:pass@localhost/magical_seal_stars_test'])assert.throws(()=>testDatabaseURL(u));
});
test('Stars runner requires explicit isolated configuration',()=>{
 assert.equal(testConfig(env).id,'123');
 for(const patch of [{CONFIRM_STARS_TEST_ONLY:'NO'},{TEST_APP_ORIGIN:'https://magical-seal-beta.onrender.com'},{TEST_APP_ORIGIN:'http://test.example'},{TEST_TELEGRAM_ID:'0001'},{TEST_WEBHOOK_SECRET:'short'}])assert.throws(()=>testConfig({...env,...patch}));
});
test('Stars runner sends only test API requests and rejects redirects',async()=>{
 const calls=[];const t=testTelegram(env.TEST_BOT_TOKEN,async(url,opts)=>{calls.push({url,opts});return {ok:true,json:async()=>({ok:true,result:true})}});
 await t.call('getMe');await t.call('refundStarPayment',{user_id:123,telegram_payment_charge_id:'synthetic'});
 assert.ok(calls.every(c=>c.url.includes('/test/')&&c.opts.redirect==='error'));
 await assert.rejects(()=>t.call('sendInvoice'));assert.throws(()=>testTelegram('bad'));
});
