import {randomBytes,createHash} from 'node:crypto';
import {maintenanceError} from './maintenance-policy.mjs';
import {verifyTelegram} from './Magical_Seal_v93_1_Telegram_Auth.mjs';
import {databaseRPC,httpServer} from './Magical_Seal_v93_4_2_Server.mjs';
import {createGateway} from './Magical_Seal_v93_4_1_Gateway.mjs';
export function atomicLogin({rpc,botToken,ttl=86400,allowedTelegramIds=null,accountExists=null,registration=null,maintenance=null}){
 if(!botToken||typeof rpc!=='function'||!Number.isInteger(ttl)||ttl<60||ttl>86400||((registration||maintenance?.active)&&typeof accountExists!=='function'))throw Error('Invalid login configuration');
 return async ({initData,shapes,existingOnly=false})=>{
  const identity=verifyTelegram(initData,botToken);
  if(allowedTelegramIds&&!allowedTelegramIds.has(identity.telegramId))throw Error('Unauthorized');
  if(existingOnly===true){if(typeof accountExists!=='function')throw Error('Automatic login unavailable');if(!await accountExists(identity.telegramId))return {onboarding_required:true};shapes=null;}
  // A signed Telegram request may check whether starter selection is needed without consuming its one-time proof.
  const paused=maintenance?.active===true;
  if(paused){if(!await accountExists(identity.telegramId))throw maintenanceError();shapes=null;}
  const mayRegister=!registration||registration.allows(identity.telegramId);
  if(!paused&&accountExists&&(!mayRegister||shapes==null)){const exists=await accountExists(identity.telegramId);if(!exists&&!mayRegister)throw Object.assign(Error('New registrations are temporarily limited'),{code:'MS_REGISTRATION_CLOSED'});if(!exists&&shapes==null)return {onboarding_required:true};}
  const token=randomBytes(32).toString('base64url');
  const invite=paused?null:/^ref_([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})$/i.exec(identity.startParam||'')?.[1];
  const account=await rpc(invite?'exchange_referral_login':'exchange_telegram_login',{p_telegram:identity.telegramId,p_proof:identity.proof,p_auth_date:identity.authDate,p_shapes:shapes??null,p_hash:createHash('sha256').update(token).digest('hex'),p_ttl:ttl,...(invite?{p_invite:invite}:{})});
  return {account,session:{token,expires_in:ttl}};
 };
}
export function buildPersistentServer({pool,botToken,telegram,origin,webhookSecret,log}){
 if(!pool||!botToken||!origin||!webhookSecret)throw Error('Missing configuration');
 const rpc=databaseRPC(pool);
 return httpServer(createGateway({rpc,login:atomicLogin({rpc,botToken}),pool,telegram,webhookSecret}),{origin,webhookSecret,log});
}
