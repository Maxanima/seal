// Bounded, process-local POST telemetry. No path, IP, account, token or request body stored.
import {performance} from 'node:perf_hooks';
const bounds=[25,50,100,200,400,800,1000,2000,5000,10000,20000,30000,60000];
const slots=5;
const empty=minute=>({minute,completed:0,success:0,client_error:0,server_error:0,limited:0,busy:0,unavailable:0,disconnected:0,latency:Array(bounds.length+1).fill(0)});
export function runtimeTelemetry({now=()=>performance.now(),memory=()=>process.memoryUsage.rss()}={}){
 const started=now(),ring=Array(slots).fill(null);
 let active=0;
 const minute=t=>Math.floor(t/60000);
 function bucket(t){const m=minute(t),i=m%slots;if(!ring[i]||ring[i].minute!==m)ring[i]=empty(m);return ring[i];}
 function observe(req,res){
  if(req.method!=='POST')return;
  const begin=now();active++;
  let done=false;
  const finish=()=>settle(false),close=()=>settle(!res.writableFinished);
  function settle(disconnected){
   if(done)return;done=true;active--;res.removeListener('finish',finish);res.removeListener('close',close);
   const t=now(),b=bucket(t);
   if(disconnected){b.disconnected++;return;}
   b.completed++;
   const code=res.statusCode;
   if(code>=200&&code<300){b.success++;const ms=Math.max(0,t-begin),i=bounds.findIndex(x=>ms<=x);b.latency[i<0?bounds.length:i]++;}
   else if(code>=400&&code<500){b.client_error++;if(code===429){b.limited++;if(String(res.getHeader('Retry-After'))==='2')b.busy++;}}
   else if(code>=500){b.server_error++;if(code===503)b.unavailable++;}
  }
  res.once('finish',finish);res.once('close',close);
 }
 function report(){
  const t=now(),m=minute(t),total=empty(m);
  for(const b of ring){if(!b||b.minute>m||b.minute<=m-slots)continue;for(const k of ['completed','success','client_error','server_error','limited','busy','unavailable','disconnected'])total[k]+=b[k];b.latency.forEach((n,i)=>total.latency[i]+=n);}
  let p95=null,over=false;
  if(total.success){let n=0;const target=Math.ceil(total.success*.95);for(let i=0;i<total.latency.length;i++){n+=total.latency[i];if(n>=target){p95=bounds[i]??null;over=i===bounds.length;break;}}}
  const {minute:_,latency:__,...counts}=total;
  return {...counts,window_seconds:Math.max(0,Math.floor(Math.min(t-started,t-(m-slots+1)*60000)/1000)),active_responses:active,p95_success_upper_ms:p95,p95_success_over_60s:over,rss_bytes:memory()};
 }
 return {observe,report};
}
