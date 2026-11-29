'use strict';
// Trusted backend only. playerId must come from verified authentication, never request body.
const w=require('./Magical_Seal_v93_0_5_2_World_Engine.cjs');
const {fresh,transition}=require('./Magical_Seal_v93_0_5_3_Secure_Exploration.cjs');
const {settle}=require('./Magical_Seal_v93_0_5_4_Discoveries.cjs');
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function input(a){if(!a||typeof a!=='object')throw Error('invalid action');switch(a.type){case 'move':if(!Number.isInteger(a.direction)||a.direction<0||a.direction>3)break;return {type:a.type,direction:a.direction};case 'travel':if(!Number.isInteger(a.cell)||a.cell<0||a.cell>=1000000)break;return {type:a.type,cell:a.cell};case 'openDoor':case 'activateFate':return {type:a.type};}throw Error('invalid action');}
function inventoryItem(name){const ids={'Figure Cases':'figure_case','Rune Chests':'rune_chest','Chrono Crystals':'chrono_crystal'};if(!Object.hasOwn(ids,name))throw Error('unknown inventory reward');return ids[name];}
function plan(state,a,now,visitedCount=state.visited.length){const r=transition(state,a,now,visitedCount);const reward=r.state.pending?settle(r.state):null;return {state:reward?reward.state:r.state,delta:reward?reward.delta:{},discovery:reward?reward.result:null,spent:r.spent};}
// All cells reachable within 12 unit steps lie inside this Manhattan diamond.
// Only inscription discovery needs this extra membership information.
function visitCandidates(cell,a){const cells=new Set([w.N-1,cell]);const target=a.type==='move'?w.neighbor(cell,a.direction):a.type==='travel'?a.cell:-1;if(target>=0){cells.add(target);if(a.type==='move'&&w.event(target)==='inscription'){const x=target%1000,y=Math.floor(target/1000);for(let dy=-12;dy<=12;dy++)for(let dx=-(12-Math.abs(dy));dx<=12-Math.abs(dy);dx++){const xx=x+dx,yy=y+dy;if(xx>=0&&xx<1000&&yy>=0&&yy<1000)cells.add(yy*1000+xx);}}}return [...cells];}
async function execute(pool,playerId,requestId,action){if(!uuid.test(playerId)||!uuid.test(requestId))throw Error('invalid identity');const a=input(action),c=await pool.connect();const q=(s,p)=>c.query(s,p);try{await q('BEGIN');const p=(await q('SELECT id FROM magical_seal.players WHERE id=$1 FOR UPDATE',[playerId])).rows[0];if(!p)throw Error('unknown player');const old=(await q('SELECT action,input,result FROM magical_seal.actions WHERE player_id=$1 AND request_id=$2',[playerId,requestId])).rows[0];if(old){if(old.action!=='aporia_explore'||Object.keys(a).some(k=>old.input[k]!==a[k])||Object.keys(old.input).length!==Object.keys(a).length)throw Error('request conflict');await q('COMMIT');return old.result;}
await q('SELECT magical_seal.aporia_init($1)',[playerId]);
const row=(await q(`SELECT '{"opened":[],"keys":[],"pending":null}'::jsonb || s.state || jsonb_build_object('cell',s.cell,'daily',r.daily,'bonus',r.bonus,'paid',r.paid,'fates',r.fates,'activeFate',r.active_fate,'nextAt',floor(extract(epoch FROM r.next_at)*1000)::bigint) AS state,world_version FROM magical_seal.aporia_state s JOIN magical_seal.aporia_reserve r USING(player_id) WHERE s.player_id=$1`,[playerId])).rows[0];
if(!row||row.world_version!==1||!row.state)throw Error('APORIA state unavailable or world mismatch');
const s=row.state;if(Object.hasOwn(s,"claims")||Object.hasOwn(s,"trace"))throw Error("APORIA duplicate history");s.trace=[];s.claims=[];if(!Number.isInteger(s.cell)||s.cell<0||s.cell>=w.N)throw Error('APORIA state inconsistent');
const candidates=visitCandidates(s.cell,a);
const visited=(await q('SELECT cell FROM magical_seal.aporia_visited WHERE player_id=$1 AND world_version=1 AND cell=ANY($2::integer[]) ORDER BY cell',[playerId,candidates])).rows.map(v=>v.cell);
const count=Number((await q('SELECT count(*) AS count FROM (SELECT 1 FROM magical_seal.aporia_visited WHERE player_id=$1 AND world_version=1 LIMIT 2000) q',[playerId])).rows[0].count);
if(!Number.isInteger(count)||count<1||count>2000||!visited.includes(s.cell)||!visited.includes(w.N-1))throw Error('APORIA visited state inconsistent');
s.visited=visited;
const now=Number((await q('SELECT floor(extract(epoch from clock_timestamp())*1000)::bigint AS ms')).rows[0].ms);
const r=plan(s,a,now,count),d=r.delta;
const added=r.state.visited.slice(s.visited.length);
for(const cell of added)await q('INSERT INTO magical_seal.aporia_visited(player_id,world_version,cell) VALUES($1,1,$2)',[playerId,cell]);
await q('UPDATE magical_seal.aporia_reserve SET daily=$2,bonus=$3,paid=$4,fates=$5,active_fate=$6,next_at=to_timestamp($7::double precision/1000) WHERE player_id=$1',[playerId,r.state.daily,r.state.bonus,r.state.paid,r.state.fates,r.state.activeFate,r.state.nextAt]);
for(const edge of r.state.trace){const [lo,hi]=edge.split(':').map(Number);await q('INSERT INTO magical_seal.aporia_trace(player_id,world_version,cell_a,cell_b) VALUES($1,1,$2,$3) ON CONFLICT DO NOTHING',[playerId,lo,hi]);}
if(r.discovery)await q('INSERT INTO magical_seal.aporia_claims(player_id,world_version,cell,reward) VALUES($1,1,$2,$3::jsonb)',[playerId,r.discovery.cell,JSON.stringify(r.discovery)]);
for(const [name,n] of Object.entries(d)){if(!Number.isSafeInteger(n)||n<0)throw Error('invalid reward');if(name==='Spheres'||name==='XP')continue;await q('INSERT INTO magical_seal.inventory(player_id,item,quantity) VALUES($1,$2,$3) ON CONFLICT(player_id,item) DO UPDATE SET quantity=magical_seal.inventory.quantity+EXCLUDED.quantity',[playerId,inventoryItem(name),n]);}
if(r.discovery?.core)await q('INSERT INTO magical_seal.cores(player_id,name,stage) VALUES($1,$2,$3) ON CONFLICT(player_id,name) DO UPDATE SET stage=greatest(magical_seal.cores.stage,EXCLUDED.stage)',[playerId,r.discovery.core,r.discovery.stage]);
const balances=(await q('UPDATE magical_seal.players SET spheres=spheres+$2,total_xp=total_xp+$3,octagram=octagram OR $4,revision=revision+1 WHERE id=$1 RETURNING spheres::text,seal_units::text,total_xp::text,revision::text,octagram',[playerId,d.Spheres||0,d.XP||0,!!r.state.octagram])).rows[0];
const stored={...r.state};for(const k of ['cell','visited','daily','bonus','paid','fates','activeFate','nextAt','trace','claims'])delete stored[k];
await q('INSERT INTO magical_seal.aporia_state(player_id,world_version,cell,state) VALUES($1,1,$2,$3::jsonb) ON CONFLICT(player_id) DO UPDATE SET cell=EXCLUDED.cell,state=EXCLUDED.state',[playerId,r.state.cell,JSON.stringify(stored)]);
const result={requestId,visited_added:added,world_version:1,cell:r.state.cell,spent:r.spent,discovery:r.discovery,delta:d,balances,reserve:{daily:r.state.daily,bonus:r.state.bonus,paid:r.state.paid,fates:r.state.fates,activeFate:r.state.activeFate,nextAt:r.state.nextAt}};
await q('INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES($1,$2,\'aporia_explore\',$3::jsonb,$4::jsonb)',[playerId,requestId,JSON.stringify(a),JSON.stringify(result)]);if(d.Spheres)await q('INSERT INTO magical_seal.ledger(player_id,request_id,currency,delta,balance_after) VALUES($1,$2,\'SPHERES\',$3,$4)',[playerId,requestId,d.Spheres,balances.spheres]);await q('COMMIT');return result;}catch(e){try{await q('ROLLBACK')}catch{}throw e;}finally{c.release();}}
module.exports={execute,plan,input,inventoryItem,visitCandidates};
