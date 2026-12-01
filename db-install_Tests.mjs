import {test} from 'node:test';import assert from 'node:assert/strict';import {loadPlan,unwrap,install} from './db-install.mjs';
const plan=loadPlan();
test('all listed migrations and five rollback smoke files have validated outer transactions',()=>{assert.equal(plan.migrations.length,51);assert.equal(plan.smokes.length,5);assert.throws(()=>unwrap('BEGIN;\nCOMMIT;\nCOMMIT;','COMMIT'));assert.throws(()=>unwrap('SELECT 1;','COMMIT'));});
function mock({existing=false,fail=null}={}){const calls=[];return {calls,async query(s){calls.push(s);if(s===fail)throw Error('simulated failure');return {rows:[{present:existing}]};}};}
const small={migrations:[{name:'one',sql:'migration1'},{name:'two',sql:'migration2'}],smokes:[{name:'smoke',sql:'smoke1'}]};
test('single atomic commit after rollback of smoke fixtures',async()=>{const c=mock();await install(c,small,()=>{});assert.deepEqual(c.calls.slice(-5),['SAVEPOINT smoke','smoke1','ROLLBACK TO SAVEPOINT smoke','RELEASE SAVEPOINT smoke','COMMIT']);assert.equal(c.calls.filter(x=>x==='COMMIT').length,1);});
for(const fail of ['migration2','smoke1'])test('no commit on '+fail,async()=>{const c=mock({fail});await assert.rejects(install(c,small,()=>{}));assert.equal(c.calls.at(-1),'ROLLBACK');assert.ok(!c.calls.includes('COMMIT'));});
test('refuse existing schema without running migrations',async()=>{const c=mock({existing:true});await assert.rejects(install(c,small,()=>{}),/Schema exists/);assert.ok(!c.calls.includes('migration1'));assert.equal(c.calls.at(-1),'ROLLBACK');});
