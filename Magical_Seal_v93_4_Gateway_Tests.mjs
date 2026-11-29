import {test} from 'node:test';import assert from 'node:assert/strict';import {createGateway} from './Magical_Seal_v93_4_Gateway.mjs';
const uid='12345678-1234-1234-1234-123456789abc',token='a'.repeat(43);const setup=()=>{const calls=[];return {calls,g:createGateway({rpc:async(n,a)=>{calls.push([n,a]);return n==='session_lookup'?uid:a;}})}};
test('snapshot ignores forged identity',async()=>{const {g}=setup();assert.deepEqual(await g.dispatch('/snapshot',token,{uid:'fake'}),{uid});});
test('action uses session identity and request',async()=>{const {g}=setup();assert.deepEqual(await g.dispatch('/action',token,{uid:'fake',request:uid,action:'mine'}),{uid,p_request:uid,p_action:'mine',p_args:{}});});
test('reject arbitrary currency action',async()=>{const {g}=setup();await assert.rejects(g.dispatch('/action',token,{request:uid,action:'apply_currency_action'}));});
test('reject malformed session',async()=>{const {g,calls}=setup();await assert.rejects(g.dispatch('/snapshot','bad'));assert.equal(calls.length,0);});
test('market uses session identity',async()=>{const {g}=setup();assert.equal((await g.dispatch('/market',token,{op:'catalog',player:'fake'})).p_player,uid);});
