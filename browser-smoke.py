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
 browser=p.chromium.launch(args=['--no-sandbox']);page=browser.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);errs=[];calls=[];page.on('pageerror',lambda e:errs.append(str(e)))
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
 mock=f"""<script>window.Telegram={{WebApp:{{initData:'mock',initDataUnsafe:{{user:{{id:1,first_name:'Test'}}}},openInvoice:(url,cb)=>{{window._invoice=url;cb?.('paid');}},openTelegramLink:url=>{{window._share=url;}},ready:()=>{{}},expand:()=>{{}}}}}};const makeStorage=()=>{{const m=new Map();return {{getItem:k=>m.get(k)||null,setItem:(k,v)=>m.set(k,String(v)),removeItem:k=>m.delete(k)}}}};Object.defineProperty(window,'sessionStorage',{{value:makeStorage()}});Object.defineProperty(window,'localStorage',{{value:makeStorage()}});Object.defineProperty(navigator,'locks',{{value:{{request:async(k,f)=>f()}}}});if(!crypto.randomUUID)crypto.randomUUID=()=> '00000000-0000-4000-8000-000000000001';sessionStorage.setItem('ms935:session',JSON.stringify({{uid:'{uid}',token:'{'x'*43}',telegram:'1'}}));window._snap={json.dumps(snap)};window._calls=[];window.fetch=async(path,opts)=>{{const b=JSON.parse(opts?.body||'{{}}');_calls.push([path,b]);let data={{ok:true}};if(path==='/snapshot')data=_snap;else if(path==='/action'&&b.action==='ranking')data={{metric:b.args.metric,rows:[{{position:1,name:'Player A',score:'123450000000',is_me:false}},{{position:25,name:'Player B',score:'0',is_me:true}}]}};else if(path==='/action'&&b.action==='lifetime'){{_snap.lifetime.claimed.push(b.args.ritual);_snap.spheres='115';data={{ritual:b.args.ritual}};}}else if(path==='/action'&&b.action==='generate'){{_snap.spheres='99';_snap.stats.total=1;data={{figures:_snap.figures.slice(0,4),classification:{{rarity:'common'}}}};}}else if(path==='/action'&&b.action==='mine'){{_snap.seal_units='1000000000';}}else if(path==='/action'&&b.action==='core')_snap.cores[0].equipped=true;else if(path==='/stars/order'){{data={{invoiceUrl:'https://t.me/$mock'}};_snap.aporia.paid=15;}}else if(path==='/aporia'){{_snap.aporia={{cell:999998,visited:[999999,999998],trace:['999998:999999'],daily:4,nextAt:Date.now()+10800000,opened:[],keys:[],fates:1,paid:15}};data={{cell:999998,discovery:{{cell:999998,event:'fate',outcome:'fate'}}}};}}return {{ok:true,json:async()=>structuredClone(data)}};}};</script>"""
 html=html.replace('<script src="https://telegram.org/js/telegram-web-app.js"></script>',mock);page.set_content(html,wait_until='domcontentloaded');page.wait_for_timeout(2500);page.evaluate('window.doLogin()');page.wait_for_timeout(1500)
 print('login',page.locator('#login-status').inner_text(), 'balance',page.locator('#sphere-count').inner_text(), 'errors',errs)
 page.evaluate("window.openPanel('quests-panel')");page.wait_for_timeout(200);page.evaluate("window.questTab(document.querySelector('#quests-panel .ptab[onclick*=tab-lifetime-q]'),'tab-lifetime-q')");page.wait_for_timeout(200)
 print('lifetime cards',page.locator('#tab-lifetime-q .quest-card').count());assert page.locator('#tab-lifetime-q .quest-card').count()==11
 page.locator('#tab-lifetime-q .qc-claim-btn').first.evaluate('(el)=>el.click()');page.wait_for_timeout(700);assert page.locator('#tab-lifetime-q .quest-done').count()==1;assert page.locator('#sphere-count').inner_text()=='115';print('claim',page.evaluate('window._calls.slice(-3)'))
 page.evaluate("window.openPanel('lb-panel')");page.wait_for_timeout(800);assert page.locator('#lb-list .lb-row').count()==2;assert '25' in page.locator('#lb-list .is-me .lb-rank').inner_text();assert '12.3450' in page.locator('#lb-list .lb-score').first.inner_text();print('ranking',page.locator('#lb-list').inner_text());print('errors',errs);assert not errs,errs
 page.evaluate("document.querySelector('#referral-panel button').click()")
 assert page.evaluate('window._share').startswith('https://t.me/share/url?url=');assert page.locator('#referral-panel .sc-val').all_text_contents()==['4','2','1','+2%','—','—'];print('referral counts and share')
 page.evaluate("window._snap.referral.invited=5;window._snap.referral.reward_spheres='200';window._snap.referral.reward_seal_units='500000';window._snap.referral.recent_rewards=[{action:'referral_registration',currency:'SPHERES',amount:'200',created_at:'2026-11-30T00:00:00Z'}];window._snap.revision='2';window.openPanel('profile-panel');document.querySelector('[aria-controls=profile-page-social]').click()")
 page.wait_for_function("document.querySelector('#referral-panel .sc-val').textContent==='5'");assert page.locator('#referral-panel .sc-val').all_text_contents()==['5','2','1','+2%','200','0.00005'];assert '+200 Spheres' in page.locator('#referral-panel .protocol-row').first.text_content();assert page.locator('#shop-spheres .shop-pack-icon path').count()==6;print('Social auto-refresh, actual reward totals, history and all sphere icons')
 page.evaluate("window.closePanel('profile-panel')")
 page.evaluate("window.setFeedbackPref('volume',35)");assert page.evaluate("JSON.parse(localStorage.getItem('ms937:preferences:"+uid+"')).volume")==35;print('per-account preferences')
 page.evaluate('window.openAporia()');page.wait_for_timeout(1800);f=page.frame_locator('#aporia-frame');f.locator('#shopQuick').evaluate('(el)=>el.click()');page.wait_for_timeout(200);assert '32 Telegram Stars' in f.locator('#journal').inner_text();f.get_by_text('Buy with Telegram Stars',exact=True).evaluate('(el)=>el.click()');page.wait_for_timeout(1000);assert page.evaluate('window._invoice')=='https://t.me/$mock';assert any(x[0]=='/stars/order' and x[1]['product']=='moves' and x[1]['pack']==15 for x in page.evaluate('window._calls'));print('move pack checkout')
 f.locator('#closejournal').evaluate('(el)=>el.click()');f.locator('[data-d]:not([disabled])').first.evaluate('(el)=>el.click()');page.wait_for_timeout(900);assert f.locator('#found').is_visible(),(page.evaluate('window._calls.slice(-5)'),errs,f.locator('#log').inner_text());f.locator('#foundClose').evaluate('(el)=>el.click()');f.locator('#compass').get_by_text('Fate Seal acquired · 3 steps',exact=True).wait_for(state='visible',timeout=6000);f.locator('#compass').wait_for(state='hidden',timeout=6000);assert 'Fate Seals 1' in f.locator('#reserve').inner_text();print('server Fate roulette without local double-credit');print('errors',errs);assert not errs,errs
 # Server archive and retry behavior on original UI; mocked network only.
 page.evaluate("""() => { _snap.gallery=[{request_id:'archive-1',rarity:'rare',created_at:'2026-11-29T00:00:00Z',figures:structuredClone(_snap.figures.slice(0,4))}]; _snap.checkout_enabled=false; _snap.revision='2'; }""")
 page.evaluate("Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click()")
 page.wait_for_timeout(700)
 page.evaluate("window.collectionTab(document.querySelector('[onclick*=col-gallery]'),'col-gallery')")
 page.wait_for_timeout(300)
 assert page.locator('#col-gallery .archive918-card').count()==1,errs
 page.locator('#col-gallery .archive918-card').first.evaluate('(el)=>el.click()');page.wait_for_timeout(300)
 assert page.locator('#seal-viewer-overlay').evaluate("el=>el.classList.contains('open')")
 page.evaluate('window.closeSealViewer()');assert page.locator('#shop-spheres .shop-btn[disabled]').count()==6
 print('server Gallery thumbnail and animated viewer; six paid packs disabled')
 page.evaluate("""() => {const previous=window.fetch; window._attempts=[];window._failure=422;window.fetch=async (path,opts)=>{const b=JSON.parse(opts?.body||'{}');if(path==='/action'&&b.action==='generate'){_attempts.push(b.request);if(_failure)return {ok:false,status:_failure};}return previous(path,opts);};} """)
 page.evaluate('window.msServerTap()');page.wait_for_timeout(400)
 assert page.evaluate("localStorage.getItem('ms935:pending:"+uid+"')") is None
 page.evaluate('window._failure=500;window.msServerTap()');page.wait_for_timeout(400)
 pending=page.evaluate("JSON.parse(localStorage.getItem('ms935:pending:"+uid+"'))");assert pending and pending['b']['action']=='generate'
 page.evaluate("window._failure=0;Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click()")
 page.wait_for_timeout(600)
 assert page.evaluate("localStorage.getItem('ms935:pending:"+uid+"')") is None
 assert page.evaluate('window._attempts.at(-1)')==pending['b']['request'];assert not errs,errs
 print('422 clears outbox; 500 retains request; recovery reuses UUID; no page errors')
 # Maintenance discovered on a mutation: preserve the original UUID, do not retry while paused.
 page.evaluate("""() => {const previous=window.fetch;window._maintenanceAttempts=[];_snap.maintenance={active:true};window.fetch=async(path,opts)=>{const b=JSON.parse(opts?.body||'{}');if(path==='/action'&&b.action==='generate'){_maintenanceAttempts.push(b.request);if(_snap.maintenance.active)return {ok:false,status:503,json:async()=>({code:'MAINTENANCE'}),headers:{get:()=> '60'}};}return previous(path,opts);};}""")
 page.evaluate('window.msServerTap()')
 page.wait_for_function("!document.getElementById('maintenance-banner').hidden")
 pending=page.evaluate("JSON.parse(localStorage.getItem('ms935:pending:"+uid+"'))")
 assert pending and pending['b']['action']=='generate'
 page.evaluate("Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click()")
 page.wait_for_timeout(500)
 assert page.evaluate('window._maintenanceAttempts.length')==1
 assert page.evaluate("JSON.parse(localStorage.getItem('ms935:pending:"+uid+"'))")==pending
 page.evaluate("window._snap.maintenance={active:false};Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click()")
 page.wait_for_function("document.getElementById('maintenance-banner').hidden")
 page.wait_for_function("localStorage.getItem('ms935:pending:"+uid+"')===null")
 assert page.evaluate('window._maintenanceAttempts.at(-1)')==pending['b']['request']
 assert not errs,errs
 print('Maintenance UI PASS: banner, original UUID retained, no replay while paused, recovery after resume')

 # Admin UI is hidden for ordinary accounts; server responses are the only authority.
 admin=page.get_by_role('button',name='Admin Console',exact=True,include_hidden=True)
 assert admin.count()==1 and admin.evaluate("el=>el.hidden && getComputedStyle(el).display==='none'")
 page.evaluate("""() => {const previous=window.fetch;window._snap.admin_access=true;window._snap.revision='3';window.fetch=async(path,opts)=>{if(path==='/admin/overview')return {ok:true,json:async()=>({players:100,new_players_24h:7,active_players_24h:22,valid_session_players:15,spheres_supply:'25000',seal_units_supply:'10000000000',generations_24h:33,referral_registrations_24h:10,referral_level10_24h:1,active_listings:3,flagged_accounts:1,as_of:'2026-11-30T00:00:00Z',review:[{player_id:'<img src=x onerror=alert(1)>',referrals_hour:10,referrals_day:10,level10_hour:0,generations_hour:0}]})};return previous(path,opts);};Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click();}""")
 page.wait_for_function("!Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Admin Console').hidden")
 page.evaluate("""() => {const previous=window.fetch;window.fetch=async(path,opts)=>{if(path==='/admin/live')return {ok:true,json:async()=>({as_of:'2026-11-30T12:00:00Z',today:'2026-11-30',players:100,new_24h:7,active_24h:22,generations_24h:33,spheres_supply:'25000',seal_units_supply:'10000000000',risk_signals:1,escalated_reviews:0,pending_referrals:2,restricted_accounts:0,active_campaigns:1,active_listings:3,days:Array.from({length:30},(_,i)=>({day:'2026-11-'+String(i+1).padStart(2,'0'),registrations:1,active_accounts:2,generations:3,mines:1,referrals:0,sphere_net:'-2',seal_net:'1000000000'}))})};return previous(path,opts);};}""")
 admin.evaluate("(el)=>el.click()")
 page.wait_for_function("document.body.textContent.includes('LIVE OPERATIONS')")
 assert page.get_by_role('img',name='Registrations chart',include_hidden=True).count()==1
 assert page.get_by_text('Period total: 7',exact=True).count()==1
 page.get_by_label('Dashboard period').select_option('30',force=True)
 assert page.get_by_text('Period total: 30',exact=True).count()==1
 page.get_by_label('Dashboard metric').select_option('sphere_net',force=True)
 assert page.get_by_text('Period total: -60',exact=True).count()==1
 print('Live Operations UI: default dashboard, period switch, signed net trend')
 page.evaluate("""() => {const previous=window.fetch;window._lateEconomy=null;window.fetch=async(path,opts)=>{if(path==='/admin/economy'&&window._lateEconomy===null)return new Promise(resolve=>{window._lateEconomy=()=>resolve({ok:true,json:async()=>({as_of:'2026-11-30T12:00:00Z',spheres_supply:'99999',seal_units_supply:'0',periods:[],scenarios:[]})});});return previous(path,opts);};}""")
 page.get_by_role('button',name='Economy Analytics',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("typeof window._lateEconomy==='function'")
 page.get_by_role('button',name='Live Operations',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('LIVE OPERATIONS')")
 page.evaluate("window._lateEconomy()")
 page.wait_for_function("!Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Economy Analytics').disabled")
 assert page.get_by_text('Current Spheres supply · 99999',exact=True).count()==0
 assert page.get_by_text('LIVE OPERATIONS',exact=True).count()==1
 print('Admin navigation: delayed previous response cannot overwrite live dashboard')
 page.get_by_role('button',name='Overview',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Registered players · 100')")
 assert page.get_by_text('Accounts for review · 1',exact=True).count()==1
 assert page.get_by_text('<img src=x onerror=alert(1)>',exact=True).count()==1
 assert page.locator('img[src=x]').count()==0
 page.evaluate("""() => {const previous=window.fetch;window.fetch=async(path,opts)=>{if(path==='/admin/economy')return {ok:true,json:async()=>({as_of:'2026-11-30T00:00:00Z',spheres_supply:'116',seal_units_supply:'2360000000',periods:[{days:1,new_players:2,generations:445,mines:2,totals:[{currency:'SEAL_UNITS',credits:'2360000000',debits:'1000000000',net:'1360000000',market_net:'-500000000'}],sources:[]}],scenarios:[{active:1000,days:30,sphere_net:'-6000',seal_total_units:'66300000000000'}]})};return previous(path,opts);};}""")
 page.get_by_role('button',name='Economy Analytics',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Current Spheres supply · 116')")
 assert page.get_by_text('Net market flow · −0.050',exact=True).count()==1
 assert page.get_by_text('30 days · net Spheres · -6000',exact=True).count()==1
 print('Economy UI: actual balances, signed market flow, model rendered')
 page.evaluate("""() => {const previous=window.fetch;window.fetch=async(path,opts)=>{if(path==='/admin/system')return {ok:true,json:async()=>({as_of:'2026-11-30T00:00:00Z',database_bytes:'20971520',balance_mismatches:0,negative_balances:0,orphan_reservations:0,invalid_listings:0,invalid_reserves:0,expired_sessions:0,process_uptime_seconds:120,pool:{total:4,idle:2,waiting:0},registration:{mode:'invite',approved_count:7,existing_accounts_allowed:true},maintenance:{active:false},runtime:{window_seconds:240,completed:100,success:92,client_error:6,server_error:2,limited:4,busy:1,unavailable:1,disconnected:1,active_responses:2,p95_success_upper_ms:400,p95_success_over_60s:false,rss_bytes:104857600}})};return previous(path,opts);};}""")
 page.get_by_role('button',name='System Health',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Balance reconciliation mismatches · 0')")
 assert page.get_by_text('Database size (MiB) · 20.00',exact=True).count()==1
 assert page.get_by_text('Rate limited (429) · 4 · 4.0%',exact=True).count()==1
 assert page.get_by_text('Server errors (5xx) · 2 · 2.0%',exact=True).count()==1
 assert page.get_by_text('Successful response p95 · ≤ 400 ms',exact=True).count()==1
 assert page.get_by_text('Process RSS (MiB) · 100.0',exact=True).count()==1
 assert page.get_by_text('New player registration · Invite only',exact=True).count()==1
 assert page.get_by_text('Maintenance mode · Off · normal gameplay',exact=True).count()==1
 assert page.get_by_text('Approved Telegram IDs · 7',exact=True).count()==1
 assert page.get_by_text('Existing accounts · Unaffected by registration policy',exact=True).count()==1
 print('System UI: real health metrics and no backup claim')
 page.evaluate("""() => {const previous=window.fetch;window._reviews=[];window.fetch=async(path,opts)=>{if(path==='/admin/fraud')return {ok:true,json:async()=>({as_of:'2026-11-30T00:00:00Z',current_signals:1,queue_total:1,queue:[{player_id:'12345678-1234-1234-1234-123456789def',decision:_reviews.length?'monitor':'unreviewed',referrals_hour:10,referrals_day:10,level10_hour:0,generations_hour:0,promos_day:0,total_xp:'100'}],history:_reviews})};if(path==='/admin/review'){const b=JSON.parse(opts.body);_reviews.push({...b,created_at:'2026-11-30T00:00:00Z'});return {ok:true,json:async()=>({ok:true})};}return previous(path,opts);};}""")
 page.get_by_role('button',name='Anti-Fraud Review',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Current risk signals · 1')")
 page.get_by_label('Review reason').evaluate("(el)=>{el.value='Synthetic review'}")
 page.get_by_role('button',name='Save review decision',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("window._reviews.length===1 && document.body.textContent.includes('monitor · 12345678-1234-1234-1234-123456789def')")
 print('Fraud UI: review saved and queue refreshed')
 page.evaluate("""() => {const previous=window.fetch;const p={player_id:'12345678-1234-1234-1234-123456789def',telegram_id:'930000000002',total_xp:'100',spheres:'100',seal_units:'0',created_at:'2026-11-30T00:00:00Z',figures:4,generations:1,mines:'0',referrals:0,level10_referrals:0,friends:[],operations:[{action:'mining',created_at:'2026-11-30T00:00:00Z',movements:[{currency:'SEAL_UNITS',delta:'1000000000'}]}],reviews:[]};window.fetch=async(path,opts)=>{if(path==='/admin/players')return {ok:true,json:async()=>({players:[p],next_cursor:null})};if(path==='/admin/player')return {ok:true,json:async()=>({player:p})};return previous(path,opts);};}""")
 page.get_by_role('button',name='Player Management',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Player · 12345678-1234-1234-1234-123456789def')")
 page.get_by_role('button',name='View player',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Telegram ID · 930000000002')")
 assert page.get_by_text('Latest 30 operations',exact=True).count()==1
 assert page.get_by_text('Save player review',exact=True).count()==1
 print('Player Management UI: directory and private player details rendered')
 page.evaluate("""() => {const previous=window.fetch;window._promoWrites=[];const p={code:'TEST2026',spheres:100,traversal_seals:0,fate_seals:0,max_uses:100,uses:0,active:true,status:'active',expires_at:null};window.fetch=async(path,opts)=>{if(path==='/admin/promos')return {ok:true,json:async()=>({codes:[p],next_cursor:null})};if(path==='/admin/promo')return {ok:true,json:async()=>({detail:{campaign:p,redemptions:[],history:[]}})};if(path==='/admin/promo-write'){const b=JSON.parse(opts.body);_promoWrites.push(b);return {ok:true,json:async()=>({campaign:p})};}return previous(path,opts);};window.confirm=()=>true;}""")
 page.get_by_role('button',name='Promo Code Management',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('TEST2026')")
 page.get_by_role('button',name='+ Create code',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.locator('.ms-promo-admin').get_by_label('Promo code',exact=True).evaluate("(el)=>{el.value='TEST2026';el.dispatchEvent(new Event('input'))}")
 page.get_by_role('button',name='Create & activate',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("window._promoWrites.length===1 && document.body.textContent.includes('LATEST ACTIVATIONS')")
 assert page.evaluate("window._promoWrites[0].max_uses")==100
 assert page.evaluate("window._promoWrites[0].spheres")==100
 print('Promo UI: campaign creation, reward budget, detail and private history')
 page.evaluate("""() => {const previous=window.fetch;window._blocks=[];const id='12345678-1234-1234-1234-123456789def';window.fetch=async(path,opts)=>{if(path==='/admin/restrictions')return {ok:true,json:async()=>({accounts:[],next_cursor:null})};if(path==='/admin/restriction-write'){_blocks.push(JSON.parse(opts.body));return {ok:true,json:async()=>({active:true})};}if(path==='/admin/player'){const r=await previous(path,opts),data=await r.json();data.player.restriction=_blocks.length?{active:_blocks.at(-1).command==='restrict',until_at:'2026-12-01T00:00:00Z',reason:'Test reason'}:null;data.player.restriction_history=[];return {ok:true,json:async()=>data};}return previous(path,opts);};}""")
 page.get_by_role('button',name='Account Restrictions',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('No active restrictions.')")
 page.get_by_role('button',name='Find player to restrict',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Player · 12345678-1234-1234-1234-123456789def')")
 page.get_by_role('button',name='View player',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('Access · Unrestricted')")
 page.get_by_label('Restriction reason').evaluate("(el)=>el.value='Test reason'")
 page.get_by_role('button',name='Restrict account',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("window._blocks.length===1 && document.body.textContent.includes('Access · Temporarily restricted')")
 page.get_by_label('Restriction reason').evaluate("(el)=>el.value='Review complete'")
 page.get_by_role('button',name='Lift restriction',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("window._blocks.length===2 && document.body.textContent.includes('Access · Unrestricted')")
 print('Restrictions UI: list, confirmation, restrict and lift')
 page.evaluate("""() => {const previous=window.fetch;window._releases=[];const item={friend_id:'12345678-1234-1234-1234-123456789def',sponsor_id:'12345678-1234-1234-1234-123456789abc',reason:'hourly_burst',created_at:'2026-11-30T00:00:00Z',spheres:200};window.fetch=async(path,opts)=>{if(path==='/admin/referral-pending')return {ok:true,json:async()=>({pending_count:_releases.length?0:1,pending_spheres:_releases.length?'0':'200',holds:_releases.length?[]:[item],history:[]})};if(path==='/admin/referral-release'){_releases.push(JSON.parse(opts.body));return {ok:true,json:async()=>({spheres:200})};}return previous(path,opts);};}""")
 page.get_by_role('button',name='Referral Protection',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.textContent.includes('200 SPHERES · PENDING')")
 page.get_by_label('Reward approval reason').evaluate("(el)=>el.value='Checked'")
 page.get_by_role('button',name='Approve 200 Spheres',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("window._releases.length===1 && document.body.textContent.includes('No pending registration rewards.')")
 print('Referral protection UI: pending reward and confirmed approval')

 # News/Support browser lifecycle, isolated mock API (no live posts or accounts).
 page.evaluate("""() => {
 const previous=window.fetch;
 const now='2026-12-01T00:00:00Z',nid='11111111-1111-4111-8111-111111111111',tid='22222222-2222-4222-8222-222222222222';
 window._ops={news:[],ticket:null,messages:[],writes:[],seen:0,failNews:false};
 const o=window._ops;
 window.confirm=()=>true;
 const ok=data=>({ok:true,json:async()=>structuredClone(data)});
 window.fetch=async(path,opts)=>{
  const b=JSON.parse(opts?.body||'{}');
  if(path==='/announcements')return ok({items:o.news.filter(x=>x.status==='published')});
  if(path==='/admin/announcements')return ok({items:o.news,next_offset:null});
  if(path==='/admin/announcement-history')return ok({events:[{command:'publish',actor_id:'operator',created_at:now}]});
  if(path==='/admin/announcement-write'){
   o.writes.push({path,...b});
   if(o.failNews){o.failNews=false;return {ok:false,status:503,headers:new Headers({'Retry-After':'3'})};}
   if(b.command==='create')o.news=[{id:nid,title:b.title,body:b.body,category:b.category,pinned:b.pinned,status:'draft',created_at:now,published_at:null}];
   else {o.news[0].status=b.command==='publish'?'published':'archived';if(b.command==='publish')o.news[0].published_at=now;}
   return ok({item:o.news[0]});
  }
  if(path.startsWith('/support/')||path.startsWith('/admin/support/')){
   const operator=path.startsWith('/admin/'), action=path.split('/').at(-1);
   if(action==='counts')return ok({new:Number(o.ticket?.status==='new'),in_progress:0,awaiting_player:Number(o.ticket?.status==='awaiting_player'),resolved:Number(o.ticket?.status==='resolved'),unread:o.ticket?o.ticket.reply_version-o.ticket.seen_version:0});
   if(action==='list')return ok({items:o.ticket&&(!b.status||b.status===o.ticket.status)?[o.ticket]:[],next_offset:null});
   if(action==='detail')return ok({ticket:o.ticket,messages:o.messages.filter(m=>operator||m.kind!=='note').map(m=>operator?m:{id:m.id,kind:m.kind,body:m.body,created_at:m.created_at})});
   if(action==='seen'){o.ticket.seen_version=b.version;o.seen++;return ok({ok:true});}
   if(action==='write'){
    o.writes.push({path,...b});
    if(b.command==='create')o.ticket={id:tid,player_id:'synthetic',category:b.category,subject:b.subject,status:'new',created_at:now,updated_at:now,reply_version:0,seen_version:0};
    if(b.command==='status')o.ticket.status=b.status;
    else {o.messages.push({id:String(o.messages.length+1),kind:b.command==='note'?'note':operator?'support':'player',body:b.body,created_at:now,actor_id:'internal-actor'});if(b.command==='reply'){o.ticket.status=operator?'awaiting_player':'new';if(operator)o.ticket.reply_version++;}}
    return ok({id:tid});
   }
  }
  return previous(path,opts);
 };
 }""")
 page.locator('#aporia-overlay .aporia-return').click()
 page.locator('#aporia-overlay').wait_for(state='hidden')
 # Dismiss the legitimate startup reward prompt without claiming or changing game state.
 daily=page.locator('#daily-modal-overlay.open')
 if daily.count():
  daily.get_by_role('button',name='Later',exact=True).click()
  daily.wait_for(state='hidden')
 page.evaluate("window.openPanel('profile-panel')")
 page.locator('[aria-controls=profile-page-settings]').click()
 page.get_by_role('button',name='Announcements',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.get_by_text('NEW ANNOUNCEMENT',exact=True).wait_for()
 page.get_by_label('Title (100 characters)').fill('Release <img src=x onerror=alert(1)>')
 page.get_by_label('Message (2000 characters)').fill('Synthetic update')
 page.get_by_label('Category',exact=True).select_option('update')
 page.get_by_label('Pin in player feed').check()
 page.evaluate('window._ops.failNews=true')
 page.get_by_role('button',name='Save draft',exact=True).click()
 page.get_by_text('Not confirmed. Retry the original action.',exact=True).wait_for()
 page.get_by_role('button',name='Retry unconfirmed action',exact=True).click()
 page.get_by_role('button',name='Publish to all players',exact=True).wait_for()
 assert page.evaluate('_ops.writes[0].request===_ops.writes[1].request')
 assert page.evaluate('_ops.news[0].status')=='draft'
 page.get_by_role('button',name='Publish to all players',exact=True).click()
 page.get_by_text('PUBLISHED',exact=True).wait_for()
 page.get_by_role('button',name='Audit history',exact=True).click()
 page.get_by_text('publish ·',exact=False).wait_for()
 page.locator('[aria-controls=profile-page-overview]').click()
 page.locator('#profile-page-overview button').filter(has_text='News & Updates').click()
 nd=page.get_by_role('dialog',name='Magical Seal news')
 nd.get_by_text('Synthetic update',exact=True).wait_for()
 assert nd.get_by_text('Release <img src=x onerror=alert(1)>',exact=True).count()==1
 assert page.locator('img[src=x]').count()==0
 assert page.evaluate("JSON.parse(localStorage.getItem('ms-news-seen:"+uid+"')).length")==1
 nd.get_by_role('button',name='Close',exact=True).click()
 page.locator('[aria-controls=profile-page-settings]').click()
 page.get_by_role('button',name='Archive / remove',exact=True).click()
 page.get_by_text('ARCHIVED',exact=True).wait_for()
 page.locator('[aria-controls=profile-page-overview]').click()
 page.locator('#profile-page-overview button').filter(has_text='News & Updates').click()
 nd.get_by_text('No announcements yet.',exact=True).wait_for()
 nd.get_by_role('button',name='Close',exact=True).click()
 print('News UI PASS: draft, retry same UUID, publish, feed, seen badge, audit, archive, safe text')
 page.locator('[aria-controls=profile-page-settings]').click()
 page.locator('#profile-page-settings > button').filter(has_text='Support').click()
 sd=page.get_by_role('dialog',name='Support')
 sd.get_by_role('button',name='Create ticket',exact=True).click()
 sd.get_by_label('Category',exact=True).select_option('bug')
 sd.get_by_label('Subject',exact=True).fill('Synthetic ticket')
 sd.get_by_label('Description',exact=True).fill('Issue <img src=x onerror=alert(1)>')
 sd.get_by_role('button',name='Send ticket',exact=True).click()
 sd.get_by_text('Issue <img src=x onerror=alert(1)>',exact=True).wait_for()
 sd.get_by_role('button',name='Close',exact=True).click()
 page.locator('.ms-admin-nav').get_by_role('button',name='Support',exact=True).click()
 page.get_by_role('button',name='View ticket',exact=True).click()
 page.get_by_label('Internal note · not visible to player',exact=True).fill('Operator only')
 page.get_by_role('button',name='Save private note',exact=True).click()
 page.get_by_text('Operator only',exact=True).wait_for()
 page.get_by_label('Write a reply',exact=True).fill('Public response')
 page.get_by_role('button',name='Send reply',exact=True).click()
 page.get_by_text('Public response',exact=True).wait_for()
 page.locator('[aria-controls=profile-page-settings]').click()
 page.locator('#profile-page-settings > button').filter(has_text='Support').click()
 sd.get_by_role('button',name='View ticket',exact=True).click()
 sd.get_by_text('Public response',exact=True).wait_for()
 assert sd.get_by_text('Operator only',exact=True).count()==0
 assert sd.get_by_text('internal-actor',exact=False).count()==0
 page.wait_for_function('_ops.seen===1')
 sd.get_by_label('Write a reply',exact=True).fill('Thanks')
 sd.get_by_role('button',name='Send reply',exact=True).click()
 sd.get_by_text('Thanks',exact=True).wait_for()
 sd.get_by_role('button',name='Close',exact=True).click()
 page.locator('.ms-admin-nav').get_by_role('button',name='Support',exact=True).click()
 page.get_by_role('button',name='View ticket',exact=True).click()
 page.get_by_label('Change status',exact=True).select_option('resolved')
 page.get_by_role('button',name='Save status',exact=True).click()
 page.get_by_text('Resolved. Create a new ticket if you need more help.',exact=True).wait_for()
 assert page.locator('img[src=x]').count()==0
 assert not errs,errs
 print('Support UI PASS: create, private note, public reply, seen, player reply, resolve, safe text')
 # Session controls: aggregate counts only; explicit confirmation and no account identifiers in request.
 page.evaluate("""() => {const previous=window.fetch;window._sessions=3;window._revocations=0;window.fetch=async(path,opts)=>{if(path==='/account/sessions')return {ok:true,json:async()=>({active:_sessions,other:_sessions-1})};if(path==='/account/revoke-others'){if(Object.keys(JSON.parse(opts.body)).length)throw Error('Unexpected identity payload');_revocations++;_sessions=1;return {ok:true,json:async()=>({revoked:2})};}return previous(path,opts);};}""")
 page.get_by_text('Account Security',exact=True).click()
 page.get_by_text('Active sessions: 3 · Other sessions: 2 (not live device presence)',exact=True).wait_for()
 page.evaluate("window.confirm=()=>false")
 page.get_by_role('button',name='Sign out other sessions',exact=True).click()
 assert page.evaluate('window._revocations')==0
 page.evaluate("window.confirm=()=>true")
 page.get_by_role('button',name='Sign out other sessions',exact=True).click()
 page.get_by_text('Active sessions: 1 · Other sessions: 0 (not live device presence)',exact=True).wait_for()
 assert page.evaluate('window._revocations')==1
 assert page.get_by_role('button',name='Sign out other sessions',exact=True).is_disabled()
 assert not errs,errs
 print('Account Security UI PASS: counts, cancellation, confirmed revoke, current session preserved')
 # Privacy request is a draft only until explicit support confirmation.
 page.get_by_text('Privacy & Data',exact=True).click()
 assert page.get_by_role('link',name='Read beta data notice',exact=True).get_attribute('href')=='/privacy'
 page.get_by_role('button',name='Request privacy assistance',exact=True).click()
 sd.get_by_label('Category',exact=True).wait_for()
 assert sd.get_by_label('Category',exact=True).input_value()=='account'
 assert sd.get_by_label('Subject',exact=True).input_value()=='Privacy request'
 assert sd.get_by_label('Description',exact=True).input_value()==''
 sd.get_by_role('button',name='Close',exact=True).click()
 assert not errs,errs
 print('Privacy UI PASS: notice link, account-linked unsent request draft')
 page.locator('#profile-page-settings summary').filter(has_text='Terms & Game Rules').click()
 assert page.get_by_role('link',name='Read beta game rules',exact=True).get_attribute('href')=='/terms'
 page.get_by_role('button',name='Report abuse or request review',exact=True).click()
 sd.get_by_label('Category',exact=True).wait_for()
 assert sd.get_by_label('Category',exact=True).input_value()=='account'
 assert sd.get_by_label('Subject',exact=True).input_value()=='Fair play or restriction review'
 assert sd.get_by_label('Description',exact=True).input_value()==''
 sd.get_by_role('button',name='Close',exact=True).click()
 assert not errs,errs
 print('Game Rules UI PASS: public rules link and unsent fair-play review draft')
 assert page.locator('#login-overlay a[href="/contact"]').count()==1
 assert page.get_by_role('link',name='Contact outside the game',exact=True).get_attribute('href')=='/contact'
 assert page.get_by_role('link',name='Contact outside the game',exact=True).is_visible()
 print('Public Contact UI PASS: login and Settings links')




 page.evaluate("""() => {const previous=window.fetch;window.fetch=async(path,opts)=>{if(path==='/admin/payments')return {ok:true,json:async()=>({paid_orders:'2',paid_stars:'175',refund_receipts:'1',refunded_stars:'50',recent_refunds:[{product:'spheres',pack:10,amount:50,id:'synthetic-order',refund_received_at:'2026-12-01T00:00:00Z'}]})};return previous(path,opts);};}""")
 page.get_by_role('button',name='Payments',exact=True,include_hidden=True).evaluate('(el)=>el.click()')
 page.wait_for_function("document.body.innerText.includes('Net after recorded refunds') && document.body.innerText.includes('synthetic-order')")
 assert '125' in page.locator('body').inner_text()
 print('Admin Payments review and exact recorded net Stars')
 page.evaluate("""() => {window._snap.admin_access=false;window._snap.revision='4';Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Refresh / Recover pending action').click();}""")
 page.wait_for_function("Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Admin Console').hidden")
 assert page.get_by_text('Registered players · 100',exact=True).count()==0
 assert page.get_by_text('Current Spheres supply · 116',exact=True).count()==0
 assert page.get_by_text('Balance reconciliation mismatches · 0',exact=True).count()==0
 assert page.get_by_text('Telegram ID · 930000000002',exact=True).count()==0
 assert page.get_by_text('LATEST ACTIVATIONS · 30',exact=True).count()==0
 assert not errs,errs
 print('Admin UI: hidden by default, server-controlled access, report rendered as text, cleared after revocation')
 # Exercise actual startup with empty session, new account and explicit logout marker.
 seed="sessionStorage.setItem('ms935:session',JSON.stringify({uid:'"+uid+"',token:'"+'x'*43+"',telegram:'1'}));"
 assert seed in mock
 for mode in ['returning','new','signed-out']:
  fresh=browser.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
  fresh.route('**/*',route)
  replacement="localStorage.setItem('ms935:signed-out:1','1');" if mode=='signed-out' else ""
  login_reply=json.dumps({'onboarding_required':True} if mode=='new' else {'account':{'player_id':uid,'created':False},'session':{'token':'x'*43}})
  fresh_mock=mock.replace(seed,replacement).replace("if(path==='/snapshot')data=_snap;","if(path==='/login')data="+login_reply+";else if(path==='/snapshot')data=_snap;")
  # JSON booleans are valid JS here.
  fresh.set_content(html.replace(mock,fresh_mock),wait_until='domcontentloaded')
  if mode=='returning':
   fresh.locator('#login-overlay').wait_for(state='hidden',timeout=15000)
   assert fresh.evaluate("_calls.some(([p,b])=>p==='/login'&&b.existingOnly===true)")
  elif mode=='new':
   fresh.wait_for_function("_calls.some(([p,b])=>p==='/login'&&b.existingOnly===true)")
   fresh.get_by_text('Read the beta data notice and game rules before connecting.',exact=True).wait_for()
   assert fresh.locator('#login-overlay').is_visible()
  else:
   fresh.get_by_text('Signed out. Reopen Magical Seal in Telegram or tap Retry connection.',exact=True).wait_for()
   assert fresh.evaluate("!_calls.some(([p])=>p==='/login')")
  fresh.close()
 print('Returning login UI PASS: empty session, first connection and explicit sign-out')
 browser.close()
