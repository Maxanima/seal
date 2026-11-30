// Coalesce concurrent probes; disclose no database details.
export function readiness(pool,{now=Date.now,cacheMs=5000}={}){
 let pending=null,last=null;
 return async function probe(){
  const t=now();if(last&&t-last.at<cacheMs)return last.ok;
  if(pending)return pending;
  pending=(async()=>{let ok=false;try{const r=await pool.query({text:'SELECT 1 AS ready',query_timeout:2000});ok=r.rows[0]?.ready===1;}catch{}last={at:now(),ok};return ok;})();
  try{return await pending;}finally{pending=null;}
 };
}
