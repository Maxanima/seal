import {randomBytes,createHash} from 'node:crypto';
const digest=t=>createHash('sha256').update(t).digest('hex');
// Server-only opaque sessions. Repository must use the accompanying SQL functions.
export function createSessions(repo,{ttl=86400}={}){
 if(!Number.isInteger(ttl)||ttl<60||ttl>86400)throw Error('Invalid TTL');
 return {
 async issueSession(uid){const token=randomBytes(32).toString('base64url');await repo.insert(uid,digest(token),ttl);return {token,expires_in:ttl};},
 async authenticate(token){if(typeof token!=='string'||!/^[A-Za-z0-9_-]{43}$/.test(token))throw Error('Unauthorized');const uid=await repo.lookup(digest(token));if(!uid)throw Error('Unauthorized');return uid;},
 async revoke(token){if(typeof token!=='string'||!/^[A-Za-z0-9_-]{43}$/.test(token))throw Error('Unauthorized');await repo.revoke(digest(token));}
 };
}
