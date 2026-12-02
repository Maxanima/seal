import {publicCheckoutConfig} from './stars-public-checkout.mjs';
import {pilotConfig} from './stars-owner-pilot.mjs';
import {adminIds} from './admin-console.mjs';
import {readFileSync,existsSync} from 'node:fs';
import pg from 'pg';
import {contactConfig} from './public-contact.mjs';
import {maintenancePolicy} from './maintenance-policy.mjs';
import {registrationPolicy} from './registration-policy.mjs';
import {betaAccess} from './beta-access.mjs';
const {DATABASE_URL,APP_ORIGIN=process.env.RENDER_EXTERNAL_URL,BOT_TOKEN,WEBHOOK_SECRET,BETA_TELEGRAM_IDS='',BETA_ACCESS_MODE='open',ENABLE_STARS='0'}=process.env;
betaAccess(BETA_ACCESS_MODE,BETA_TELEGRAM_IDS);
registrationPolicy(process.env.REGISTRATION_MODE??'open',process.env.REGISTRATION_TELEGRAM_IDS??'');
maintenancePolicy(process.env.MAINTENANCE_MODE??'off');
const contact=contactConfig({operator:process.env.PUBLIC_OPERATOR_NAME??'',email:process.env.PUBLIC_SUPPORT_EMAIL??''});
console.log('Public contact metadata: '+(contact.operator&&contact.email?'configured (verify mailbox and legal details independently)':'incomplete — beta only'));
const pilot=pilotConfig(ENABLE_STARS==='public'?'0':ENABLE_STARS,process.env.STARS_PILOT_TELEGRAM_ID??'',adminIds(process.env.ADMIN_TELEGRAM_IDS??''));const publicCheckout=publicCheckoutConfig(ENABLE_STARS,contact,process.env.PUBLIC_OPERATOR_ADDRESS,process.env.STARS_TERMS_APPROVAL);if(pilot&&(!contact.operator||!contact.email))throw Error('Pilot requires public contact');
if(!DATABASE_URL||!APP_ORIGIN||!BOT_TOKEN||!WEBHOOK_SECRET)throw Error('Set DATABASE_URL, APP_ORIGIN, BOT_TOKEN and WEBHOOK_SECRET');
const origin=new URL(APP_ORIGIN);if(origin.protocol!=='https:'||origin.origin!==APP_ORIGIN)throw Error('APP_ORIGIN must be an exact HTTPS origin');
const order=readFileSync(new URL('./migration-order.txt',import.meta.url),'utf8').trim().split(/\r?\n/);for(const f of order)if(!existsSync(new URL(f,import.meta.url)))throw Error('Migration missing: '+f);
const pool=new pg.Pool({connectionString:DATABASE_URL,max:1,connectionTimeoutMillis:5000,statement_timeout:15000});
try{const {rows}=await pool.query(`SELECT to_regprocedure('magical_seal.visual_snapshot(uuid)') IS NOT NULL AS snapshot, to_regprocedure('magical_seal.claim_lifetime(uuid,uuid,text)') IS NOT NULL AS lifetime, to_regprocedure('magical_seal.global_ranking(uuid,text)') IS NOT NULL AS ranking, to_regclass('magical_seal.star_prices') IS NOT NULL AS prices, to_regprocedure('magical_seal.exchange_referral_login(bigint,text,bigint,text[],text,integer,uuid)') IS NOT NULL AS referrals, to_regprocedure('magical_seal.create_product_order(uuid,uuid,integer,text)') IS NOT NULL AS products, to_regprocedure('magical_seal.visual_snapshot_v937(uuid)') IS NOT NULL AS audit, to_regprocedure('magical_seal.aporia_legacy_view(uuid)') IS NOT NULL AND to_regprocedure('magical_seal.aporia_map_neighborhood(uuid,integer,integer)') IS NOT NULL AND to_regprocedure('magical_seal.visual_snapshot_v938(uuid)') IS NOT NULL AS rc2, to_regprocedure('magical_seal.visual_snapshot_main(uuid)') IS NOT NULL AND to_regclass('magical_seal.aporia_trace') IS NOT NULL AND NOT has_schema_privilege('anon','magical_seal','USAGE') AND NOT has_schema_privilege('authenticated','magical_seal','USAGE') AS private_schema, to_regprocedure('magical_seal.announcement_command(uuid,uuid,jsonb)') IS NOT NULL AS announcements, to_regprocedure('magical_seal.support_command(uuid,uuid,boolean,jsonb)') IS NOT NULL AND to_regclass('magical_seal.support_tickets') IS NOT NULL AND to_regclass('magical_seal.support_messages') IS NOT NULL AS support`);if(Object.values(rows[0]).some(v=>!v))throw Error('Database migrations incomplete');const permissions=await pool.query(`SELECT
  bool_and(has_table_privilege(current_user,'magical_seal.'||t,'SELECT') AND has_table_privilege(current_user,'magical_seal.'||t,'INSERT') AND (NOT writable OR has_table_privilege(current_user,'magical_seal.'||t,'UPDATE'))) AS tables_ok,
  has_function_privilege(current_user,'magical_seal.announcement_command(uuid,uuid,jsonb)','EXECUTE') AND has_function_privilege(current_user,'magical_seal.support_command(uuid,uuid,boolean,jsonb)','EXECUTE') AS functions_ok
  FROM (VALUES ('announcements',true),('announcement_events',false),('support_tickets',true),('support_messages',false),('support_requests',false)) AS v(t,writable)`);
if(!permissions.rows[0]?.tables_ok||!permissions.rows[0]?.functions_ok)throw Error('News/Support runtime grants missing');
await pool.query('SELECT 1 FROM magical_seal.announcements LIMIT 1');
await pool.query('SELECT 1 FROM magical_seal.support_tickets LIMIT 1');
console.log('News/Support runtime privileges OK');
const boundary=await pool.query(`SELECT
 NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND (rolsuper OR rolbypassrls)) AS least_privilege,
 NOT has_schema_privilege('anon','magical_seal','USAGE') AND NOT has_schema_privilege('authenticated','magical_seal','USAGE') AS private_schema,
 NOT EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='magical_seal' AND c.relkind IN ('r','p') AND NOT c.relrowsecurity) AS all_tables_rls,
 NOT EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='magical_seal' AND c.relkind IN ('r','p','v','m') AND (has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))) AS no_public_table_grants,
 NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='magical_seal' AND (has_function_privilege('anon',p.oid,'EXECUTE') OR has_function_privilege('authenticated',p.oid,'EXECUTE'))) AS no_public_rpc`);
const security=boundary.rows[0];
if(!security||Object.keys(security).length!==5||Object.values(security).some(v=>v!==true))throw Error('Game database security boundary failed');
console.log('Game database security boundary OK');
const sessions=await pool.query(`SELECT has_table_privilege(current_user,'magical_seal.sessions','SELECT') AND has_table_privilege(current_user,'magical_seal.sessions','DELETE') AND has_function_privilege(current_user,'magical_seal.cleanup_login_state()','EXECUTE') AS ok`);
if(sessions.rows[0]?.ok!==true)throw Error('Account security runtime privileges missing');
console.log('Account security runtime privileges OK');
const refundSchema=await pool.query("SELECT count(*)::int AS columns FROM information_schema.columns WHERE table_schema='magical_seal' AND table_name='star_orders' AND column_name IN('refund_received_at','refund_update_id','pilot_precheckout_id')");if(refundSchema.rows[0]?.columns!==3)throw Error('Apply Stars refund receipt migration before deploying');
if(publicCheckout){const r=await pool.query("SELECT count(*)::int AS columns FROM information_schema.columns WHERE table_schema='magical_seal' AND table_name='star_orders' AND column_name IN('public_precheckout_id','purchase_terms_version')");if(r.rows[0]?.columns!==2)throw Error('Apply public checkout migration');}
const price=await pool.query('SELECT count(*)::integer AS configured FROM magical_seal.star_prices');console.log('Database preflight OK. Configured Stars packs:',price.rows[0].configured);console.log('Run beta-smoke.sql, social-traversal-smoke.sql, audit-smoke.sql and aporia-history-smoke.sql as migration owner in isolated staging; then verify Telegram and payment flows.');}finally{await pool.end();}
