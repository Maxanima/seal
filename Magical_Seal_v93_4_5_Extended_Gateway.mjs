import {createGateway as base} from './Magical_Seal_v93_4_1_Gateway.mjs';
import {atomicLogin} from './Magical_Seal_v93_4_3_Database.mjs';
import {databaseRPC,httpServer} from './Magical_Seal_v93_4_2_Server.mjs';
import world from './Magical_Seal_v93_0_5_2_World_Engine.cjs';
const uuid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(x);
export function extend(g,{rpc,pool}){return {...g,async dispatch(path,token,b={}){
 if(path!=='/action'||!['extended_status','core'].includes(b.action))return g.dispatch(path,token,b);
 const uid=await g.sessions.authenticate(token);if(!uuid(uid))throw Error('Unauthorized');
 if(b.action==='core'){const a=b.args||{};if(!uuid(b.request)||!(a.name===null&&a.color===null)&&(!['Genesis','Quantum','Solar','Singularity','Eternity'].includes(a.name)||!Number.isInteger(a.color)||a.color<1||a.color>10))throw Error('Invalid core');return rpc('set_core',{p:uid,req:b.request,core_name:a.name,selected_color:a.color});}
 const rituals=await rpc('ritual_status',{p_player:uid});
 const row=(await pool.query('SELECT cell,magical_seal.aporia_legacy_view($1) AS state FROM magical_seal.aporia_state WHERE player_id=$1',[uid])).rows[0];
 const s=row?.state||{},cell=row?.cell??999999;
 const protocol=(await pool.query('SELECT action,created_at,request_id FROM magical_seal.actions WHERE player_id=$1 ORDER BY created_at DESC,request_id DESC LIMIT 30',[uid])).rows;
 return {rituals,protocol,aporia:{cell,directions:world.dirs(cell),daily:s.daily??5,bonus:s.bonus??0,paid:s.paid??0,fates:s.fates??0,portals:(s.visited||[]).filter(c=>world.event(c)==='portal')}};
}};}
export function buildExtendedServer({pool,botToken,telegram,origin,webhookSecret,log}){const rpc=databaseRPC(pool);return httpServer(extend(base({rpc,login:atomicLogin({rpc,botToken}),pool,telegram,webhookSecret}),{rpc,pool}),{origin,webhookSecret,log});}
