import {test} from 'node:test';import assert from 'node:assert/strict';import {createSessions} from './Magical_Seal_v93_1_2_Sessions.mjs';
function fixture(){const m=new Map();return {m,s:createSessions({insert:async(u,h,t)=>m.set(h,{u,t}),lookup:async h=>m.get(h)?.u,revoke:async h=>m.delete(h)})};}
test('issue and authenticate',async()=>{const {s,m}=fixture();const a=await s.issueSession('a');assert.equal(await s.authenticate(a.token),'a');assert(!m.has(a.token));});
test('distinct tokens and accounts',async()=>{const {s}=fixture();const a=await s.issueSession('a'),b=await s.issueSession('b');assert.notEqual(a.token,b.token);assert.equal(await s.authenticate(b.token),'b');});
test('revocation',async()=>{const {s}=fixture();const a=await s.issueSession('a');await s.revoke(a.token);await assert.rejects(s.authenticate(a.token));});
test('invalid token',async()=>{const {s}=fixture();await assert.rejects(s.authenticate('x'));await assert.rejects(s.authenticate('A'.repeat(43)));});
