import {createServer} from 'node:http';
import {createGateway} from './Magical_Seal_v93_4_1_Gateway.mjs';
import {createAccountLogin} from './Magical_Seal_v93_1_1_Account_Login.mjs';
import {authenticated} from './Magical_Seal_v93_2_2_Stars.mjs';
const routes=new Set(['/login','/snapshot','/logout','/account/sessions','/account/revoke-others','/action','/market','/aporia','/aporia/map','/stars/order','/stars/webhook','/admin/overview','/admin/economy','/admin/payments','/admin/system','/admin/fraud','/admin/review','/admin/players','/admin/player','/admin/promos','/admin/promo','/admin/promo-write','/admin/restrictions','/admin/restriction-write','/admin/referral-pending','/admin/referral-release','/admin/live','/announcements','/admin/announcements','/admin/announcement-history','/admin/announcement-write','/support/list','/support/counts','/support/detail','/support/seen','/support/write','/admin/support/list','/admin/support/counts','/admin/support/detail','/admin/support/write']);
// Only classify known transient infrastructure failures; no mutation is retried here.
export function transientFailure(e){
 const code=String(e?.code||'');
 return /^08[0-9A-Z]{3}$/.test(code)||['57P01','57P02','57P03','53300','40001','40P01','55P03','57014','ECONNRESET','ECONNREFUSED','ETIMEDOUT','EPIPE','ENETUNREACH','EHOSTUNREACH'].includes(code)||(!code&&['Connection terminated unexpectedly','Connection terminated due to connection timeout','timeout exceeded when trying to connect','Query read timeout'].includes(e?.message));
}
export function httpServer(gateway,{origin,webhookSecret,log=()=>{}}={}){
 return createServer({requestTimeout:15000,headersTimeout:10000},async(req,res)=>{
 const send=(status,data)=>{if(res.destroyed||res.writableEnded)return;res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(JSON.stringify(data));};
 try{
 if(req.headers.origin){if(req.headers.origin!==origin)return send(403,{error:'Origin forbidden'});res.setHeader('Access-Control-Allow-Origin',origin);res.setHeader('Vary','Origin');}
 if(req.method==='OPTIONS'){res.setHeader('Access-Control-Allow-Methods','POST, GET, OPTIONS');res.setHeader('Access-Control-Allow-Headers','Content-Type, Authorization');return send(204,null);}
 if(req.url==='/health'&&req.method==='GET')return send(200,{ok:true});
 if(!routes.has(req.url))return send(404,{error:'Not found'});
 if(req.method!=='POST')return send(405,{error:'Method not allowed'});
 if(!/^application\/json(?:\s*;|$)/i.test(req.headers['content-type']||''))return send(415,{error:'JSON required'});
 const webhook=req.url==='/stars/webhook';
 if(webhook&&!authenticated(webhookSecret,req.headers['x-telegram-bot-api-secret-token']))return send(401,{error:'Unauthorized'});
 const token=/^Bearer ([A-Za-z0-9_-]{43})$/.exec(req.headers.authorization||'')?.[1];
 if(!webhook&&req.url!=='/login'&&!token)return send(401,{error:'Unauthorized'});
 let size=0;const chunks=[];for await(const chunk of req){size+=chunk.length;if(size>65536){return send(413,{error:'Body too large'});}chunks.push(chunk);}
 let body;try{body=JSON.parse(Buffer.concat(chunks).toString());if(!body||typeof body!=='object'||Array.isArray(body))throw Error();}catch{return send(400,{error:'Invalid JSON'});}
 const result=webhook?await gateway.starsWebhook(body,req.headers['x-telegram-bot-api-secret-token']):await gateway.dispatch(req.url,token,body);
 return send(200,result??{ok:true});
 }catch(e){if(res.destroyed||res.writableEnded)return;if(transientFailure(e)){log({route:req.url,code:e.code||'database_unavailable'});res.setHeader('Retry-After','3');return send(503,{error:'Service temporarily unavailable; recover the original request'});}if(e.code==='PZ423')return send(423,{error:'Account temporarily restricted',until:typeof e.detail==='string'&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(e.detail)?e.detail:null});if(e.code==='MS_MAINTENANCE'){res.setHeader('Retry-After','60');return send(503,{code:'MAINTENANCE',error:'Scheduled maintenance. Gameplay temporarily paused.'});}if(e.code==='MS_REGISTRATION_CLOSED')return send(403,{error:'New registrations are temporarily limited. Existing accounts can still sign in.',code:'REGISTRATION_CLOSED'});if(e.code==='MS_FORBIDDEN')return send(403,{error:'Forbidden'});if(e.code==='MS_RATE_LIMIT'){res.setHeader('Retry-After',String(e.retryAfter||60));return send(429,{error:'Too many requests; retry later'});}const unauthorized=/^unauthorized$/i.test(e.message);log({route:req.url,code:e.code||'request_failed'});const rejected=e.code==='P0001'||e.code==='22023'||e.code==='MS_REJECTED';return send(unauthorized?401:rejected?422:500,{error:unauthorized?'Unauthorized':rejected?'Operation rejected':'Request failed'});}
 });
}
// Names originate exclusively from trusted gateway code, never HTTP input.
export function databaseRPC(pool){return async(name,args)=>{if(!/^[a-z_]+$/.test(name)||Object.keys(args).some(k=>!/^[a-z_]+$/.test(k)))throw Error('Invalid RPC');const entries=Object.entries(args);const sql=`SELECT magical_seal.${name}(${entries.map(([k],i)=>`${k} => $${i+1}`).join(',')}) AS result`;return (await pool.query(sql,entries.map(([,v])=>v))).rows[0]?.result;};}
export function buildServer({pool,botToken,resolveIdentity,telegram,origin,webhookSecret,log}){
 const rpc=databaseRPC(pool);let gateway;
 const login=createAccountLogin({botToken,resolveIdentity,consumeProof:(proof,date)=>rpc('consume_telegram_proof',{p_proof:proof,p_auth_date:date}),provision:(uid,id,shapes)=>rpc('provision_account',{p_uid:uid,p_telegram:id,p_shapes:shapes}),issueSession:uid=>gateway.sessions.issueSession(uid)});
 gateway=createGateway({rpc,login,pool,telegram,webhookSecret});return httpServer(gateway,{origin,webhookSecret,log});
}
