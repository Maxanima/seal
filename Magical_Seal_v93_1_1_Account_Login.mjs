import {verifyTelegram} from './Magical_Seal_v93_1_Telegram_Auth.mjs';
// Dependencies must be trusted server-side implementations, never browser callbacks.
export function createAccountLogin({botToken,consumeProof,resolveIdentity,provision,issueSession}) {
 if (!botToken || [consumeProof,resolveIdentity,provision,issueSession].some(x=>typeof x!=='function')) throw Error('Missing configuration');
 return async ({initData,shapes})=>{
  const identity=verifyTelegram(initData,botToken);
  await consumeProof(identity.proof,identity.authDate);
  // resolveIdentity must be concurrency-safe and use verified Telegram ID only.
  const uid=await resolveIdentity(identity.telegramId);
  const account=await provision(uid,identity.telegramId,shapes??null);
  const session=await issueSession(uid);
  return {account,session};
 };
}
