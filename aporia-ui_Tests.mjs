import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import world from './Magical_Seal_v93_0_5_2_World_Engine.cjs';
import engine from './Magical_Seal_v93_0_5_3_Secure_Exploration.cjs';
const html=readFileSync(new URL('./index.html',import.meta.url),'utf8');
const source=JSON.parse(html.match(/const APORIA_SOURCE=("(?:\\.|[^"\\])*");/)[1]);
test('APORIA v1 count matches the deterministic world',()=>{
 let n=4;for(let p=0;p<world.N;p++){const e=world.event(p);if(!world.orbMap.has(p)&&e&&!['portal','gate','trap'].includes(e))n++;}
 assert.equal(n,Number(source.match(/WORLD_V1_FIND_COUNT=(\d+)/)[1]));
});
test('new cells cost a seal, explored cells are free, refill stays three hours',()=>{
 const now=100000000,f=engine.fresh(now),d=world.dirs(f.cell)[0];
 const m=engine.transition(f,{type:'move',direction:d},now);
 assert.equal(m.spent,'daily');assert.equal(m.state.daily,4);
 const back=engine.transition({...m.state,pending:null},{type:'move',direction:(d+2)%4},now);
 assert.equal(back.spent,null);assert.equal(back.state.daily,4);
 f.daily=0;engine.refresh(f,now+10800000,2000);assert.equal(f.daily,20);
});
test('embedded APORIA script syntax',()=>{for(const x of source.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script>/gi))assert.doesNotThrow(()=>new Function(x[1]));});
test('recovery replays original request and uses refresh lock',async()=>{
 const functions=html.match(/window\.msServerAporiaRefresh=async\(\)=>\{[^\n]+/)[0]+'\n'+html.match(/window\.msServerAporiaRecover=async\(\)=>\{[^\n]+/)[0];
 await new Function('assert','return (async()=>{const window={msServerAporiaState:()=>({confirmed:true})};let inFlight=false,aporiaOpening=false;const p={path:"/aporia",b:{request:"original",action:{type:"move",direction:0}}};let pending=p,calls=[];const readPending=()=>pending;const mutate=async(path,b)=>{calls.push([path,b]);pending=null;};const refresh=async(full)=>{assert.ok(inFlight&&full);calls.push("refresh")};'+functions+';const result=await window.msServerAporiaRecover();assert.ok(result.confirmed);assert.equal(calls[0][1],p.b);assert.equal(calls[1],"refresh");assert.equal(inFlight,false);pending={path:"/action",b:{}};await assert.rejects(window.msServerAporiaRecover(),/Profile first/);})()')(assert);
});
