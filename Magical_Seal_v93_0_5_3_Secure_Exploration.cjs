'use strict';
// Server-only transition engine. Persist state and request result atomically under player lock.
const w=require('./Magical_Seal_v93_0_5_2_World_Engine.cjs');
const DAY=86400000, START=w.N-1, doors=new Map(w.pairs.map(x=>[x.door,x]));
const capacity=n=>n>=2000?20:n>=500?15:n>=100?10:n>=25?7:5;
function fresh(now){return {cell:START,visited:[START],trace:[],opened:[],keys:[],daily:5,bonus:0,paid:0,fates:0,activeFate:0,nextAt:now+DAY,pending:null};}
function refresh(s,now,visitedCount=s.visited.length){const cap=capacity(visitedCount);while(s.nextAt<=now&&s.daily<cap){s.daily=Math.min(cap,s.daily+5);s.nextAt+=DAY;}if(s.nextAt<=now&&s.daily>=cap)s.nextAt=now+DAY;}
function canPass(s,p,d){if(!w.dirs(p).includes(d))return false;const q=w.neighbor(p,d),a=doors.get(p),b=doors.get(q);return (!a||s.opened.includes(p)||q===a.entrance)&&(!b||s.opened.includes(q)||p===b.entrance);}
function consume(s,now,visitedCount=s.visited.length){if(s.activeFate>0){s.activeFate--;return 'fate';}if(s.daily>0){if(s.daily>=capacity(visitedCount))s.nextAt=now+DAY;s.daily--;return 'daily';}if(s.bonus>0){s.bonus--;return 'bonus';}if(s.paid>0){s.paid--;return 'paid';}throw Error('no moves');}
function transition(state,action,now,visitedCount=state.visited.length){if(!Number.isSafeInteger(now)||now<0)throw Error('invalid server time');const s=structuredClone(state);if(s.pending)throw Error('discovery settlement required');refresh(s,now,visitedCount);let spent=null;
 switch(action.type){
 case 'move': {const d=action.direction;if(!Number.isInteger(d)||d<0||d>3||!canPass(s,s.cell,d))throw Error('blocked passage');const p=s.cell,q=w.neighbor(p,d),isNew=!s.visited.includes(q);if(isNew)spent=consume(s,now,visitedCount);s.cell=q;const edge=[Math.min(p,q),Math.max(p,q)].join(':');if(!s.trace.includes(edge))s.trace.push(edge);if(isNew){s.visited.push(q);const e=w.event(q);if(e==='key')s.keys.push(w.keyMap.get(q).name);else if(e==='trap')s.cell=START;else if(q===0||(e&&!['gate','portal'].includes(e)))s.pending={cell:q,event:q===0?'finalReward':e};}break;}
 case 'openDoor': {const a=doors.get(s.cell);if(!a||s.opened.includes(s.cell))throw Error('door unavailable');const i=s.keys.indexOf(a.name);if(i<0)throw Error('matching key required');s.keys.splice(i,1);s.opened.push(s.cell);break;}
 case 'travel': {const q=action.cell;if(!Number.isInteger(q)||q<0||q>=w.N||q===s.cell||!s.visited.includes(s.cell)||!s.visited.includes(q)||w.event(s.cell)!=='portal'||w.event(q)!=='portal')throw Error('portal unavailable');s.cell=q;break;}
 case 'activateFate':if(s.fates<1||s.activeFate)throw Error('fate unavailable');s.fates--;s.activeFate=3;break;
 default:throw Error('unknown action');}
 return {state:s,spent};}
module.exports={fresh,transition,canPass,capacity,refresh};
