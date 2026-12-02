import {publicCheckoutConfig} from './stars-public-checkout.mjs';
import {configurePaymentWebhook} from './stars-webhook-setup.mjs';
import {pilotConfig} from './stars-owner-pilot.mjs';
import pg from 'pg';
import {buildApp,telegramAPI} from './app.mjs';
import {contactConfig} from './public-contact.mjs';
import {loginCleanup} from './account-security.mjs';
import {maintenancePolicy} from './maintenance-policy.mjs';
import {registrationPolicy} from './registration-policy.mjs';
import {betaAccess} from './beta-access.mjs';
import {adminIds} from './admin-console.mjs';
const {DATABASE_URL,BOT_TOKEN,APP_ORIGIN=process.env.RENDER_EXTERNAL_URL,WEBHOOK_SECRET,MINI_APP_URL='',PORT='8080',BETA_TELEGRAM_IDS='',BETA_ACCESS_MODE='open',ENABLE_STARS='0',ADMIN_TELEGRAM_IDS='',REGISTRATION_MODE='open',REGISTRATION_TELEGRAM_IDS='',MAINTENANCE_MODE='off',PUBLIC_OPERATOR_NAME='',PUBLIC_SUPPORT_EMAIL=''}=process.env;
if(!DATABASE_URL||!BOT_TOKEN||!APP_ORIGIN||!WEBHOOK_SECRET||!/^https:\/\//.test(APP_ORIGIN))throw Error('Set DATABASE_URL, BOT_TOKEN, HTTPS APP_ORIGIN, WEBHOOK_SECRET');
const origin=new URL(APP_ORIGIN);if(origin.origin!==APP_ORIGIN||origin.protocol!=='https:')throw Error('APP_ORIGIN must be exact HTTPS origin');
const allowedTelegramIds=betaAccess(BETA_ACCESS_MODE,BETA_TELEGRAM_IDS),adminTelegramIds=adminIds(ADMIN_TELEGRAM_IDS);
const pilotTelegramId=pilotConfig(ENABLE_STARS==='public'?'0':ENABLE_STARS,process.env.STARS_PILOT_TELEGRAM_ID??'',adminTelegramIds);
const registration=registrationPolicy(REGISTRATION_MODE,REGISTRATION_TELEGRAM_IDS);
const maintenance=maintenancePolicy(MAINTENANCE_MODE);
const contact=contactConfig({operator:PUBLIC_OPERATOR_NAME,email:PUBLIC_SUPPORT_EMAIL,address:process.env.PUBLIC_OPERATOR_ADDRESS??''});
const publicCheckout=publicCheckoutConfig(ENABLE_STARS,contact,process.env.PUBLIC_OPERATOR_ADDRESS,process.env.STARS_TERMS_APPROVAL);
const pool=new pg.Pool({connectionString:DATABASE_URL,max:10,connectionTimeoutMillis:5000,idleTimeoutMillis:30000,statement_timeout:15000});
pool.on('error',e=>console.error({event:'idle_database_error',code:e.code||'connection_error'}));
const check=await pool.query("SELECT to_regprocedure('magical_seal.visual_snapshot_v937(uuid)') IS NOT NULL AS ready, to_regprocedure('magical_seal.aporia_legacy_view(uuid)') IS NOT NULL AND to_regprocedure('magical_seal.aporia_map_neighborhood(uuid,integer,integer)') IS NOT NULL AND to_regprocedure('magical_seal.visual_snapshot_v938(uuid)') IS NOT NULL AS rc2_ready, to_regprocedure('magical_seal.visual_snapshot_main(uuid)') IS NOT NULL AND to_regclass('magical_seal.aporia_trace') IS NOT NULL AND NOT has_schema_privilege('anon','magical_seal','USAGE') AND NOT has_schema_privilege('authenticated','magical_seal','USAGE') AS private_schema");
if(!check.rows[0]?.ready||!check.rows[0]?.rc2_ready||!check.rows[0]?.private_schema){await pool.end();throw Error('Apply RC2, RC4 and RC6 compatibility migrations and lock down legacy access before startup');}
const telegram=telegramAPI(BOT_TOKEN);
const app=buildApp({pool,botToken:BOT_TOKEN,origin:APP_ORIGIN,webhookSecret:WEBHOOK_SECRET,miniAppUrl:MINI_APP_URL,allowedTelegramIds,adminTelegramIds,registration,maintenance,contact,checkoutEnabled:publicCheckout,publicCheckout,pilotTelegramId,telegram});
const cleanup=loginCleanup(pool,{log:console.error});
const cleanupTimer=setInterval(()=>void cleanup(),900000);cleanupTimer.unref();
app.listen(Number(PORT),'0.0.0.0',()=>{void cleanup();console.log('Magical Seal listening; beta access: '+BETA_ACCESS_MODE+'; registration: '+REGISTRATION_MODE+'; maintenance: '+MAINTENANCE_MODE);if(publicCheckout||pilotTelegramId||process.env.STARS_WEBHOOK_REPAIR==='1')void configurePaymentWebhook(telegram,{origin:APP_ORIGIN,secret:WEBHOOK_SECRET,repair:process.env.STARS_WEBHOOK_REPAIR==='1'}).catch(()=>console.error({event:'stars_webhook_setup_failed'}));});
let draining=false;
function shutdown(signal){
 if(draining)return;draining=true;clearInterval(cleanupTimer);
 console.log({event:'server_draining',signal});
 // Stop accepting new connections, finish admitted operations, then close the pool.
 // Hard deadline below the hosting termination grace; clients keep their original request ID.
 const deadline=setTimeout(()=>{console.error({event:'shutdown_deadline'});process.exit(1);},25000);
 deadline.unref();
 app.close(async(err)=>{try{await pool.end();clearTimeout(deadline);process.exit(err?1:0);}catch{clearTimeout(deadline);process.exit(1);}});
 app.closeIdleConnections?.();
}
for(const sig of ['SIGTERM','SIGINT'])process.on(sig,()=>shutdown(sig));
