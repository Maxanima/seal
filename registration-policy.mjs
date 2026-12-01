// Startup configuration only; independent of the existing full-access beta allowlist.
// No player data, database writes or public invitation tokens.
export function registrationPolicy(mode='open',csv=''){
 if(!['open','invite','paused'].includes(mode))throw Error('Invalid REGISTRATION_MODE');
 if(typeof csv!=='string')throw Error('Invalid REGISTRATION_TELEGRAM_IDS');
 const values=csv.split(',').map(x=>x.trim()).filter(Boolean);
 if(values.some(x=>!/^\d{1,16}$/.test(x)||!Number.isSafeInteger(Number(x))||Number(x)<=0)||values.length>10000)throw Error('Invalid REGISTRATION_TELEGRAM_IDS');
 const ids=new Set(values.map(x=>String(Number(x))));
 if(mode==='invite'&&!ids.size)throw Error('Invite mode requires approved Telegram numeric IDs');
 return Object.freeze({mode,allows:id=>mode==='open'||(mode==='invite'&&ids.has(id)),report:()=>({mode,approved_count:mode==='invite'?ids.size:0,existing_accounts_allowed:true})});
}
