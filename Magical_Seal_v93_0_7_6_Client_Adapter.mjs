import {SealClient} from './Magical_Seal_v93_0_7_5_Client_Adapter.mjs';
// Account-scoped durable outbox. Use only after authenticated login.
export class DurableSealClient extends SealClient {
 constructor(supabase,uid,storage=globalThis.localStorage,locks=globalThis.navigator?.locks){
  super(supabase); if(!uid||!storage||!locks)throw Error('Durable storage and Web Locks required');
  this.supabase=supabase;this.uid=uid;this.storage=storage;this.locks=locks;this.key='magical-seal:outbox:v1:'+uid;
 }
 read(){const raw=this.storage.getItem(this.key);if(raw===null)return null;const p=JSON.parse(raw);if(!p||typeof p.p_request!=='string'||typeof p.p_action!=='string'||!p.p_args||typeof p.p_args!=='object')throw Error('Invalid outbox');return p;}
 async exclusive(fn){return this.locks.request(this.key,{ifAvailable:true},async lock=>{if(!lock)throw Error('Action in progress');const {data,error}=await this.supabase.auth.getUser();if(error||data?.user?.id!==this.uid)throw Error('Account changed');return fn();});}
 async action(action,args={}){return this.exclusive(async()=>{if(this.read())throw Error('Resolve previous action first');const p={p_request:crypto.randomUUID(),p_action:action,p_args:structuredClone(args)};this.storage.setItem(this.key,JSON.stringify(p));return this.send(p);});}
 async retry(){return this.exclusive(async()=>{const p=this.read();if(!p)throw Error('No retry available');return this.send(p);});}
 async send(p){const result=await this.rpc('client_action',p);this.storage.removeItem(this.key);return result;}
 hasPending(){return this.read()!==null;}
}
