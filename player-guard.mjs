// Per verified player, independent of browser session or token. Single-process safeguard.
export function playerGuard({now=Date.now,limit=120,promoLimit=8,windowMs=60000,maxPlayers=8192}={}){
 const buckets=new Map();
 function reject(until,t){const e=new Error('Too many requests');e.code='MS_RATE_LIMIT';e.retryAfter=Math.max(1,Math.ceil((until-t)/1000));throw e;}
 function take(uid,kind='request'){
  const t=now();let b=buckets.get(uid);
  if(!b||t>=b.until){
   if(!b&&buckets.size>=maxPlayers){for(const [id,v] of buckets)if(t>=v.until)buckets.delete(id);if(buckets.size>=maxPlayers)reject(t+windowMs,t);}
   b={until:t+windowMs,request:0,promo:0};buckets.set(uid,b);
  }
  const cap=kind==='promo'?promoLimit:limit;
  if(b[kind]>=cap)reject(b.until,t);
  b[kind]++;
 }
 return {take};
}
