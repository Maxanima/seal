import {createHash} from 'node:crypto';
// Single-process beta limits. Never trust client-supplied forwarding headers.
export function requestGuard({now=Date.now,maxKeys=4096,maxConcurrent=24,ipLimit=600}={}){
 const buckets=new Map(); let active=0;
 function take(key,limit,window){const t=now();let b=buckets.get(key);if(!b||t>=b.until){if(!b&&buckets.size>=maxKeys){for(const [k,v] of buckets)if(t>=v.until)buckets.delete(k);if(buckets.size>=maxKeys)return false;}b={count:0,until:t+window};buckets.set(key,b);}if(b.count>=limit)return false;b.count++;return true;}
 return (req,res,next)=>{
  if(req.method!=='POST')return next(req,res);
  const ip=req.socket.remoteAddress||'unknown';const login=req.url==='/login';const auth=/^Bearer ([A-Za-z0-9_-]{43})$/.exec(req.headers.authorization||'')?.[1];
  const token=auth&&createHash('sha256').update(auth).digest('hex');
  const overloaded=active>=maxConcurrent;
  if(overloaded||!take('ip:'+ip,ipLimit,60000)||(login&&!take('login:'+ip,20,60000))||(token&&!take('session:'+token,120,60000))){res.writeHead(429,{'Content-Type':'application/json','Cache-Control':'no-store','Retry-After':overloaded?'2':'60','Connection':'close'});return res.end(JSON.stringify({error:overloaded?'Server busy; retry shortly':'Too many requests; retry later'}));}
  active++;let done=false;const release=()=>{if(!done){done=true;active--;}};let settled=false,asyncTask=false,determined=false;const onResponse=()=>{settled=true;if(determined&&!asyncTask)release();};res.once('finish',onResponse);res.once('close',onResponse);
  let task;try{task=next(req,res);}catch(e){release();throw e;}
  asyncTask=!!(task&&typeof task.then==='function');determined=true;
  if(asyncTask)return Promise.resolve(task).finally(release);
  if(settled||res.writableFinished||res.destroyed)release();return task;
 };
}
