"""Apenas numa cópia isolada e descartável de um cluster 014 + 015.
Requer uma crônica de fixture preexistente. Não cria identidades ou sessões.
"""
import json, os, subprocess, time
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from playwright.sync_api import sync_playwright

host=os.environ.get('PGHOST','')
if not host.startswith('/tmp/b1.') or os.getenv('PGDATABASE')!='postgres':
    raise RuntimeError('Use somente o socket do cluster descartável /tmp/b1.*')
def sql(code):
    r=subprocess.run(['psql','-XqAt','-v','ON_ERROR_STOP=1'],input='set search_path=aeterna_private,public;set timezone=\'UTC\';'+code,
                     text=True,capture_output=True)
    if r.returncode:raise RuntimeError(r.stderr)
    if r.stderr:print(r.stderr)
    return r.stdout.strip()
assert sql("show listen_addresses;")=='' and sql('show cron.launch_active_jobs;')=='off'
assert sql('select enabled from autonomous_settings')=='f'
assert sql('select count(*) from autonomous_actions')=='0'
baseline=sql("select md5(string_agg(to_jsonb(c)::text,'' order by chronicle_code)) from chronicles c")
sql(Path('tests/agent-defense.sql').read_text())
sql(Path('tests/agents.sql').read_text().split('-- ERA COMPLETA')[0])
assert sql("select md5(string_agg(to_jsonb(c)::text,'' order by chronicle_code)) from chronicles c")==baseline

# Uma conexão detém o lock até a outra tentativa retornar.
sql('update autonomous_settings set enabled=true')
try:
    def run(first):
        return sql("""begin; select setseed(.213);
        select agent_tick(origin+((current_era-1)*62+2)*interval '1 day'+interval '16 hours') from world;
        """+("select pg_sleep(0.6);" if first else "")+"commit;")
    with ThreadPoolExecutor(2) as pool:
        f=pool.submit(run,True)
        time.sleep(.12)
        values=[int(pool.submit(run,False).result()),int(f.result())]
    assert sorted(values)[0]==0 and 0<sum(values)<=4 and run(False)=='0',values
    assert sql('select count(*) from autonomous_actions')==str(sum(values))
    print('Duas conexões + repetição',values)
finally:
    sql('update autonomous_settings set enabled=false')

def sample(population):
    result=sql(f"""begin;
      update world set origin=(((now() at time zone 'UTC'-interval '10 hours')::date-((current_era-1)*62+44))::timestamp at time zone 'UTC');
      insert into autonomous_agents(id,name,style,persona,personality,weights,preferences)
       select i,'Escala '||i,style,persona,personality,weights,preferences
       from generate_series(21,{population}) i join autonomous_agents on id=1+i%20;
      update autonomous_settings set enabled=true;
      select setseed(.411);
      create temp table metrics as select clock_timestamp() started;
      select sum(agent_tick(origin+((current_era-1)*62+44)*interval '1 day'+interval '10 hours'+i*interval '15 minutes'))
       from world,generate_series(0,95)i;
      select round(extract(epoch from clock_timestamp()-started)*1000,1) from metrics;
      select sum(pg_column_size(h)) from autonomous_actions h where day=45;
      select jsonb_agg(p) from agent_profiles() p;
      select coalesce(jsonb_agg(n),'[]') from agent_news() n;
      rollback;""").splitlines()
    count,ms,size,data,news=result
    assert 0<len(json.loads(news))<=2
    assert int(count)<=384 and len(json.loads(data))==population
    print(population,'agentes, 96 ciclos, ações',count,'ms',ms,'bytes ações',size,'bytes perfis',len(data.encode()))
    return json.loads(data)
profiles=sample(20)
sample(50)
assert len(profiles)==20 and all(x['agent'] for x in profiles)
assert all('gear' not in x and 'owner_id' not in x for x in profiles)
assert any(x['runes'] for x in profiles)
print('SQL e isolamento OK')

html=Path('index.html').read_text()
def section(start,end):return html[html.index(start):html.index(end,html.index(start))]
with sync_playwright() as pw:
    browser=pw.chromium.launch(executable_path='/usr/bin/chromium')
    for width in (390,1366):
        page=browser.new_page(viewport={'width':width,'height':845})
        errors=[]
        page.on('pageerror',lambda e: errors.append(str(e)))
        def route(r):
            f=Path(r.request.url.split('/')[-1])
            if f.suffix=='.jpg' and f.is_file():return r.fulfill(path=f)
            return r.abort()
        page.route('**/*',route)
        page.set_content('<base href="https://example.invalid/">'+section('<style','</style>')+'</style><div class="panel">'+section('<div id="realmRank"','<div class="panel">')+'</div>')
        for f in ['mundo-vivo.css']:page.add_style_tag(path=f)
        for f in ['portraits.js','mundo-vivo.js','autonomos.js']:page.add_script_tag(path=f)
        page.add_script_tag(content="""
          const CREATURES=AETERNA_CREATURES,PAGE_SIZE=15;
          const state={profilesPage:1,profilesRotationOffset:0,rivals:[],steps:100,chronicleCode:'SELF'};
          const MundoUI={cards(){}};
          Mundo.day=()=>6;
        """+section('function getCreatureObj','function canEditCharacter')+section('function renderRealmProfiles','let loadingRealm='))
        page.evaluate('data=>{Autonomos.receive(data);renderRealmProfiles()}',profiles)
        for n in [1,2]:
            page.evaluate('n=>{state.profilesPage=n;renderRealmProfiles()}',n)
            assert page.locator('.auto-tag').count()==(15 if n==1 else 5)
            page.wait_for_function("Array.from(document.images).every(i=>i.complete&&i.naturalWidth>0)",timeout=4000)
            assert page.evaluate("Array.from(document.images).every(i=>i.src.includes('juv_'))")
            assert page.evaluate("document.querySelector('#profilesGrid').scrollWidth<=document.querySelector('#profilesGrid').clientWidth+1")
            assert page.evaluate("Array.from(document.querySelectorAll('.mission-title')).every(e=>e.textContent.includes('º'))")
        assert page.evaluate("Autonomos.news('auto-encontrou uma runa')==='encontrou uma runa'")
        assert not errors,errors
        print(width,'Reino e paginação OK')
    browser.close()

# Após os testes breves, voltar à semente para medir a Era.
sql("""begin;
 delete from autonomous_actions;
 delete from autonomous_agents;
 select seed_agents();
 update autonomous_settings set cycle=null,processed=0,last_slot=null,last_run=null;
 commit;""")
sql(Path('tests/agents.sql').read_text().split('-- ERA COMPLETA')[1])
assert sql("select md5(string_agg(to_jsonb(c)::text,'' order by chronicle_code)) from chronicles c")==baseline
print('Transição, encerramento e arquivo OK')
