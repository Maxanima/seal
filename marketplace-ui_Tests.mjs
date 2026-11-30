import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('./index.html',import.meta.url),'utf8');
const funcs=['marketMoney','marketQuote','marketSameFigure','marketBuyBlock'].map(n=>html.match(new RegExp('function '+n+'\\([^\\n]*\\)\\{[^\\n]*\\}'))[0]).join('\n');
const {marketMoney,marketQuote,marketBuyBlock}=new Function(funcs+';return {marketMoney,marketQuote,marketBuyBlock};')();
test('10001 exact listing quotes, fee conservation and price limits',()=>{
 for(let i=100n;i<=10100n;i++){const q=marketQuote(marketMoney(i*1000000n));assert.equal(BigInt(q.units),i*1000000n);assert.equal(BigInt(q.feeUnits),(i*1000000n+19n)/20n);assert.equal(BigInt(q.netUnits)+BigInt(q.feeUnits),BigInt(q.units));}
 assert.equal(marketQuote('1000000').units,'10000000000000000');for(const bad of ['0.0099','1000000.0001','1.00001','1e3','-2','NaN',''])assert.equal(marketQuote(bad),null);
});
test('purchase guard mirrors balance, duplicates and octagram restrictions',()=>{
 const f={shape:'circle',color:'#00E5FF',size:110,speed:1,direction:1},a={seal_units:'100000000',figures:[],octagram:false};
 assert.equal(marketBuyBlock(f,'100000000',a),'');assert.equal(marketBuyBlock(f,'100000001',a),'Insufficient SEAL');
 assert.equal(marketBuyBlock(f,'100000000',{...a,figures:[{...f,size:'110',speed:'1',direction:'1'}]}),'Already in your collection');
 assert.equal(marketBuyBlock({...f,shape:'octagram'},'100000000',a),'Octagram not unlocked');
});
