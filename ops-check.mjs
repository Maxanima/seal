// One-shot, non-authenticated health probe. No traffic generation or secrets.
import {performance} from 'node:perf_hooks';
const base='https://magical-seal-beta.onrender.com';
let failed=false;
for(const path of ['/health','/ready']){
 const t=performance.now();
 try{
  const r=await fetch(base+path,{redirect:'error',cache:'no-store',signal:AbortSignal.timeout(90000)});
  const contentType=r.headers.get('content-type')||'';
  const data=contentType.includes('application/json')?await r.json():null;
  const ok=r.status===200&&data?.ok===true;
  console.log(JSON.stringify({path,status:r.status,ok,elapsed_ms:Math.round(performance.now()-t),at:new Date().toISOString()}));
  if(!ok)failed=true;
 }catch{console.log(JSON.stringify({path,ok:false,elapsed_ms:Math.round(performance.now()-t),at:new Date().toISOString()}));failed=true;}
}
if(failed)process.exitCode=1;
