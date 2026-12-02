import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {contactConfig,contactDetails} from './public-contact.mjs';
import {buildApp} from './app.mjs';
test('public contact defaults to honest unconfigured state and escapes operator text',()=>{
 assert.match(contactDetails(contactConfig()),/has not yet been configured/);
 assert.doesNotMatch(contactDetails(contactConfig()),/mailto:/);
 const configured=contactConfig({operator:'Example & <Co>',email:'help+beta@example.invalid'});
 const html=contactDetails(configured);
 assert.match(html,/Example &amp; &lt;Co&gt;/);assert.match(html,/href="mailto:help\+beta@example\.invalid"/);
 assert.doesNotMatch(html,/<Co>/);
});
test('malformed public contact metadata fails closed without printing supplied values',()=>{
 for(const email of ['a@x','a@example.invalid?subject=x','a@example.invalid\r\nBcc:b@example.invalid','a..b@example.invalid','a@-bad.invalid','a@bad-.invalid','a@x.invalid" onclick="x','javascript:alert(1)','a@'+ 'x'.repeat(64)+'.invalid']){
  assert.throws(()=>contactConfig({email}),{message:'Invalid PUBLIC_SUPPORT_EMAIL'});
 }
 assert.throws(()=>contactConfig({operator:'test\noperator'}),{message:'Invalid PUBLIC_OPERATOR_NAME'});
 assert.throws(()=>contactConfig({operator:'x'.repeat(161)}),{message:'Invalid PUBLIC_OPERATOR_NAME'});
});
test('contact and linked notices are public even during maintenance and without a database',async()=>{
 const app=buildApp({pool:{query:()=>assert.fail('public contact must not query database')},botToken:'fake',origin:'https://game.example',contact:contactConfig({operator:'Test <Operator>',email:'support@example.invalid',address:'1 Synthetic Road, Example City'}),maintenance:{active:true,allows:()=>false,report:()=>({active:true})},log:()=>{}});
 await new Promise(r=>app.listen(0,'127.0.0.1',r));try{
  const base='http://127.0.0.1:'+app.address().port;
  const r=await fetch(base+'/contact?source=login');assert.equal(r.status,200);assert.match(r.headers.get('content-type'),/^text\/html/);assert.equal(r.headers.get('cache-control'),'no-store');assert.match(r.headers.get('x-robots-tag'),/noindex/);assert.match(r.headers.get('x-robots-tag'),/nosnippet/);
  const html=await r.text();assert.match(html,/Test &lt;Operator&gt;/);assert.match(html,/name="robots" content="noindex, nofollow, noarchive, nosnippet"/);assert.match(html,/1 Synthetic Road, Example City/);assert.doesNotMatch(await (await fetch(base+'/')).text(),/1 Synthetic Road, Example City/);assert.doesNotMatch(await (await fetch(base+'/terms')).text(),/1 Synthetic Road, Example City/);assert.match(html,/mailto:support@example\.invalid/);assert.doesNotMatch(html,/<script|<iframe|<img|<link\b|<form|CONTACT_DETAILS/i);
  for(const p of ['/privacy','/terms','/'])assert.match(await (await fetch(base+p)).text(),/href="\/contact"/);
  assert.equal((await fetch(base+'/contact',{method:'POST',headers:{'content-type':'application/json'},body:'{}'})).status,404);
 }finally{await new Promise(r=>app.close(r));}
});
test('login and Settings include safe navigation to external-game contact',()=>{
 const html=readFileSync(new URL('./index.html',import.meta.url),'utf8');
 const login=html.slice(html.indexOf('id="login-overlay"'),html.indexOf('id="sync-indicator"'));
 assert.match(login,/href="\/contact" target="_blank" rel="noopener noreferrer"/);
 assert.match(html,/publicContactLink\.href='\/contact'/);assert.match(html,/publicContactLink\.rel='noopener noreferrer'/);
});
