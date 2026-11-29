import pg from 'pg';
import {buildApp,telegramAPI} from './app.mjs';
const {DATABASE_URL,BOT_TOKEN,APP_ORIGIN=process.env.RENDER_EXTERNAL_URL,WEBHOOK_SECRET,MINI_APP_URL='',PORT='8080',BETA_TELEGRAM_IDS='',ENABLE_STARS='0'}=process.env;
if(!DATABASE_URL||!BOT_TOKEN||!APP_ORIGIN||!WEBHOOK_SECRET||!/^https:\/\//.test(APP_ORIGIN))throw Error('Set DATABASE_URL, BOT_TOKEN, HTTPS APP_ORIGIN, WEBHOOK_SECRET');
const origin=new URL(APP_ORIGIN);if(origin.origin!==APP_ORIGIN||origin.protocol!=='https:')throw Error('APP_ORIGIN must be exact HTTPS origin');
const ids=BETA_TELEGRAM_IDS.split(',').map(x=>x.trim()).filter(Boolean);if(!ids.length||ids.some(x=>!/^\d{1,16}$/.test(x)||!Number.isSafeInteger(Number(x))||Number(x)<=0))throw Error('Set BETA_TELEGRAM_IDS to approved Telegram numeric IDs');
if(ENABLE_STARS!=='0')throw Error('Real checkout is disabled in this beta candidate until refunds and payments are verified');
const pool=new pg.Pool({connectionString:DATABASE_URL,max:10});
const check=await pool.query("SELECT to_regprocedure('magical_seal.visual_snapshot_v937(uuid)') IS NOT NULL AS ready, to_regprocedure('magical_seal.aporia_legacy_view(uuid)') IS NOT NULL AND to_regprocedure('magical_seal.aporia_map_neighborhood(uuid,integer,integer)') IS NOT NULL AND to_regprocedure('magical_seal.visual_snapshot_v938(uuid)') IS NOT NULL AS rc2_ready, to_regprocedure('magical_seal.visual_snapshot_main(uuid)') IS NOT NULL AND to_regclass('magical_seal.aporia_trace') IS NOT NULL AND NOT has_schema_privilege('anon','magical_seal','USAGE') AND NOT has_schema_privilege('authenticated','magical_seal','USAGE') AS private_schema");
if(!check.rows[0]?.ready||!check.rows[0]?.rc2_ready||!check.rows[0]?.private_schema){await pool.end();throw Error('Apply RC2, RC4 and RC6 compatibility migrations and lock down legacy access before startup');}
const app=buildApp({pool,botToken:BOT_TOKEN,origin:APP_ORIGIN,webhookSecret:WEBHOOK_SECRET,miniAppUrl:MINI_APP_URL,allowedTelegramIds:new Set(ids),checkoutEnabled:false,telegram:telegramAPI(BOT_TOKEN)});
app.listen(Number(PORT),'0.0.0.0',()=>console.log('Magical Seal staging listening'));
for(const sig of ['SIGTERM','SIGINT'])process.on(sig,()=>app.close(async()=>{await pool.end();process.exit(0);}));
