import test from 'node:test';
import assert from 'node:assert/strict';
import {paymentSupportMessage} from './payment-support.mjs';
import {buildApp} from './app.mjs';
const message={chat:{type:'private',id:123},from:{id:123},text:'/paysupport'};
test('payment support accepts private commands only',()=>{
 assert.equal(paymentSupportMessage({message}),true);
 assert.equal(paymentSupportMessage({message:{...message,text:'/paysupport@MagicalSealBot'}}),true);
 for(const m of [{...message,text:'/paysupport extra'},{...message,chat:{id:123,type:'group'}},{...message,from:{id:456}},{...message,text:'/start'}])assert.equal(paymentSupportMessage({message:m}),false);
 assert.equal(paymentSupportMessage({}),false);
});
test('payment support requires webhook secret, works with checkout disabled and sends no payment',async()=>{
 const calls=[];
 const app=buildApp({pool:{query:async()=>assert.fail('unexpected SQL')},botToken:'fake',origin:'https://game.example',webhookSecret:'secret',telegram:{call:async(method,body)=>{calls.push([method,body]);return true;}},checkoutEnabled:false,log:()=>{}});
 await new Promise(r=>app.listen(0,'127.0.0.1',r));
 const url='http://127.0.0.1:'+app.address().port+'/stars/webhook';
 const send=(secret,body)=>fetch(url,{method:'POST',headers:{'content-type':'application/json','x-telegram-bot-api-secret-token':secret},body:JSON.stringify(body)});
 try{assert.equal((await send('wrong',{message})).status,401);assert.equal(calls.length,0);assert.equal((await send('secret',{message})).status,200);assert.equal(calls.length,1);assert.equal(calls[0][0],'sendMessage');assert.equal(calls[0][1].chat_id,123);assert.match(calls[0][1].text,/Support/);assert.match(calls[0][1].text,/https:\/\/game.example\/contact/);}finally{await new Promise(r=>app.close(r));}
});
