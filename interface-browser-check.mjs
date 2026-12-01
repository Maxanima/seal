import {chromium} from 'playwright';
import {createServer} from 'node:http';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
const html=readFileSync(new URL('./index.html',import.meta.url));
const server=createServer((req,res)=>{res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});res.end(html);});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const browser=await chromium.launch({headless:true});
try{
 for(const [width,height,dpr] of [[320,568,2],[360,640,2],[390,844,3],[430,932,3],[844,390,2],[768,1024,2]]){
  const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:dpr});
  const errors=[];page.on('pageerror',e=>errors.push(e.message));
  await page.route('**/*',route=>route.request().url().startsWith('http://127.0.0.1:')?route.continue():route.abort());
  await page.goto('http://127.0.0.1:'+server.address().port+'/?demo=1');
  await page.waitForFunction(()=>typeof window.openPanel==='function'&&typeof sealLayout==='function');
  // Test synthetic local-only view state, never hit real services.
  await page.evaluate(()=>{for(const id of ['login-overlay','loading-screen','onboarding-overlay']){const e=document.getElementById(id);if(e)e.style.setProperty('display','none','important');}level=60;onboardingDone=true;gameReady=true;sealFigures=[{type:'triangle',color:'#00E5FF',speed:.003,direction:1,rotation:0},{type:'circle',color:'#FFD300',speed:.001,direction:-1,rotation:0},{type:'star',color:'#8A2BE2',speed:.005,direction:1,rotation:0},{type:'diamond',color:'#FF1744',speed:.003,direction:-1,rotation:0}];userRuneSlots=[1,7,13];userRunes=[1,7,13];runesVisible=true;syncRuneVisibility();updateSealSlotsHud();});
  await page.waitForTimeout(400);
  const box=await page.evaluate(()=>{const rect=id=>{const r=document.getElementById(id).getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height,b:r.bottom,r:r.right};};return {hud:rect('top-bar'),stage:rect('canvas-wrap'),nav:rect('bottom-nav'),canvas:rect('sealCanvas'),slots:rect('seal-slots-hud'),runes:[...document.querySelectorAll('.rune-slot-el.filled')].map(e=>{const r=e.getBoundingClientRect();return {x:r.x,y:r.y,b:r.bottom,r:r.right};}),orbit:sealLayoutCache.orbit};});
  assert.ok(box.hud.r<=width+1,'HUD overflow');assert.ok(box.hud.b<=box.stage.y+1,'HUD over stage');
  assert.ok(box.stage.b<=box.slots.y+1,'stage over slots');assert.ok(box.slots.b<=box.nav.y+1,'slots over nav');
  assert.ok(box.nav.b<=height+1,'nav overflow');assert.ok(box.canvas.w<=box.stage.w+1&&box.canvas.h<=box.stage.h+1,'canvas clipped');
  if(box.orbit)for(const r of box.runes)assert.ok(r.x>=box.stage.x-1&&r.y>=box.stage.y-1&&r.b<=box.stage.b+1&&r.r<=box.stage.r+1,'rune overflow');
  for(const id of ['shop-panel','collection-panel','profile-panel','quests-panel','lb-panel']){
   await page.evaluate(id=>{openPanel(id)},id);await page.waitForTimeout(320);
   const b=await page.locator('#'+id+' .panel').boundingBox();assert.ok(b&&b.x>=-1&&b.y>=-1&&b.x+b.width<=width+1&&b.y+b.height<=height+1,id+' bounds');
   await page.evaluate(id=>closePanel(id),id);
  }
  assert.deepEqual(errors,[],width+'x'+height+' runtime errors');
  console.log('PASS',width,height,dpr);
  await page.close();
 }
}finally{await browser.close();await new Promise(r=>server.close(r));}
