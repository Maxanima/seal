// Requires an authenticated Supabase client. Never use service_role in browser.
export class SealClient {
 constructor(supabase){this.db=supabase.schema('magical_seal');this.busy=false;this.pending=null;}
 async rpc(name,args={}){const {data,error}=await this.db.rpc(name,args);if(error)throw error;return data;}
 snapshot(){return this.rpc('client_snapshot');}
 protocol(cursor=null){return this.rpc('activity_protocol',{p_limit:30,p_before:cursor?.created_at??null,p_request:cursor?.request_id??null});}
 async action(action,args={}){
 if(this.busy||this.pending)throw Error('Resolve previous action first');
 this.pending={p_request:crypto.randomUUID(),p_action:action,p_args:structuredClone(args)};
 return this.retry();
 }
 async retry(){if(this.busy||!this.pending)throw Error('No retry available');this.busy=true;
 try{const result=await this.rpc('client_action',this.pending);this.pending=null;return result;}finally{this.busy=false;}}
}
