// One-shot public launch probe: four GET requests only, no credentials, no load test.
import {performance} from 'node:perf_hooks';
const base='https://magical-seal-beta.onrender.com';
const checks=[['/health','json'],['/ready','json'],['/privacy','html','interim factual beta data notice'],['/terms','html','not an issued blockchain token']];
let failed=false;
for(const [path,kind,marker] of checks){
 const t=performance.now();
 try{
  const r=await fetch(base+path,{redirect:'error',cache:'no-store',signal:AbortSignal.timeout(60000)});
  const type=r.headers.get('content-type')||'';
  const ok=r.status===200&&(kind==='json'?type.includes('application/json')&&(await r.json())?.ok===true:type.includes('text/html')&&(await r.text()).includes(marker));
  console.log(JSON.stringify({path,status:r.status,ok,elapsed_ms:Math.round(performance.now()-t),at:new Date().toISOString()}));
  if(!ok)failed=true;
 }catch{console.log(JSON.stringify({path,ok:false,elapsed_ms:Math.round(performance.now()-t),at:new Date().toISOString()}));failed=true;}
}
if(failed)process.exitCode=1;
