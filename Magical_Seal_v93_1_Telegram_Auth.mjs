import {createHmac,timingSafeEqual} from 'node:crypto';
// Server only. Never bundle botToken into HTML.
export function verifyTelegram(initData,botToken,{now=Math.floor(Date.now()/1000),maxAge=300}={}){
 if(typeof initData!=='string'||initData.length>16384||!botToken)throw Error('Invalid credentials');
 const params=new URLSearchParams(initData), fields=new Map();
 for(const [k,v] of params){if(fields.has(k))throw Error('Duplicate field');fields.set(k,v);}
 const hash=fields.get('hash');if(!/^[a-f0-9]{64}$/i.test(hash??''))throw Error('Invalid hash');fields.delete('hash');
 const check=[...fields].sort(([a],[b])=>a<b?-1:a>b?1:0).map(([k,v])=>`${k}=${v}`).join('\n');
 const secret=createHmac('sha256','WebAppData').update(botToken).digest();
 const expected=createHmac('sha256',secret).update(check).digest();
 if(!timingSafeEqual(expected,Buffer.from(hash,'hex')))throw Error('Invalid signature');
 const date=fields.get('auth_date');if(!/^\d+$/.test(date??'')||!Number.isSafeInteger(Number(date))||Number(date)>now+30||now-Number(date)>maxAge)throw Error('Expired credentials');
 const user=JSON.parse(fields.get('user')??'null');if(!user||!Number.isSafeInteger(user.id)||user.id<=0)throw Error('Invalid user');
 return {telegramId:String(user.id),authDate:Number(date),proof:hash.toLowerCase(),startParam:fields.get("start_param")||null};
}
// Inject a trusted server-side identity/session provider. It must atomically consume proof,
// resolve the permanent auth.users UUID, provision the player and issue a short-lived session.
export function createTelegramLogin({botToken,exchangeVerifiedIdentity}){
 if(!botToken||typeof exchangeVerifiedIdentity!=='function')throw Error('Missing server configuration');
 return async ({initData})=>exchangeVerifiedIdentity(verifyTelegram(initData,botToken));
}
