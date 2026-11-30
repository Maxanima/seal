// Open beta accepts any correctly signed Telegram account. Closed mode is opt-in.
export function betaAccess(mode='open',csv=''){
 if(mode==='open')return null;
 if(mode!=='closed')throw Error('Invalid BETA_ACCESS_MODE');
 const ids=csv.split(',').map(x=>x.trim()).filter(Boolean);
 if(!ids.length||ids.some(x=>!/^\d{1,16}$/.test(x)||!Number.isSafeInteger(Number(x))||Number(x)<=0))throw Error('Set BETA_TELEGRAM_IDS to approved Telegram numeric IDs in closed mode');
 return new Set(ids);
}
