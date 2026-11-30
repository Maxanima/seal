import {test} from 'node:test';
import assert from 'node:assert/strict';
import {betaAccess} from './beta-access.mjs';
test('open beta ignores historical allowlist',()=>{assert.equal(betaAccess(),null);assert.equal(betaAccess('open','123'),null);});
test('closed beta is explicit and fails closed',()=>{assert.deepEqual([...betaAccess('closed','123,456')],['123','456']);assert.throws(()=>betaAccess('closed',''));assert.throws(()=>betaAccess('closed','invalid'));assert.throws(()=>betaAccess('typo','123'));});
