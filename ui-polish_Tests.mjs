import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('./index.html',import.meta.url),'utf8');
test('all 25 achievements have unique vector icons and chest types differ',()=>{
 const defs=html.match(/const ACHIEVEMENTS=\[[\s\S]*?\n\];/)[0],paths=JSON.parse(html.match(/const ACHIEVEMENT_PATHS=(\{[^\n]+\});/)[1]),ids=[...defs.matchAll(/id:'(ach_[^']+)'/g)].map(x=>x[1]);
 assert.equal(ids.length,25);assert.ok(ids.every(id=>paths[id]));assert.equal(new Set(Object.values(paths)).size,25);
 const art=new Function(html.match(/^function chestArt\([^\n]+/m)[0]+';return chestArt')();
 assert.notEqual(art('rune'),art('figure'));assert.match(art('rune'),/#DB89FF/);assert.match(art('figure'),/#00D4FF/);assert.ok(!html.includes('📦'));
});
test('badge persists on relogin, isolates accounts and saves unequip',()=>{
 const store=html.match(/^ function storePreferences\(\)\{[^\n]+/m)[0],restore=html.match(/^ function restorePreferences\(\)\{[^\n]+/m)[0];
 new Function('assert',"let uid='a',profileLoadedFor=null,equippedBadgeId='first',soundEnabled=true,sealGraphicsMode='lite',sealLastFrame=100;const resizeCanvas=()=>{};const ARCANE_BADGES=[{id:'first'}],feedbackPrefs={volume:35,mode:'rare',haptic:true},mem=new Map(),localStorage={setItem:(k,v)=>mem.set(k,v),getItem:k=>mem.get(k)},preferencesKey=()=>uid,updateSoundToggle=()=>{};"+store+'\n'+restore+"\nstorePreferences();equippedBadgeId=null;restorePreferences();assert.equal(equippedBadgeId,'first');assert.equal(sealGraphicsMode,'lite');assert.equal(sealLastFrame,null);uid='b';restorePreferences();assert.equal(equippedBadgeId,null);assert.equal(sealGraphicsMode,'standard');uid='a';restorePreferences();assert.equal(equippedBadgeId,'first');assert.equal(sealGraphicsMode,'lite');equippedBadgeId=null;storePreferences();profileLoadedFor=null;restorePreferences();assert.equal(equippedBadgeId,null);")(assert);
});