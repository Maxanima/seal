from playwright.sync_api import sync_playwright
from pathlib import Path
import json,uuid,os
html=Path(__file__).with_name('index.html').read_text(); uid=str(uuid.uuid4());figs=[dict(id=str(uuid.uuid4()),shape=s,color=c,size=170,speed=3,direction=1,mastery_xp=0) for s,c in zip(['circle','triangle','compass','star'],['#39FF14','#00FFCC','#00E5FF','#FFD300'])]
snap=dict(spheres='100',seal_units='0',total_xp='122500',revision='1',octagram=False,figures=figs+[dict(figs[0],id=str(uuid.uuid4()),shape='diamond')],cores=[dict(name='Genesis',stage=1,mastery_xp=100,color_level=1,equipped=False)],inventory={'figure_case':'10','rune_chest':'3'},pending_rewards=[],lifetime={'progress':{'lq1':50,'lq7':5},'claimed':[]},rituals=dict(day='2026-11-29',week='2026-11-23',progress={'dq1':0,'dq2':0,'dq3':0,'wq1':0,'wq2':0,'wq3':0,'wq4':0},claimed=[],unlocked=True),daily_seal=dict(shapes=['circle','circle','circle','triangle'],completed=False),stats=dict(total=0,rare=0,mythic=0,legendary=0,ethereal=0),mining={},streak={},milestones=[],unlocks=[],runes=[],boosters=[],protocol=[],aporia={},aporia_records=[])
snap['aporia']={'cell':999999,'visited':[999999],'trace':[],'daily':5,'bonus':0,'paid':0,'fates':0,'activeFate':0,'nextAt':int(__import__('time').time()*1000)+10800000,'opened':[],'keys':[]}
snap['referral']={'invited':4,'active':2,'mining_bonus':2,'reached_level10':1,'link':'https://t.me/testbot/game?startapp=ref_123'}
snap['move_shop']={'packs':[{'moves':15,'stars':32}],'orders':[]}
snap['checkout_enabled']=True
snap['sphere_shop']=[{'pack':10,'amount':12}]
with sync_playwright() as p:
 engine=os.getenv('MS_BROWSER_ENGINE','chromium');browser=getattr(p,engine).launch(**({'args':['--no-sandbox']} if engine=='chromium' else {}));page=browser.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True,device_scale_factor=3);errs=[];calls=[];page.on('pageerror',lambda e:errs.append(str(e)))
 def route(r):
  url=r.request.url
  if url=='http://127.0.0.1:8765/':return r.fulfill(status=200,content_type='text/html',body=html)
  if url.startswith('https://telegram.org/'):return r.fulfill(status=200,content_type='application/javascript',body="window.Telegram={WebApp:{initData:'mock',initDataUnsafe:{user:{id:1,first_name:'Test'}},openInvoice:()=>{},ready:()=>{},expand:()=>{}}};")
  if url.startswith('http://127.0.0.1:8765/'):
   path=url.split('127.0.0.1:8765')[1]; b=r.request.post_data_json or {};calls.append((path,b))
   if path=='/snapshot': data=snap
   elif path=='/login':data={'account':{'player_id':uid},'session':{'token':'x'*43}}
   elif path=='/action':
    if b['action']=='generate':snap['spheres']='99';snap['stats']['total']=1;data={'figures':figs,'classification':{'rarity':'common'}}
    elif b['action']=='mine':snap['seal_units']='1000000000';snap['mining']={'total_mines':1};data={'ok':True}
    elif b['action']=='core':snap['cores'][0]['equipped']=True;data={'ok':True}
    else:data={'ok':True}
   elif path=='/aporia':data={'cell':999998};snap['aporia']={'cell':999998,'visited':[999999,999998],'trace':['999998:999999'],'daily':4,'nextAt':1796000000000,'opened':[],'keys':[]}
   elif path=='/market':data={'rows':[],'next_offset':None}
   else:data={}
   return r.fulfill(status=200,content_type='application/json',body=json.dumps(data))
  return r.abort()
 page.route('**/*',route);#page.add_init_script(f"sessionStorage.setItem('ms935:session',JSON.stringify({{uid:'{uid}',token:'{'x'*43}',telegram:'1'}}));")
 mock=f"""<script>window.Telegram={{WebApp:{{initData:'mock',initDataUnsafe:{{user:{{id:1,first_name:'Test'}}}},openInvoice:(url,cb)=>{{window._invoice=url;cb?.('paid');}},openTelegramLink:url=>{{window._share=url;}},ready:()=>{{}},expand:()=>{{}}}}}};sessionStorage.setItem('ms935:session',JSON.stringify({{uid:'{uid}',token:'{'x'*43}',telegram:'1'}}));localStorage.setItem('ms935:pending:{uid}','{{damaged');window._snap={json.dumps(snap)};window._calls=[];window.fetch=async(path,opts)=>{{const b=JSON.parse(opts?.body||'{{}}');_calls.push([path,b]);let data={{ok:true}};if(path==='/snapshot')data=_snap;else if(path==='/action'&&b.action==='ranking')data={{metric:b.args.metric,rows:[{{position:1,name:'Player A',score:'123450000000',is_me:false}},{{position:25,name:'Player B',score:'0',is_me:true}}]}};else if(path==='/action'&&b.action==='lifetime'){{_snap.lifetime.claimed.push(b.args.ritual);_snap.spheres='115';data={{ritual:b.args.ritual}};}}else if(path==='/action'&&b.action==='generate'){{_snap.spheres='99';_snap.stats.total=1;data={{figures:_snap.figures.slice(0,4),classification:{{rarity:'common'}}}};}}else if(path==='/action'&&b.action==='mine'){{_snap.seal_units='1000000000';}}else if(path==='/action'&&b.action==='core')_snap.cores[0].equipped=true;else if(path==='/stars/order'){{data={{invoiceUrl:'https://t.me/$mock'}};_snap.aporia.paid=15;}}else if(path==='/aporia'){{_snap.aporia={{cell:999998,visited:[999999,999998],trace:['999998:999999'],daily:4,nextAt:Date.now()+10800000,opened:[],keys:[],fates:1,paid:15}};data={{cell:999998,discovery:{{cell:999998,event:'fate',outcome:'fate'}}}};}}return {{ok:true,json:async()=>structuredClone(data)}};}};</script>"""
 html=html.replace('<script src="https://telegram.org/js/telegram-web-app.js"></script>',mock)
 # Expose read/test fixture helpers only in this in-memory browser copy, not in production.
 marker=' async function act(action,args={})'
 assert html.count(marker)==1
 html=html.replace(marker,' window._testMutate=mutate;\n'+marker)
 anchor="devStatus('Developer controls ready');"
 assert html.count(anchor)==1
 html=html.replace(anchor,"""window._layoutTest={ready:()=>gameReady,prepare:()=>{sealFigures=figureCollection.slice(0,4).map(f=>({...f,rotation:0}));userRuneSlots=[1,7,13];userRunes=[1,7,13];runesVisible=true;syncRuneVisibility();updateSealSlotsHud();},orbit:()=>sealLayoutCache.orbit,dpr:()=>sealLayoutCache.dpr,mode:()=>sealGraphicsMode,mutate:window._testMutate};"""+anchor)
 page.goto('http://127.0.0.1:8765/',wait_until='domcontentloaded');page.wait_for_timeout(2500);page.evaluate('window.doLogin()');page.wait_for_timeout(1500)
 # Layout checks use the identical authenticated mock setup as the existing smoke test.
 print('BOOT DIAGNOSTICS',engine,json.dumps(page.evaluate("() => ({url:location.origin,helper:!!window._layoutTest,ready:window._layoutTest?.ready(),status:document.getElementById('login-status')?.textContent,session:!!sessionStorage.getItem('ms935:session'),telegram:!!window.Telegram?.WebApp?.initData,calls:(window._calls||[]).map(x=>x[0]),secure:isSecureContext})")),errs,flush=True)
 page.wait_for_function("window._layoutTest?.ready()",timeout=8000)
 # Real origin and real browser storage; the initial damaged record must not break login.
 result=page.evaluate("""async () => {const k=Object.keys(localStorage).find(k=>k.startsWith('ms935:pending:'));let rejected='';const n=_calls.length;try{await _layoutTest.mutate('/action',{request:crypto.randomUUID(),action:'mine',args:{}});}catch(e){rejected=e.message;}return {raw:localStorage.getItem(k),rejected,requests:_calls.length-n,locks:typeof navigator.locks?.request==='function',uuid:typeof crypto.randomUUID==='function'};}""")
 assert result['raw']=='{damaged' and result['requests']==0 and ('damaged' in result['rejected'] or 'Web Locks' in result['rejected']),result
 assert result['uuid'],result
 print('REAL STORAGE LOGIN/RECOVERY',engine,result,flush=True)
 # Remove only the synthetic fixture, never actual player recovery data.
 page.evaluate("() => Object.keys(localStorage).filter(k=>k.startsWith('ms935:pending:')).forEach(k=>localStorage.removeItem(k))")
 missing=page.evaluate("""async () => {const d=Object.getOwnPropertyDescriptor(navigator,'locks');Object.defineProperty(navigator,'locks',{configurable:true,value:undefined});const n=_calls.length;let error='';try{await _layoutTest.mutate('/action',{request:crypto.randomUUID(),action:'mine',args:{}});}catch(e){error=e.message;}finally{if(d)Object.defineProperty(navigator,'locks',d);else delete navigator.locks;}return {error,requests:_calls.length-n};}""")
 assert 'Web Locks' in missing['error'] and missing['requests']==0,missing
 print('MISSING WEB LOCKS PASS',engine,flush=True)
 page.evaluate("""() => {
   document.getElementById('onboarding-overlay').style.setProperty('display','none','important');
   window._layoutTest.prepare();
   document.getElementById('info-label-text').textContent='LongPlayerNameForLayoutTest';
   document.getElementById('sphere-count').textContent='1000000';
   document.getElementById('seal-amount').textContent='1000000.000';
 }""")
 for width,height in [(320,568),(360,640),(390,844),(430,932),(844,390),(768,1024)]:
  page.set_viewport_size({'width':width,'height':height});page.wait_for_timeout(350)
  page.evaluate("""() => {document.getElementById('daily-modal-overlay')?.classList.remove('open');document.getElementById('daily-modal-overlay')?.classList.remove('show');window._layoutTest.prepare();}""");page.wait_for_timeout(150)
  page.wait_for_function("""() => {const stage=document.getElementById('canvas-wrap').getBoundingClientRect();return !window._layoutTest.orbit()||[...document.querySelectorAll('.rune-slot-el.filled')].every(e=>{const r=e.getBoundingClientRect();return r.left>=stage.left-1&&r.top>=stage.top-1&&r.right<=stage.right+1&&r.bottom<=stage.bottom+1;});}""",timeout=3000)
  box=page.evaluate("""() => {const rect=id=>{const r=document.getElementById(id).getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height,b:r.bottom,r:r.right};};return {hud:rect('top-bar'),stage:rect('canvas-wrap'),nav:rect('bottom-nav'),canvas:rect('sealCanvas'),slots:rect('seal-slots-hud'),runes:[...document.querySelectorAll('.rune-slot-el.filled')].map(e=>{const r=e.getBoundingClientRect();return {x:r.x,y:r.y,b:r.bottom,r:r.right};}),orbit:window._layoutTest.orbit()};}""")
  print('GEOMETRY',width,height,json.dumps(box),flush=True)
  assert box['hud']['r']<=width+1,box
  assert box['hud']['b']<=box['stage']['y']+1,box
  assert box['stage']['b']<=box['slots']['y']+1,box
  assert box['slots']['b']<=box['nav']['y']+1,box
  assert box['nav']['b']<=height+1,box
  assert box['canvas']['w']<=box['stage']['w']+1 and box['canvas']['h']<=box['stage']['h']+1,box
  if box['orbit']:
   assert len(box['runes'])==3,box
   for r in box['runes']: assert r['x']>=box['stage']['x']-1 and r['y']>=box['stage']['y']-1 and r['b']<=box['stage']['b']+1 and r['r']<=box['stage']['r']+1,(r,box)
  if engine=='chromium' and width in (320,390):
   import base64
   print('STAGE19_SCREENSHOT_'+str(width)+' '+base64.b64encode(page.screenshot(type='jpeg',quality=55,scale='css')).decode(),flush=True)
  for panel in ['shop-panel','collection-panel','profile-panel','quests-panel','lb-panel']:
   page.evaluate("(id)=>window.openPanel(id)",panel)
   # Wait for the actual panel to settle inside the same strict viewport bounds.
   page.wait_for_function("""({id,w,h}) => {const r=document.querySelector('#'+id+' .panel')?.getBoundingClientRect();return r&&r.width>0&&r.height>0&&r.x>=-1&&r.y>=-1&&r.right<=w+1&&r.bottom<=h+1;}""",arg={'id':panel,'w':width,'h':height},timeout=3000)
   b=page.locator('#'+panel+' .panel').bounding_box()
   assert b and b['x']>=-1 and b['y']>=-1 and b['x']+b['width']<=width+1 and b['y']+b['height']<=height+1,(panel,b,width,height)
   page.evaluate("(id)=>window.closePanel(id)",panel)
  assert not errs,errs
  print('PASS VIEWPORT',width,height,flush=True)
 page.evaluate("window.openPanel('profile-panel')")
 page.locator('[aria-controls=profile-page-settings]').click()
 assert not page.get_by_text('Developer tools',exact=True).is_visible()
 assert not page.get_by_text('Device Compatibility',exact=True).is_visible()
 page.get_by_text('Graphics',exact=True).click()
 page.get_by_role('button',name='Seal graphics: Standard').click()
 assert page.get_by_role('button',name='Seal graphics: Lite').is_visible()
 assert page.evaluate('_layoutTest.mode()')=='lite' and page.evaluate('_layoutTest.dpr()')<=1.5
 page.get_by_role('button',name='Seal graphics: Lite').click()
 assert page.evaluate('_layoutTest.mode()')=='standard' and page.evaluate('_layoutTest.dpr()')==3
 page.evaluate("window._snap.admin_access=true;Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click()")
 page.get_by_text('Device Compatibility',exact=True).click()
 page.get_by_role('button',name='Check this device').click()
 assert page.get_by_text('Recovery storage: available',exact=False).is_visible()
 page.evaluate("window._snap.admin_access=false;Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click()")
 page.get_by_text('Device Compatibility',exact=True).wait_for(state='hidden')
 assert not page.get_by_text('Developer tools',exact=True).is_visible()
 assert not errs,errs
 print('DEVICE COMPATIBILITY AND LITE GRAPHICS PASS',engine,flush=True)
 browser.close()
