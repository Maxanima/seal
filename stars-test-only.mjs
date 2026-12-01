// Dedicated Telegram TEST environment only; never imported by production start.mjs.
import pg from 'pg';
import {buildApp} from './app.mjs';
import {registrationPolicy} from './registration-policy.mjs';
import {pathToFileURL} from 'node:url';

export function testDatabaseURL(value){
 const u=new URL(value);
 if(!['postgres:','postgresql:'].includes(u.protocol)||!['localhost','127.0.0.1','[::1]'].includes(u.hostname)||u.pathname!=='/magical_seal_stars_test'||u.search||u.hash||!u.username||!u.password)throw Error('Only dedicated local magical_seal_stars_test database allowed');
 return u.href;
}
export function testTelegram(token,request=fetch){
 if(!/^\d{5,16}:[A-Za-z0-9_-]{20,100}$/.test(token||''))throw Error('Dedicated Telegram test bot token required');
 const call=async(method,body={})=>{
  if(!['getMe','getWebhookInfo','setWebhook','createInvoiceLink','answerPreCheckoutQuery','sendMessage','refundStarPayment','getStarTransactions'].includes(method))throw Error('Unsupported test API method');
  const r=await request('https://api.telegram.org/bot'+token+'/test/'+method,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000),redirect:'error'});
  const j=await r.json();if(!r.ok||!j.ok)throw Error('Telegram test API request failed: '+method);return j.result;
 };
 return {call,createInvoiceLink:b=>call('createInvoiceLink',b),answerPreCheckoutQuery:(id,ok,error_message)=>call('answerPreCheckoutQuery',{pre_checkout_query_id:id,ok,...(ok?{}:{error_message})})};
}
export function testConfig(env){
 if(env.CONFIRM_STARS_TEST_ONLY!=='YES')throw Error('Explicit test-only confirmation required');
 const db=testDatabaseURL(env.TEST_DATABASE_URL),origin=new URL(env.TEST_APP_ORIGIN);
 if(origin.protocol!=='https:'||origin.origin!==env.TEST_APP_ORIGIN||origin.hostname.endsWith('.onrender.com')||origin.hostname==='magical-seal-beta.onrender.com')throw Error('Use a dedicated HTTPS test origin, not the production Render service');
 const id=String(env.TEST_TELEGRAM_ID||'');
 if(!/^\d{1,16}$/.test(id)||!Number.isSafeInteger(Number(id))||Number(id)<=0||String(Number(id))!==id)throw Error('Dedicated test account ID required');
 if(!/^[A-Za-z0-9_-]{32,256}$/.test(env.TEST_WEBHOOK_SECRET||''))throw Error('Dedicated test webhook secret required');
 return {db,origin:origin.origin,id,secret:env.TEST_WEBHOOK_SECRET,token:env.TEST_BOT_TOKEN};
}
async function main(env,action){
 const c=testConfig(env),telegram=testTelegram(c.token);
 await telegram.call('getMe'); // Test endpoint must recognize the test bot.
 if(action==='webhook'){await telegram.call('setWebhook',{url:c.origin+'/stars/webhook',secret_token:c.secret,allowed_updates:['message','pre_checkout_query']});console.log('Test webhook configured');return;}
 if(action==='refund'){
  if(env.CONFIRM_TEST_REFUND!=='YES'||!env.TEST_CHARGE_ID||env.TEST_CHARGE_ID.length>512)throw Error('Explicit test refund and charge ID required');
  await telegram.call('refundStarPayment',{user_id:Number(c.id),telegram_payment_charge_id:env.TEST_CHARGE_ID});
  console.log('Telegram test refund confirmed; local game compensation must be reconciled separately');return;
 }
 if(action==='webhook-info'){const x=await telegram.call('getWebhookInfo');console.log({expectedURL:x.url===c.origin+'/stars/webhook',pending:x.pending_update_count,hasError:!!x.last_error_message});return;}
 if(action!=='serve')throw Error('Use serve, webhook, webhook-info or refund');
 const pool=new pg.Pool({connectionString:c.db,max:4,connectionTimeoutMillis:5000,statement_timeout:15000});
 try{
  const {rows:[check]}=await pool.query("SELECT current_database() AS db, (SELECT count(*)::int FROM magical_seal.star_prices) AS prices");
  if(check.db!=='magical_seal_stars_test'||!check.prices)throw Error('Install isolated test schema and test catalog first');
  const app=buildApp({pool,botToken:c.token,origin:c.origin,webhookSecret:c.secret,telegram,allowedTelegramIds:new Set([c.id]),registration:registrationPolicy('invite',c.id),checkoutEnabled:true,log:e=>console.error({event:'test_request_error',code:e?.code||'test_error'})});
  const port=Number(env.TEST_PORT||8081);if(!Number.isInteger(port)||port<1024||port>65535)throw Error('Invalid test port');
  await new Promise((resolve,reject)=>{app.once('error',reject);app.listen(port,'127.0.0.1',resolve);});
  console.log('Isolated Stars test server listening on loopback');
  const stop=()=>app.close(()=>void pool.end());
  process.once('SIGINT',stop);process.once('SIGTERM',stop);
 }catch(e){await pool.end();throw e;}
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)main(process.env,process.argv[2]).catch(()=>{console.error('Stars test action failed. Verify dedicated test credentials, local database and configuration; secrets are not printed.');process.exitCode=1;});
