from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import urlparse
with sync_playwright() as api:
 browser=api.chromium.launch(executable_path='/usr/bin/chromium',headless=True)
 for width in [390,1366]:
  page=browser.new_page(viewport={'width':width,'height':844},is_mobile=width==390,has_touch=width==390)
  errors=[]
  page.on('pageerror',lambda e: errors.append(str(e)))
  page.on('console',lambda m:errors.append(m.text) if m.type=='error' else None)
  def route(r):
   url=urlparse(r.request.url)
   if url.hostname=='cdn.jsdelivr.net':
    return r.fulfill(content_type='application/javascript',body="""window.supabase={createClient:()=>({
    auth:{getUser:async()=>({data:{user:{id:"u"}}}),getSession:async()=>({data:{session:{access_token:'x'}}}),signOut:async()=>({})},
    from:table=>({select(){return this},eq(){return this},maybeSingle:async()=>({data:JSON.parse(localStorage.getItem("row"))}),order(){return this},range:async(a,b)=>({data:(window.people||[]).slice(a,b+1)}),limit:async()=>({data:table==='aeterna_security_alerts'?[{chronicle_code:"AET-TEST",created_at:new Date(),reason:"Runas",evidence:{total:18}}]:[]})}),
    rpc:async(name,{snapshot,visible}={})=>{if(name==="world_clock")return {data:{era:1,day:window.day||1,ms:Date.now()}};
    if(name==="world_profiles"||name==="kingdom_profiles")return {data:[{code:state.chronicleCode,traits:window.shared?state.p22?.traits:null}]};
    if(name==="share_traits"){window.shared=visible;return {data:null}}
    if(name==="world_history")return {data:[]};
    if(name==="conflict_book")return {data:{}};
    if(name==="pin_ready")return {data:true};if(name==="game_heartbeat"){window.ping=true;return {data:null}}
    if(name==="recent_realm_events")return {data:window.events||[]};
    if(name==="admin_players")return {data:{checked_at:new Date(),players:Array.from({length:25},(_,i)=>i===24?{registered_at:new Date()}:{player_name:i?"Jogador"+i:"<b>Amanhecer</b>",chronicle_code:"AET-"+i,creature_id:"alvor",real_day:1,steps:55,online:i===0})}};
    const last_seen=new Date().toISOString();localStorage.setItem('row',JSON.stringify({chronicle_code:snapshot.chronicleCode,dados_json:snapshot,last_seen}));return {data:{last_seen}}}
    })}""")
   if url.hostname=='fonts.googleapis.com':return r.fulfill(content_type='text/css',body='')
   if url.hostname!='example.invalid':errors.append(url.hostname);return r.abort()
   if url.path=='/favicon.ico':return r.fulfill(status=204)
   if url.path=='/api/god-auth':return r.fulfill(json={'ok':True})
   file=Path('index.html' if url.path in ['/','/admin'] else url.path[1:])
   if file.is_file():return r.fulfill(path=file)
   print('Missing asset',url.path);r.abort()
  page.route('**/*',route)
  page.set_default_timeout(15000)
  page.goto('https://example.invalid/')
  page.fill('#entryNameInput','Amanhecer')
  page.click('#confirmEntryBtn')
  page.wait_for_selector('#ravenaOverlay:not(.hidden)')
  page.evaluate('enterAeternaFromRavena()')
  run=page.evaluate
  run('ascCloudQueue')
  run("""window.people=Array.from({length:122},(_,i)=>({
    chronicle_code:i?'AET-'+i:state.chronicleCode,player_name:i?'Perfil'+i:'MeuPerfil',
    creature_id:'alvor',style:'Sombra',years:3,steps:1600,real_day:10}));
    window.events=[{player_name:'<b>Teste</b>',milestone:'entrada',occurred_at:new Date()}];
    openTab('perfis');""")
  page.wait_for_selector('#profilesGrid .mission-card')
  assert page.locator('#profilesGrid .mission-card').count()==15
  assert 'MeuPerfil' not in page.inner_text('#profilesGrid')
  assert 'Nv. 5' in page.inner_text('#profilesGrid')
  assert page.locator('#profilesGrid button:enabled').count()==0
  assert '<b>Teste</b> entrou no Reino' in page.inner_text('#kingdomEventsList')
  run("changePage('profiles',1)")
  assert 'Perfil16' in page.inner_text('#profilesGrid')
  run("window.events[0].milestone='juventude';refreshRealmEvents()")
  assert 'Juventude' in page.inner_text('#kingdomEventsList')
  run("changePage('profiles',7)")
  assert 'Perfil121' in page.inner_text('#profilesGrid')
  run("window.people=[];syncFromCloud()")
  run("openTab('missoes')")
  assert run('document.documentElement.scrollWidth<=innerWidth+1')
  assert run("""()=>{
    for(const style of ['Bastião','Sombra','Sentinela','Arcanista']){
      for(const n of [1,6,21]){
        const a=[0,1,2,3,4].map(i=>aeternaPart1.dailyPrompt(style,n+i));
        if(new Set(a).size!==5 || aeternaPart1.dailyPrompt(style,n+4)!==a[4])return false;
      }
    }
    delete state.p22.daily;
    return true;
  }""")
  base=run('state.steps')
  page.fill('#part1WrittenInput','Eu escolheria observar o caminho com atenção.')
  run('aeternaPart1.written(); aeternaPart1.written()')
  assert run('state.steps')==base+50
  assert run('Object.keys(state.p22.traits).length')==0
  assert run("aeternaPart1.rechargeMs()===600000 && state.expeditionCharges===5")
  assert run("['p1Start','p1Farm'].every(id=>getComputedStyle(document.getElementById(id)).animationName==='mv-glow')")
  page.click('#p1Start')
  run('ascCloudQueue')
  active=run('state.expeditionActive')
  assert len(active['rounds'])==3
  run("""const oldrow=JSON.parse(localStorage.getItem('row'));
    Object.assign(oldrow.dados_json,{part1Version:2,expeditionCharges:2,expeditionChargeRegenAt:Date.now()+900000});
    localStorage.setItem('row',JSON.stringify(oldrow));""")
  page.reload()
  page.wait_for_selector('#ascAuthGate',state='detached')
  assert run('state.expeditionActive')==active
  assert run("state.part1Version===4&&state.expeditionCharges===2&&state.expeditionChargeRegenAt<=Mundo.now()+600000")
  assert run("""()=>{const saved=[state.runeInventory,state.equippedRunes];
    state.runeInventory=[1,2].map(i=>({instanceId:String(i),type:'Vitalidade',rarity:5}));
    state.equippedRunes=['1','2'];const ms=aeternaPart1.rechargeMs();
    [state.runeInventory,state.equippedRunes]=saved;return ms===420000}""")
  for i in range(3):
   run('aeternaPart1.choose(state.expeditionActive.rounds[state.expeditionActive.round].choices.findIndex(c=>c.quality===2))')
  run('ascCloudQueue')
  assert run('state.steps')==base+50+38+run('state.p22.echoCount')*8
  assert run('state.expeditionsToday===1 && state.expeditionCharges===2')
  assert run('Object.values(state.p22.traits).reduce((a,b)=>a+b,0)')==3
  assert run("""()=>{
    const before=state.steps;
    for(let i=0;i<20;i++)MundoUI.reward('+25 Passos');
    const list=document.querySelectorAll('.mv-reward'),css=getComputedStyle(list[0]);
    return list.length===1 && css.pointerEvents==='none' && css.animationDuration==='2.5s' && state.steps===before;
  }""")
  run("state.expeditionChargeRegenAt=Mundo.now()-1;renderAll(false)")
  assert run('state.expeditionCharges')==3
  run("state.expeditionsToday=10;renderAll(false);aeternaPart1.start()")
  assert not run('state.expeditionActive')
  run("state.expeditionsToday=1;renderAll(false);openTab('diario');aeterna23.render()")
  page.click('button:text("Revelar Personalidade")')
  assert 'Em Aeterna, as suas escolhas revelam quem você é.' in page.inner_text('#mvSummary')
  assert not run('window.shared')
  page.click('#mvShare')
  page.wait_for_function('window.shared===true')
  page.click('#mvShare')
  page.wait_for_function('window.shared===false')
  page.emulate_media(reduced_motion='reduce')
  assert run("getComputedStyle(document.body,'::after').animationName==='none'")
  page.emulate_media(reduced_motion='no-preference')
  for d,tier in [(5,1),(6,2),(20,2),(21,3),(44,3),(45,4),(59,4)]:
   run(f"window.day={d};Mundo.sync()")
   run("renderAll(false)")
   assert run("getProgressInfo().phaseTier")==tier
  run("openTab('raras')")
  assert run("document.querySelectorAll('#rareList textarea').length")==6
  run("openTab('diario');aeterna23.render()")
  assert 'Sua personalidade é moldada' in page.inner_text('#p23Diary')
  assert run('document.documentElement.scrollWidth<=innerWidth+1')
  run("window.day=60;Mundo.sync()")
  run("""state.realDay=60;state.raptureDay=1;renderAll(false);openTab('missoes');state.p21.oracleAt=0""")
  for k in ['fenda','espectro','ancestral','oraculo']:
   before=run('state.steps')
   run(f"aeterna21.start('{k}')")
   count=run('state.p21.session.n')
   for _ in range(count):
    run('aeterna21.choose(state.p21.session.narratives[state.p21.session.i].choices.findIndex(c=>c.quality===2))')
   assert run('state.steps')==before+dict(fenda=60,espectro=20,ancestral=50,oraculo=30)[k]
  run("""state.raptureHourLocked=true;state.raptureScheduleAt=Date.now()-1000;
    aeternaPart2.start()""")
  assert run('state.raptureTrial.narratives.length')==12
  run('aeternaPart2.answer(0);aeternaPart2.answer(1)')
  assert run('state.raptureTrial.answers.length')==1
  assert run('state.raptureTrial.answers[0].result') in page.inner_text('#missionsContent')
  run('ascCloudQueue')
  assert run('document.documentElement.scrollWidth<=innerWidth+1')
  for d in [1,2,3]:
   if d>1:
    run(f"window.day={59+d}; Mundo.sync()")
    run(f"state.raptureDay={d};state.raptureScheduleAt=Mundo.now()-500;renderAll(false);aeternaPart2.start()")
    assert run("state.raptureTrial.narratives.length")==12
    if d==2:assert run("state.raptureTrial.narratives.some(x=>x.id==='estilo')")
    run("aeternaPart2.answer(1)")
   before=run("state.steps")
   run("state.raptureTrial.end=Mundo.now()-1")
   page.wait_for_function("!state.raptureTrial")
   run("aeternaPart2.start()")
   assert run("state.raptureCompletedDays")==list(range(1,d+1))
   assert run("state.steps")==before+run("state.raptureResults[state.raptureDay].pts")
   assert not run('state.raptureTrial')
  assert run('window.ping')
  run('localStorage.removeItem("row")')
  page.goto('https://example.invalid/admin')
  page.fill('#adminPasswordInput','mock')
  run('submitAdminLogin()')
  page.wait_for_selector('#adminCloudChroniclesList .list-item')
  assert not run('window.ping')
  assert [page.inner_text('#'+k+'Count') for k in ['registered','chronicle','online']]==['25','24','1']
  assert page.locator('#adminCloudChroniclesList .list-item').count()==25
  roster=page.inner_text('#adminCloudChroniclesList')
  assert 'Conta sem crônica' in roster and '<b>Amanhecer</b>' in roster
  assert not errors,errors
  print(width,'OK')
  page.close()
 browser.close()
