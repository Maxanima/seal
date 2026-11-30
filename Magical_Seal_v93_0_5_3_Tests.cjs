const assert=require('node:assert/strict'),w=require('./Magical_Seal_v93_0_5_2_World_Engine.cjs'),e=require('./Magical_Seal_v93_0_5_3_Secure_Exploration.cjs');const t=1000000000;let n=0;function test(name,f){f();n++;console.log('PASS',name)}const move=(s,d,time=t)=>e.transition(s,{type:'move',direction:d},time);const start=e.fresh(t),d=w.dirs(start.cell)[0],q=w.neighbor(start.cell,d);
test('new cell costs one; input unchanged',()=>{let r=move(start,d);assert.equal(r.state.daily,4);assert.equal(start.daily,5);assert.equal(r.state.visited.length,2)});
test('revisit free',()=>{let s=move(start,d).state;s.pending=null;assert.equal(move(s,(d+2)%4).state.daily,4)});
test('invalid direction',()=>assert.throws(()=>move(start,4)));
test('no moves',()=>assert.throws(()=>move({...start,daily:0},d)));
test('fate priority',()=>assert.equal(move({...start,activeFate:3},d).state.activeFate,2));
test('bonus priority',()=>assert.equal(move({...start,daily:0,bonus:2,paid:2},d).spent,'bonus'));
test('paid fallback',()=>assert.equal(move({...start,daily:0,paid:2},d).spent,'paid'));
test('daily refresh',()=>assert.equal(move({...start,daily:0},d,t+10800000).state.daily,4));
test('all gates block interior and allow retreat',()=>{for(const a of w.pairs){let s={...start,cell:a.door};for(const d of w.dirs(a.door))assert.equal(e.canPass(s,a.door,d),w.neighbor(a.door,d)===a.entrance)}});
test('matching key opens gate once',()=>{let a=w.pairs[0],s={...start,cell:a.door,keys:[a.name]};let r=e.transition(s,{type:'openDoor'},t).state;assert.equal(r.keys.length,0);assert.equal(r.daily,5);assert.throws(()=>e.transition(r,{type:'openDoor'},t));assert.ok(w.dirs(a.door).every(d=>e.canPass(r,a.door,d)))});
test('wrong key rejected',()=>assert.throws(()=>e.transition({...start,cell:w.pairs[0].door,keys:['Celestial']},{type:'openDoor'},t)));
test('portal travel only visited',()=>{let p=[];for(let i=1;i<w.N&&p.length<2;i++)if(w.event(i)==='portal')p.push(i);let s={...start,cell:p[0],visited:[...start.visited,...p]};let r=e.transition(s,{type:'travel',cell:p[1]},t).state;assert.equal(r.cell,p[1]);assert.equal(r.daily,5);assert.deepEqual(r.trace,[]);assert.throws(()=>e.transition({...s,visited:[p[0]]},{type:'travel',cell:p[1]},t))});
test('pending discovery blocks further moves',()=>assert.throws(()=>move({...start,pending:{cell:q,event:'cache'}},d)));
test('fate activation',()=>{let s=e.transition({...start,fates:1},{type:'activateFate'},t).state;assert.equal(s.activeFate,3);assert.equal(s.fates,0)});

test('three-hour full refill for every capacity; bonus and paid preserved',()=>{for(const n of [1,25,100,500,2000]){const s=e.fresh(t);s.daily=1;s.bonus=9;s.paid=12;e.refresh(s,t+10800000-1,n);assert.equal(s.daily,1);e.refresh(s,t+10800000,n);assert.equal(s.daily,e.capacity(n));assert.equal(s.bonus,9);assert.equal(s.paid,12);assert.equal(s.nextAt,t+21600000);e.refresh(s,t+10800000,n);assert.equal(s.daily,e.capacity(n));}});

console.log(n+' tests passed');
