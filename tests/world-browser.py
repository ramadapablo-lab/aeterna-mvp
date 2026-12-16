"""Integra Chromium ao cluster descartável após tests/concurrency.py, sem rede externa."""
from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import urlparse
import os,subprocess,json
assert os.getenv('PGHOST','').startswith('/tmp/') and os.getenv('PGDATABASE')=='postgres'
def sql(statement):
    return subprocess.run(['psql','-XqAt','-v','ON_ERROR_STOP=1'],input=statement,text=True,capture_output=True,check=True).stdout.strip()
assert sql('select count(*) from auth.users;')=='3'
assert sql('select current_era from aeterna_private.world;')=='3'
uid='aaaaaaaa-1111-1111-1111-111111111111'
prefix=f"set mock.uid='{uid}'; set role authenticated; "
def invoke(name,args):
    if name=="pulse": calls.append(args["request"]["action"])
    assert name in ['pulse','world_clock','save_world','pin_ready','game_heartbeat','share_traits','world_profiles','conflict_book','world_history','load']
    def literal(x):
        return 'null' if x is None else "'"+str(x).replace("'","''")+"'"
    if name=='load':
        expr="(select to_jsonb(c) from chronicles c where owner_id=auth.uid())"
    elif name=='world_profiles':
        expr="(select jsonb_agg(p) from world_profiles() p)"
    else:
        params=','.join(literal(json.dumps(v) if isinstance(v,dict) else v) for v in
           ([args[k] for k in ['snapshot','expected','world_era']] if name=='save_world' else list(args.values())))
        expr=f'{name}({params})'
    try:
        raw=sql(prefix+f"select to_jsonb({expr});")
        return {'data':json.loads(raw or 'null')}
    except subprocess.CalledProcessError as e:
        errors.append(name+' '+e.stderr[:200]);return {'error':True}

errors=[]
calls=[]
with sync_playwright() as pw:
    browser=pw.chromium.launch(executable_path='/usr/bin/chromium',headless=True)
    page=browser.new_page(viewport={'width':390,'height':845})
    page.expose_function('sqlRPC',invoke)
    page.on('pageerror',lambda e:errors.append(str(e)))
    page.on('console',lambda m:errors.append(m.text) if m.type=='error' else None)
    def route(r):
        url=urlparse(r.request.url)
        if url.hostname=='cdn.jsdelivr.net':
            return r.fulfill(content_type='application/javascript',body="""window.supabase={createClient:()=>({
              auth:{getUser:async()=>({data:{user:{id:'fixture'}}})},
              from:()=>({select(){return this},eq(){return this},order(){return this},range:async()=>({data:[]}),
              maybeSingle:()=>sqlRPC('load',{})}),rpc:(n,a)=>sqlRPC(n,a||{})})}""")
        if url.hostname=='fonts.googleapis.com':return r.fulfill(content_type='text/css',body='')
        if url.hostname!='example.invalid':return r.abort()
        f=Path('index.html' if url.path=='/' else url.path[1:])
        return r.fulfill(path=f) if f.is_file() else r.fulfill(status=204)
    page.route('**/*',route)
    page.set_default_timeout(10000)
    run=page.evaluate
    try:
        page.goto('https://example.invalid/')
        page.fill('#entryNameInput','Viajante')
        page.click('#confirmEntryBtn')
        page.wait_for_selector('#ravenaOverlay:not(.hidden)')
        run('enterAeternaFromRavena()')
        run('ascCloudQueue')
        assert run('Mundo.era===3 && state.realDay===1')
        page.click('#atlasOpen')
        page.click('[data-start]')
        page.wait_for_selector('[data-piece]')
        pulse=sql("select to_jsonb(p) from aeterna_private.pulses p where era=3;")
        page.reload()
        page.wait_for_selector('#ascAuthGate',state='detached')
        page.click('#atlasOpen')
        page.wait_for_selector('[data-piece]')
        assert sql("select to_jsonb(p) from aeterna_private.pulses p where era=3;")==pulse
        puzzle=json.loads(pulse)
        assert run("document.querySelector('#atlas').scrollWidth<=document.querySelector('#atlas').clientWidth")
        before=run('state.steps')
        run("window.oldNow=Date.now; Date.now=()=>0")
        from puzzles import solve
        for piece in solve(puzzle):
            page.click(f'[data-piece="{piece}"]')
        page.click('[data-finish]')
        page.wait_for_selector('#atlas li:text("Concluído")')
        run('Date.now=oldNow')
        assert run('state.steps')==before+2
        assert page.locator('#atlas li:text("Concluído")').count()==1
        assert page.locator('[data-start]').is_disabled()
        page.click('[data-close]')
        page.set_viewport_size({'width':1366,'height':850})
        page.click('#atlasOpen')
        page.wait_for_selector('#atlas li:text("Concluído")')
        assert page.locator('[data-zone]').count()==7
        page.wait_for_timeout(2100)
        assert calls==['status','start','status','finish','status'],calls
        assert page.locator('#atlas li:text("Concluído")').count()==1
        page.click('[data-close]')
        page.set_viewport_size({'width':390,'height':845})
        # Nuvem v3 com dez cargas. Só a aba antiga consumiu a primeira.
        sql("""update chronicles set dados_json=dados_json||'{"part1Version":3,"expeditionCharges":10}'::jsonb
            where owner_id is not null;""")
        run("""()=>{
          const draft=JSON.parse(JSON.stringify(state));
          Object.assign(draft,{part1Version:3,expeditionCharges:9,expeditionChargeRegenAt:Mundo.now()+420000,
            expeditionActive:{id:'exp-pending',round:0,rounds:aeterna22.draw('exp',3),score:0,answers:[],day:1,title:'Teste',startedAt:Mundo.now()},_worldEra:Mundo.era});
          localStorage.setItem(STORAGE_KEY+'_pending_'+ascOwner,JSON.stringify(draft));
        }""")
        page.reload()
        page.wait_for_selector('#ascAuthGate',state='detached')
        run('ascCloudQueue')
        assert run("state.expeditionCharges===4 && state.expeditionChargeRegenAt>Mundo.now()+540000")
        assert sql("select dados_json->'expeditionActive'->>'id' from chronicles where owner_id is not null")=='exp-pending'
        print('Rascunho v3 com 10 → 9 cargas salvo com 4/5 OK')
        sql("""update chronicles set dados_json=dados_json||jsonb_build_object('part1Version',3,
            'expeditionChargeRegenAt',floor(extract(epoch from now())*1000)::bigint+419000)
            where owner_id is not null;""")
        assert sql("select steps from chronicles where owner_id is not null")==str(before+2)
        page.reload()
        page.wait_for_selector('#ascAuthGate',state='detached')
        assert run('state.part1Version===4 && state.expeditionActive.round===0 && state.expeditionCharges===4 && state.expeditionChargeRegenAt-Mundo.now()<420000')
        for i in range(3):
            run('aeternaPart1.choose(0)')
            run('ascCloudQueue')
        assert run('state.expeditionsTotal')==1
        assert sql(prefix+"select dados_json->>'expeditionsTotal' from chronicles;")=='1'
        run("openTab('diario');aeterna23.render();MundoUI.reveal()")
        page.click('#mvShare')
        page.wait_for_selector('#mvShare:text("Revogar")')
        assert sql(prefix+"select count(*) from world_profiles() where traits is not null;")=='1'
        page.click('#mvShare')
        page.wait_for_selector('#mvShare:text("Tornar")')
        assert sql(prefix+"select count(*) from world_profiles() where traits is not null;")=='0'
        print('Chromium + PostgreSQL, PIN, criação na Era 3, recarga, conclusão, consentimento e revogação OK')
        for n in range(2,11):
            if n==6:
                run('aeternaPart1.start()')
                assert not run('state.expeditionActive')
                # Antecipar cinco vencimentos no relógio da fixture, sem mudar o dia.
                sql("""update chronicles set dados_json=jsonb_set(dados_json,'{expeditionChargeRegenAt}',
                    to_jsonb(floor(extract(epoch from now())*1000)::bigint-2401000)) where owner_id is not null;""")
                page.reload()
                page.wait_for_selector('#ascAuthGate',state='detached')
                run('ascCloudQueue')
                assert run('state.expeditionCharges===5 && state.expeditionsToday===5')
            run("aeternaPart1.start()")
            for _ in range(3):run('aeternaPart1.choose(1)')
            run('ascCloudQueue')
            assert run('state.expeditionsTotal')==n
        run('aeternaPart1.start()')
        assert not run('state.expeditionActive')
        assert sql(prefix+"select dados_json->>'expeditionsToday' from chronicles;")=='10'
        print('Dez expedições salvas e 11ª bloqueada OK')
        for trial in range(1,4):
            # Avançar o calendário da base descartável. O cron de recuperação já foi testado.
            sql(f"""update aeterna_private.world set origin=origin-interval '{59 if trial==1 else 1} days';
                update chronicles set last_seen=now()-interval '1 day',
                dados_json=dados_json||jsonb_build_object('dailyResetKey',((now() at time zone 'UTC'-interval '10 hours')::date-1)::text)
                where owner_id is not null;""")
            page.reload()
            page.wait_for_selector('#ascAuthGate',state='detached')
            run('ascCloudQueue')
            assert run('state.raptureDay')==trial
            run("state.raptureHourLocked=true;state.raptureScheduleAt=Mundo.now()-1000;aeternaPart2.start()")
            run('ascCloudQueue')
            run("aeternaPart2.answer(0)")
            run('ascCloudQueue')
            assert sql(prefix+"select jsonb_array_length(dados_json->'raptureTrial'->'answers') from chronicles;")=='1'
            # Mover apenas o fim da prova fictícia, sem esperar oito minutos.
            sql("update chronicles set dados_json=jsonb_set(dados_json,'{raptureTrial,end}',to_jsonb(floor(extract(epoch from now())*1000)-1000)) where owner_id is not null;")
            run('state.raptureTrial.end=Mundo.now()-1000')
            page.wait_for_function('!state.raptureTrial')
            run('ascCloudQueue')
            assert sql(prefix+"select jsonb_array_length(dados_json->'raptureCompletedDays') from chronicles;")==str(trial)
            score=run('state.steps')
            run("aeternaPart2.start();renderAll(true)")
            run("ascCloudQueue")
            assert score==run("state.steps")
        print('Dias 60–62 com PostgreSQL e três provas sem crédito duplicado OK')
    finally:
        browser.close()
        assert not errors,errors
