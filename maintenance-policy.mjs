// Deploy-time control. Only explicitly classified non-gameplay routes remain available.
const available=new Set(['/login','/snapshot','/logout','/account/sessions','/account/revoke-others','/aporia/map','/announcements','/support/list','/support/counts','/support/detail','/support/seen','/support/write','/admin/support/list','/admin/support/counts','/admin/support/detail','/admin/support/write','/admin/announcements','/admin/announcement-history','/admin/announcement-write','/admin/overview','/admin/economy','/admin/payments','/admin/system','/admin/fraud','/admin/players','/admin/player','/admin/promos','/admin/promo','/admin/restrictions','/admin/referral-pending','/admin/live']);
export function maintenancePolicy(mode='off'){
 if(!['off','on'].includes(mode))throw Error('Invalid MAINTENANCE_MODE (expected off or on)');
 const active=mode==='on';
 return Object.freeze({active,report:()=>({active}),allows:(path,body)=>!active||available.has(path)||(path==='/action'&&body?.action==='ranking')||(path==='/market'&&body?.op==='catalog')});
}
export function maintenanceError(){return Object.assign(Error('Scheduled maintenance. Gameplay temporarily paused.'),{code:'MS_MAINTENANCE'});}
