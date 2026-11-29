// Also embedded in index.html so the original single-file client remains deployable.
export function mergeSnapshot(reply,base,known){
 const plain=o=>o!==null&&typeof o==='object'&&!Array.isArray(o);
 const safe=k=>/^[a-z][a-z0-9_]{0,63}$/.test(k)&&!['constructor','prototype'].includes(k);
 if(!plain(reply))throw Error('Invalid snapshot');
 if(reply.snapshot_protocol!==1)return {snapshot:reply,hashes:{}};
 if(!plain(reply.hashes)||!plain(reply.changed))throw Error('Invalid delta');
 const keys=Object.keys(reply.hashes),next={};
 if(keys.length>128||!keys.every(k=>safe(k)&&typeof reply.hashes[k]==='string'&&/^[0-9a-f]{64}$/.test(reply.hashes[k]))||!Object.keys(reply.changed).every(k=>Object.hasOwn(reply.hashes,k)))throw Error('Invalid delta manifest');
 for(const k of keys){if(Object.hasOwn(reply.changed,k))next[k]=reply.changed[k];else if(base&&Object.hasOwn(base,k)&&Object.hasOwn(known,k)&&known[k]===reply.hashes[k])next[k]=base[k];else throw Error('Missing delta base');}
 if(!Object.hasOwn(next,'revision'))throw Error('Missing revision');
 return {snapshot:next,hashes:reply.hashes};
}
