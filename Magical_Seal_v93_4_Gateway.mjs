import {createSessions} from './Magical_Seal_v93_1_2_Sessions.mjs';
import {createMarketAPI} from './Magical_Seal_v93_3_4_Market_API.mjs';
const uuid=v=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
// Server only. rpc must use service credentials. login is the verified Telegram login adapter.
export function createGateway({rpc,login}){
 const sessions=createSessions({insert:(uid,hash,ttl)=>rpc('session_issue',{p_uid:uid,p_hash:hash,p_ttl:ttl}),lookup:hash=>rpc('session_lookup',{p_hash:hash}),revoke:hash=>rpc('session_revoke',{p_hash:hash})});
 const market=createMarketAPI({authenticate:sessions.authenticate,rpc});
 return {sessions,async dispatch(path,token,body={}){
 if(!body||typeof body!=='object'||Array.isArray(body))throw Error('Invalid body');
 if(path==='/login'){if(typeof login!=='function')throw Error('Login unavailable');return login({initData:body.initData,shapes:body.shapes,existingOnly:body.existingOnly===true});}
 if(path==='/market')return market(token,body);
 const uid=await sessions.authenticate(token);if(!uuid(uid))throw Error('Unauthorized');
 if(path==='/action'&&body.action==='ranking'){const metric=body.args?.metric;if(!['seal','figures','generations'].includes(metric))throw Error('Invalid metric');return rpc('global_ranking',{uid,metric});}
 if(path==='/action'&&body.action==='lifetime'&&uuid(body.request)){const ritual=body.args?.ritual;if(typeof ritual!=='string'||!/^lq(?:[1-9]|10|11)$/.test(ritual))throw Error('Invalid ritual');return rpc('claim_lifetime',{uid,req:body.request,ritual});}
 if(path==='/action'&&body.action==='redeem_promo'&&uuid(body.request)){const code=body.args?.code;if(typeof code!=='string'||!/^[A-Za-z0-9_-]{4,48}$/.test(code.trim()))throw Object.assign(Error('Invalid promo'),{code:'22023'});return rpc('redeem_profile_promo',{uid,req:body.request,p_code:code.trim()});}
 if(path==='/snapshot')return rpc('server_snapshot',{uid});
 if(path==='/logout'){await sessions.revoke(token);return {ok:true};}
 if(path==='/action'&&uuid(body.request)&&['generate','mine','daily','ritual','collection','mastery','buy_case','open_case','equip_rune','buy_booster'].includes(body.action)){
 const args=body.args??{};if(!args||typeof args!=='object'||Array.isArray(args))throw Error('Invalid arguments');
 return rpc('server_action',{uid,p_request:body.request,p_action:body.action,p_args:args});}
 throw Error('Unsupported route');
 }};
}
