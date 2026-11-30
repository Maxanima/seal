import {gzipSync,brotliCompressSync,constants} from 'node:zlib';
// Build once per process, not on each request. Compress public static HTML only.
export function staticPage(html){
 const plain=Buffer.isBuffer(html)?html:Buffer.from(html);
 const gzip=gzipSync(plain,{level:6}),br=brotliCompressSync(plain,{params:{[constants.BROTLI_PARAM_QUALITY]:4}});
 function enc(header){
  const q=new Map();for(const part of String(header||'').split(',')){const [name,...params]=part.trim().toLowerCase().split(';');if(!name)continue;const v=params.find(x=>/^\s*q\s*=/.test(x));const n=v?Number(v.split('=')[1]):1;q.set(name,Number.isFinite(n)&&n>=0&&n<=1?n:0);}
  const score=k=>q.get(k)??q.get('*')??0;
  const b=score('br'),g=score('gzip'),identity=q.get('identity')??(q.get('*')===0?0:1);
  if(b>0&&b>=g)return ['br',br];if(g>0)return ['gzip',gzip];if(identity>0)return [null,plain];return [null,null];
 }
 return (req,res)=>{const [encoding,body]=enc(req.headers['accept-encoding']);const headers={'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer','Vary':'Accept-Encoding'};
  if(!body){res.writeHead(406,headers);return res.end();}
  if(encoding)headers['Content-Encoding']=encoding;headers['Content-Length']=String(body.length);res.writeHead(200,headers);return res.end(body);
 };
}
