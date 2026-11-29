import {createHash} from 'node:crypto';
const validKey=k=>/^[a-z][a-z0-9_]{0,63}$/.test(k)&&!['constructor','prototype'].includes(k);
const validHash=h=>typeof h==='string'&&/^[0-9a-f]{64}$/.test(h);
const plain=o=>o!==null&&typeof o==='object'&&!Array.isArray(o);
export function snapshotDelta(snapshot,body){
 if(body?.snapshot_protocol!==1||!plain(snapshot))return snapshot;
 const keys=Object.keys(snapshot);
 if(keys.length>128||!keys.every(validKey))return snapshot;
 const supplied=body.known;
 const known=plain(supplied)&&Object.keys(supplied).length<=128&&Object.entries(supplied).every(([k,v])=>validKey(k)&&validHash(v))?supplied:{};
 const hashes={},changed={};
 for(const k of keys){const h=createHash('sha256').update(JSON.stringify(snapshot[k])).digest('hex');hashes[k]=h;if(!Object.hasOwn(known,k)||known[k]!==h)changed[k]=snapshot[k];}
 return {snapshot_protocol:1,hashes,changed};
}
