import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('./index.html',import.meta.url),'utf8');
const pick=pattern=>{const result=html.match(pattern)?.[0];assert.ok(result,'Missing source '+pattern);return result;};
const defs=pick(/const RUNES=\[[\s\S]*?\n\];/);
const syn=pick(/const RUNE_SYNERGIES=\[[\s\S]*?\n\];/);
const caps=pick(/const RUNE_CAPS=\{[^\n]+\};/);
const one=name=>pick(new RegExp('function '+name+'\\([^\\n]*\\)\\{[^\\n]*\\}'));
const helpers=[one('validRuneSlots'),one('getBonus'),pick(/function getSynergyBonus\(effect\)\{[\s\S]*?\n\}/),one('getDiscount'),one('sphereShopPrice'),one('runeEconomySummary'),one('boosterClock')].join('\n');
test('all 988 possible rune sets match current server formula; exact price rounding and unlock',()=>{
 const create=new Function('assert',defs+'\n'+syn+'\n'+caps+'\n'+helpers+`
 let level=2;const DISCOVERY_LEVELS={runes:2};let userRunes=RUNES.map(r=>r.id),userRuneSlots=[];
 let combinations=0;const effects=['sealBonus','xpBonus','sphereBonus','miningYield','sphereClick','shopDiscount'],caps=[12,12,30,12,6,12];
 function visit(ids){userRuneSlots=ids;
 const expected=effects.map((k,e)=>{let v=0;for(const i of ids){if((i-1)%6!==e)continue;const t=Math.floor((i-1)/6)+1;v+=e===2?5*t:e===4?t:2*t;}
 if(e===0&&ids.includes(1)&&ids.includes(7))v++;if(e===3&&ids.includes(4)&&ids.includes(10))v++;if(e===5&&ids.includes(6)&&ids.includes(18))v++;return Math.min(v,caps[e]);});
 effects.forEach((k,i)=>assert.equal(Math.round(getBonus(k)*100),expected[i],k+' '+ids));
 const a=runeEconomySummary();assert.ok(Math.abs(a.expectedCost-(100-expected[2]-expected[4])/100)<1e-9);
 assert.equal(a.casePrice,Math.floor((15*(100-expected[5])+50)/100));
 assert.equal(a.xpPrice,Math.floor((10*(100-expected[5])+50)/100));combinations++;
 if(ids.length<3)for(let i=(ids.at(-1)||0)+1;i<=18;i++)visit([...ids,i]);}
 visit([]);assert.equal(combinations,988);level=1;userRuneSlots=[1,7,13];assert.equal(getBonus('sealBonus'),0);
 assert.equal(boosterClock(600),'10:00');assert.equal(boosterClock(1),'00:01');`);
 create(assert);
});
test('booster button recovers on expiry, tracks available balance and allows other booster',()=>{
 const source=pick(/function updateBoosterShop\(now=Date\.now\(\)\)\{[\s\S]*?\n\}/);
 new Function('assert',source+'\n'+one('boosterClock')+'\n'+one('sphereShopPrice')+`
 const BOOSTERS=[{id:'double_seal',price:15},{id:'xp_rush',price:10}];const getDiscount=()=>.12;
 let spheres=15,activeBoosters={double_seal:{end:1600}};
 const buttons=BOOSTERS.map(b=>({dataset:{booster:b.id},textContent:'',disabled:false}));
 const document={querySelectorAll:()=>buttons};updateBoosterShop(1000);
 assert.equal(buttons[0].disabled,true);assert.equal(buttons[0].textContent,'Active · 00:01');
 assert.equal(buttons[1].disabled,false);updateBoosterShop(1600);
 assert.equal(buttons[0].disabled,false);assert.equal(buttons[0].textContent,'Activate');
 spheres=0;updateBoosterShop(1700);assert.equal(buttons[0].disabled,true);
 assert.equal(buttons[0].textContent,'Need 13 Spheres');assert.equal(buttons[1].textContent,'Need 9 Spheres');`)(assert);
});
test('inline browser scripts parse',()=>{
 for(const [,attrs,script] of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)){
  if(/\bsrc\s*=/.test(attrs)||/type=["']module/.test(attrs)||!script.trim())continue;
  assert.doesNotThrow(()=>new Function(script));
 }
});
