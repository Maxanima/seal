// Only the existing bot may be configured; never discard pending updates or replace a different endpoint.
export async function configurePaymentWebhook(telegram,{origin,secret,repair=false,log=console.log}){
 const expected=origin+'/stars/webhook';
 const info=await telegram.call('getWebhookInfo',{});
 if(!info||typeof info.url!=='string')throw Error('Invalid webhook info');
 const summary=i=>({expectedURL:i.url===expected,configured:!!i.url,pending:Number(i.pending_update_count)||0,hasError:!!i.last_error_message,allowsPayment:!Array.isArray(i.allowed_updates)||i.allowed_updates.length===0||i.allowed_updates.includes('pre_checkout_query')&&i.allowed_updates.includes('message')});
 log({event:'stars_webhook_before',...summary(info)});
 if(!repair)return summary(info);
 if(info.url&&info.url!==expected){log({event:'stars_webhook_conflict',configured:true});return summary(info);}
 // Keep existing filters plus payment events. An empty array preserves Telegram default update types.
 const allowed=Array.isArray(info.allowed_updates)&&info.allowed_updates.length?[...new Set([...info.allowed_updates,'pre_checkout_query','message'])]:[];
 if(!/^[A-Za-z0-9_-]{1,256}$/.test(secret))throw Error('Invalid webhook secret format');
 const ok=await telegram.call('setWebhook',{url:expected,secret_token:secret,allowed_updates:allowed,drop_pending_updates:false});
 if(ok!==true)throw Error('Webhook setup failed');
 const result=summary(await telegram.call('getWebhookInfo',{}));
 log({event:'stars_webhook_after',...result});
 return result;
}
