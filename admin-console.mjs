import {liveOperationsSQL} from './live-operations.mjs';
import {referralHolds,releaseReferral} from './referral-protection.mjs';
import {restrictionList,restrictionCommand} from './account-restrictions.mjs';
import {promoList,promoDetail,promoCommand} from './promo-management.mjs';
import {playerDirectory,playerDetail} from './player-management.mjs';
import {fraudSQL,recordReview} from './fraud-review.mjs';
import {integritySQL,systemReport} from './system-integrity.mjs';
import {economySQL,economyScenarios} from './economy-analytics.mjs';
// Read-only operational console. Authentication is the existing verified Telegram session.
// Explicit operator allowlist, disabled by default. Never trust client-supplied IDs.
export function adminIds(csv=''){
 const ids=csv.split(',').map(x=>x.trim()).filter(Boolean);
 if(ids.some(x=>!/^\d{1,16}$/.test(x)||!Number.isSafeInteger(Number(x))||Number(x)<=0))throw Error('Invalid ADMIN_TELEGRAM_IDS');
 return new Set(ids);
}
export const overviewSQL=`WITH recent AS (
 SELECT player_id,action,created_at FROM magical_seal.actions WHERE created_at>=now()-interval '24 hours'
), counts AS (
 SELECT player_id,
 count(*) FILTER(WHERE action='referral_registration' AND created_at>=now()-interval '1 hour') AS referrals_hour,
 count(*) FILTER(WHERE action='referral_registration') AS referrals_day,
 count(*) FILTER(WHERE action='referral_level10' AND created_at>=now()-interval '1 hour') AS level10_hour,
 count(*) FILTER(WHERE action='seal_generation_staging' AND created_at>=now()-interval '1 hour') AS generations_hour
 FROM recent GROUP BY player_id
), flags AS (
 SELECT player_id,referrals_hour,referrals_day,level10_hour,generations_hour
 FROM counts WHERE referrals_hour>=10 OR referrals_day>=30 OR level10_hour>=10 OR generations_hour>=600
), ranked AS (
 SELECT * FROM flags ORDER BY referrals_hour DESC,referrals_day DESC,level10_hour DESC,generations_hour DESC,player_id LIMIT 50
)
SELECT jsonb_build_object(
 'as_of',now(),
 'players',(SELECT count(*) FROM magical_seal.players),
 'new_players_24h',(SELECT count(*) FROM magical_seal.players WHERE created_at>=now()-interval '24 hours'),
 'active_players_24h',(SELECT count(DISTINCT player_id) FROM recent),
 'valid_session_players',(SELECT count(DISTINCT player_id) FROM magical_seal.sessions WHERE expires_at>now()),
 'spheres_supply',(SELECT coalesce(sum(spheres),0)::text FROM magical_seal.players),
 'seal_units_supply',(SELECT coalesce(sum(seal_units),0)::text FROM magical_seal.players),
 'generations_24h',(SELECT count(*) FROM recent WHERE action='seal_generation_staging'),
 'referral_registrations_24h',(SELECT count(*) FROM recent WHERE action='referral_registration'),
 'referral_level10_24h',(SELECT count(*) FROM recent WHERE action='referral_level10'),
 'active_listings',(SELECT count(*) FROM magical_seal.market_listings WHERE status='active'),
 'flagged_accounts',(SELECT count(*) FROM flags),
 'review',coalesce((SELECT jsonb_agg(to_jsonb(r) ORDER BY referrals_hour DESC,referrals_day DESC,level10_hour DESC,generations_hour DESC,player_id) FROM ranked r),'[]'::jsonb)
) AS result`;
export function adminConsole(pool,ids,{now=Date.now,cacheMs=15000}={}){
 let cached=null,pending=null;
 async function permitted(uid){
  if(!ids.size||!uid)return false;
  const r=await pool.query('SELECT telegram_id::text AS telegram_id FROM magical_seal.players WHERE id=$1',[uid]);
  return ids.has(r.rows[0]?.telegram_id);
 }
 async function overview(uid){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  if(cached&&now()-cached.at<cacheMs)return cached.data;
  if(pending)return pending;
  pending=(async()=>{const r=await pool.query({text:overviewSQL,query_timeout:5000});const data=r.rows[0]?.result;if(!data)throw Error('Overview unavailable');cached={at:now(),data};return data;})();
  try{return await pending;}finally{pending=null;}
 }
 let economyCached=null,economyPending=null;
 async function economy(uid){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  if(economyCached&&now()-economyCached.at<60000)return economyCached.data;
  if(economyPending)return economyPending;
  economyPending=(async()=>{const r=await pool.query({text:economySQL,query_timeout:8000});const data=r.rows[0]?.result;if(!data)throw Error('Economy unavailable');const report={...data,scenarios:economyScenarios()};economyCached={at:now(),data:report};return report;})();
  try{return await economyPending;}finally{economyPending=null;}
 }
 let systemCached=null,systemPending=null;
 async function system(uid){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  if(systemCached&&now()-systemCached.at<60000)return systemCached.data;
  if(systemPending)return systemPending;
  systemPending=(async()=>{const r=await pool.query({text:integritySQL,query_timeout:8000});const data=r.rows[0]?.result;if(!data)throw Error('System report unavailable');const report=systemReport(data,pool,process.uptime);systemCached={at:now(),data:report};return report;})();
  try{return await systemPending;}finally{systemPending=null;}
 }
 async function fraud(uid){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  const r=await pool.query({text:fraudSQL,query_timeout:8000});if(!r.rows[0]?.result)throw Error('Review unavailable');return r.rows[0].result;
 }
 async function review(uid,body){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  return recordReview(pool,uid,body);
 }
 async function players(uid,body){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  return playerDirectory(pool,body);
 }
 async function player(uid,body){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  const r=await playerDetail(pool,body);if(r.player)r.player.admin_protected=ids.has(r.player.telegram_id);return r;
 }
 async function promos(uid,body){if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return promoList(pool,body);}
 async function promo(uid,body){if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return promoDetail(pool,body);}
 async function promoWrite(uid,body){if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return promoCommand(pool,uid,body);}
 async function restrictions(uid,body){if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return restrictionList(pool,body);}
 async function restrictionWrite(uid,body){if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return restrictionCommand(pool,uid,ids,body);}
 async function referralPending(uid,body){if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return referralHolds(pool,body);}
 async function referralRelease(uid,body){if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});return releaseReferral(pool,uid,body);}
 let liveCached=null,livePending=null;
 async function live(uid){
  if(!await permitted(uid))throw Object.assign(Error('Forbidden'),{code:'MS_FORBIDDEN'});
  if(liveCached&&now()-liveCached.at<60000)return liveCached.data;
  if(livePending)return livePending;
  livePending=(async()=>{const r=await pool.query({text:liveOperationsSQL,query_timeout:8000});const data=r.rows[0]?.result;if(!data)throw Error('Live operations unavailable');liveCached={at:now(),data};return data;})();
  try{return await livePending;}finally{livePending=null;}
 }
 return {permitted,overview,economy,system,fraud,review,players,player,promos,promo,promoWrite,restrictions,restrictionWrite,referralPending,referralRelease,live};
}
