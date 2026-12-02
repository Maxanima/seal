import {publicPrecheckout,termsVersion} from './stars-public-checkout.mjs';
import {starsPilot} from './stars-owner-pilot.mjs';
import {recordRefundReceipt,paymentReview} from './stars-refund-receipts.mjs';
import {authenticated} from './Magical_Seal_v93_2_2_Stars.mjs';
import {paymentSupportMessage} from './payment-support.mjs';
import {contactConfig,contactDetails} from './public-contact.mjs';
import {accountSecurity} from './account-security.mjs';
import {maintenancePolicy,maintenanceError} from './maintenance-policy.mjs';
import {registrationPolicy} from './registration-policy.mjs';
import {runtimeTelemetry} from './runtime-telemetry.mjs';
import {supportService} from './support.mjs';
import {announcementService} from './announcements.mjs';
import {requestGuard} from './request-guard.mjs';
import {playerGuard} from './player-guard.mjs';
import {readiness} from './readiness.mjs';
import {staticPage} from './static-page.mjs';
import {adminConsole} from './admin-console.mjs';
import {snapshotScope,validPlayerId} from './snapshot-scope.mjs';
import {snapshotDelta} from './snapshot-delta.mjs';
import {Rejected} from './audit-errors.mjs';
import { readFileSync } from 'node:fs';
import { httpServer,databaseRPC } from './Magical_Seal_v93_4_2_Server.mjs';
import { atomicLogin } from './Magical_Seal_v93_4_3_Database.mjs';
import { createGateway } from './Magical_Seal_v93_4_1_Gateway.mjs';
import exploration from './Magical_Seal_v93_0_5_3_Secure_Exploration.cjs';
import { extend } from './Magical_Seal_v93_4_5_Extended_Gateway.mjs';
export function buildApp({pool,botToken,origin,webhookSecret,telegram,miniAppUrl="",allowedTelegramIds=null,registration=registrationPolicy(),maintenance=maintenancePolicy(),checkoutEnabled=false,publicCheckout=false,pilotTelegramId=null,contact=contactConfig(),log=console.error,playerLimits={},guardOptions={},adminTelegramIds=new Set(),html=readFileSync(new URL('./index.html',import.meta.url))}) {
 const raw=databaseRPC(pool),telemetry=runtimeTelemetry(),security=accountSecurity(pool);
 const playerLimit=playerGuard(playerLimits),probe=readiness(pool),admin=adminConsole(pool,adminTelegramIds),announcements=announcementService(pool),support=supportService(pool);
 const pilot=starsPilot(pool,telegram,pilotTelegramId);
 const rpc=async(name,args)=>{if(name==='redeem_profile_promo')playerLimit.take(args.uid,'promo');const result=await raw(({server_snapshot:'visual_snapshot',server_action:'visual_action'})[name]||name,args);if(name==='session_lookup'&&result&&allowedTelegramIds){const p=(await pool.query('SELECT telegram_id::text AS telegram_id FROM magical_seal.players WHERE id=$1',[result])).rows[0];if(!p||!allowedTelegramIds.has(p.telegram_id))return null;}if(name==='session_lookup'&&result)playerLimit.take(result);
 if(['server_snapshot','visual_snapshot_main'].includes(name)&&result){result.checkout_enabled=checkoutEnabled&&!maintenance.active;if(publicCheckout)result.purchase_terms_version=termsVersion;result.sphere_shop=result.checkout_enabled?(await pool.query("SELECT pack,greatest(1,ceil(price::numeric*(100-coalesce((magical_seal.rune_bonuses($1)->>'discount')::integer,0))/100)::integer) AS amount FROM magical_seal.star_prices WHERE product='spheres' ORDER BY pack",[args.uid])).rows:[];if(pilotTelegramId&&!maintenance.active&&!checkoutEnabled&&await pilot.available(args.uid)){result.checkout_enabled=true;result.sphere_shop=[{pack:10,amount:1}];}result.maintenance=maintenance.report();if(adminTelegramIds.size)result.admin_access=await admin.permitted(args.uid);if((!checkoutEnabled||maintenance.active)&&result.move_shop)result.move_shop={...result.move_shop,packs:[]};if(result.referral){const valid=/^https:\/\/t\.me\/[A-Za-z0-9_]+(?:\/[A-Za-z0-9_]+)?$/.test(miniAppUrl);result.referral.link=valid&&result.referral.code?miniAppUrl+'?startapp=ref_'+result.referral.code:null;}if(name==='server_snapshot'){const state=result.aporia;result.aporia=state&&Object.keys(state).length?structuredClone(state):exploration.fresh(Date.now());exploration.refresh(result.aporia,Date.now());}}return result;};
 const gateway=extend(createGateway({rpc,login:atomicLogin({rpc,botToken,allowedTelegramIds,registration,maintenance,accountExists:async telegramId=>Boolean((await pool.query('SELECT 1 FROM magical_seal.players WHERE telegram_id=$1',[telegramId])).rowCount)}),pool,telegram,webhookSecret,publicCheckout}),{rpc,pool});
 const dispatch=gateway.dispatch;gateway.dispatch=async(path,token,body)=>{if(!maintenance.allows(path,body))throw maintenanceError();if(path==='/admin/payments'){const uid=await gateway.sessions.authenticate(token);if(!validPlayerId(uid)||!await admin.permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return paymentReview(pool);}if(['/support/list','/support/counts','/support/detail','/support/seen','/support/write','/admin/support/list','/admin/support/counts','/admin/support/detail','/admin/support/write'].includes(path)){const uid=await gateway.sessions.authenticate(token);if(!validPlayerId(uid))throw Error('Unauthorized');const operator=path.startsWith('/admin/');if(operator&&!await admin.permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});if(path.endsWith('/list'))return support.list(uid,body,operator);if(path.endsWith('/counts'))return support.counts(uid,operator);if(path.endsWith('/detail'))return support.detail(uid,body,operator);if(path.endsWith('/seen'))return support.seen(uid,body);return support.write(uid,body,operator);}if(['/announcements','/admin/announcements','/admin/announcement-history','/admin/announcement-write'].includes(path)){const uid=await gateway.sessions.authenticate(token);if(!validPlayerId(uid))throw Error('Unauthorized');if(path==='/announcements')return announcements.feed();if(!await admin.permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});if(path==='/admin/announcements')return announcements.list(body);if(path==='/admin/announcement-history')return announcements.history(body);return announcements.write(uid,body);}if(path==='/admin/overview'||path==='/admin/economy'||path==='/admin/system'||path==='/admin/fraud'||path==='/admin/review'||path==='/admin/players'||path==='/admin/player'||path==='/admin/promos'||path==='/admin/promo'||path==='/admin/promo-write'||path==='/admin/restrictions'||path==='/admin/restriction-write'||path==='/admin/referral-pending'||path==='/admin/referral-release'||path==='/admin/live'){const uid=await gateway.sessions.authenticate(token);if(!validPlayerId(uid))throw Error('Unauthorized');if(path==='/admin/live')return admin.live(uid);if(path==='/admin/referral-pending')return admin.referralPending(uid,body);if(path==='/admin/referral-release')return admin.referralRelease(uid,body);if(path==='/admin/restrictions')return admin.restrictions(uid,body);if(path==='/admin/restriction-write')return admin.restrictionWrite(uid,body);if(path==='/admin/promos')return admin.promos(uid,body);if(path==='/admin/promo')return admin.promo(uid,body);if(path==='/admin/promo-write')return admin.promoWrite(uid,body);if(path==='/admin/players')return admin.players(uid,body);if(path==='/admin/player')return admin.player(uid,body);if(path==='/admin/review')return admin.review(uid,body);if(path==='/admin/fraud')return admin.fraud(uid);return path==='/admin/system'?{...await admin.system(uid),runtime:telemetry.report(),registration:registration.report(),maintenance:maintenance.report()}:path==='/admin/economy'?admin.economy(uid):admin.overview(uid);}if(path==='/stars/order'&&!checkoutEnabled){const uid=await gateway.sessions.authenticate(token);if(pilotTelegramId&&validPlayerId(uid))return pilot.order(uid,body);throw new Rejected('Checkout disabled for beta');}let result;if(path==='/snapshot'&&snapshotScope(body)==='main'){const uid=await gateway.sessions.authenticate(token);if(!validPlayerId(uid))throw Error('Unauthorized');result=await rpc('visual_snapshot_main',{uid});}else result=await dispatch(path,token,body);return path==='/snapshot'?snapshotDelta(result,body):result;};
 const accountDispatch=gateway.dispatch;
 gateway.dispatch=async (path,token,body)=>{
  if(path!=='/account/sessions'&&path!=='/account/revoke-others')return accountDispatch(path,token,body);
  if(!maintenance.allows(path,body))throw maintenanceError();
  const uid=await gateway.sessions.authenticate(token);if(!validPlayerId(uid))throw Error('Unauthorized');
  return path==='/account/sessions'?security.sessions(uid,token):security.revokeOthers(uid,token);
 };
 const originalWebhook=gateway.starsWebhook;gateway.starsWebhook=async(update,header)=>{if(update?.message?.refunded_payment)return recordRefundReceipt(pool,update,header,webhookSecret);if(paymentSupportMessage(update)){if(!authenticated(webhookSecret,header))throw Error('Unauthorized');if(!telegram?.call)throw new Rejected('Payment support unavailable');await telegram.call('sendMessage',{chat_id:update.message.chat.id,text:'Magical Seal payment support: open Profile → Settings → Support, describe the purchase and include the Telegram receipt reference if available. Do not share passwords or recovery phrases. If you cannot sign in, use the public contact page: '+origin+'/contact'});return {ok:true};}if(publicCheckout&&!maintenance.active&&update.pre_checkout_query)return publicPrecheckout(pool,telegram,update,header,webhookSecret);if((!checkoutEnabled||maintenance.active)&&update.pre_checkout_query){if(pilotTelegramId)return pilot.precheckout(update,header,webhookSecret,!maintenance.active);if(!telegram)throw new Rejected('Checkout unavailable');return telegram.answerPreCheckoutQuery(update.pre_checkout_query.id,false,'Checkout disabled for beta');}return originalWebhook(update,header);};
 const server=httpServer(gateway,{origin,webhookSecret,log});
 const guard=requestGuard(guardOptions),page=staticPage(html),privacyPage=staticPage(readFileSync(new URL('./privacy.html',import.meta.url))),termsPage=staticPage(readFileSync(new URL('./terms.html',import.meta.url))),contactPage=staticPage(readFileSync(new URL('./contact.html',import.meta.url),'utf8').replace('<!--CONTACT_DETAILS-->',()=>contactDetails(contact)));
 const handler=server.listeners('request')[0];server.removeListener('request',handler);
 server.on('request',(req,res)=>{
  if(req.method==='GET'&&req.url==='/ready'){
   return probe().then(ok=>{if(res.destroyed)return;res.writeHead(ok?200:503,{'Content-Type':'application/json','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(JSON.stringify({ok}));});
  }
  if(req.method==='GET'&&req.url.split('?')[0]==='/privacy')return privacyPage(req,res);
  if(req.method==='GET'&&req.url.split('?')[0]==='/terms')return termsPage(req,res);
  if(req.method==='GET'&&req.url.split('?')[0]==='/contact')return contactPage(req,res);
  if(req.method==='GET'&&['/','/index.html'].includes(req.url.split('?')[0])){
   return page(req,res);
  }
  telemetry.observe(req,res);
  return guard(req,res,handler);
 });return server;
}
export function telegramAPI(token){return {async call(method,body){const r=await fetch(`https://api.telegram.org/bot${token}/${method}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000)});const j=await r.json();if(!r.ok||!j.ok)throw Error('Telegram API failed');return j.result;},createInvoiceLink(body){return this.call('createInvoiceLink',body);},answerPreCheckoutQuery(id,ok,error_message){return this.call('answerPreCheckoutQuery',{pre_checkout_query_id:id,ok,...(ok?{}:{error_message})});}};}
