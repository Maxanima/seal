import {test} from 'node:test';import assert from 'node:assert/strict';import {createHmac} from 'node:crypto';import {verifyTelegram,createTelegramLogin} from './Magical_Seal_v93_1_Telegram_Auth.mjs';
const token='test-only',now=1800000000;
function signed(user={id:123456789},date=now){const p=new URLSearchParams({user:JSON.stringify(user),auth_date:String(date),query_id:'test'});const key=createHmac('sha256','WebAppData').update(token).digest();p.set('hash',createHmac('sha256',key).update([...p].sort().map(([k,v])=>`${k}=${v}`).join('\n')).digest('hex'));return p.toString();}
const verify=s=>verifyTelegram(s,token,{now});
test('valid identity',()=>assert.equal(verify(signed()).telegramId,'123456789'));
test('tampered user',()=>{const p=new URLSearchParams(signed());p.set('user','{"id":999}');assert.throws(()=>verify(p.toString()));});
test('expired',()=>assert.throws(()=>verify(signed(undefined,now-301))));
test('future',()=>assert.throws(()=>verify(signed(undefined,now+31))));
test('duplicate',()=>assert.throws(()=>verify(signed()+'&auth_date='+now)));
test('invalid ID',()=>assert.throws(()=>verify(signed({id:-1}))));
test('wrong token',()=>assert.throws(()=>verifyTelegram(signed(),'wrong',{now})));
test('missing provider',()=>assert.throws(()=>createTelegramLogin({botToken:token})));
