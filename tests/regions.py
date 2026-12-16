"""Após world-browser.py, apenas no cluster PostgreSQL local descartável."""
import re
from pathlib import Path
import os,subprocess,json,time
from concurrent.futures import ThreadPoolExecutor
from playwright.sync_api import sync_playwright
from puzzles import solve

assert os.environ['PGHOST'].startswith('/tmp/mundo.') and os.environ['PGDATABASE']=='postgres'
def sql(statement):
    r=subprocess.run(['psql','-XqAt','-v','ON_ERROR_STOP=1'],input=statement,text=True,capture_output=True)
    if r.returncode:raise ValueError(r.stderr)
    return r.stdout.strip()

assert sql("select count(*) from auth.users")=='3'
assert sql("select current_era from aeterna_private.world")=='3'
assert sql("select has_function_privilege('authenticated','aeterna_private.challenge(int,int,int)','execute')")=='f'
assert sql("select has_table_privilege('authenticated','aeterna_private.pulses','select')")=='f'
start=time.monotonic()
samples=sql("""select jsonb_build_object('region',z,'board',board,'solution',solution)
 from generate_series(1,6) z, (values(6,2),(10,3),(15,4),(21,5),(30,7)) a(n,k),
 generate_series(1,20) rep, lateral aeterna_private.challenge(z,n+0*rep,k)""").splitlines()
print('Geração e leitura de',len(samples),'desafios em segundos',round(time.monotonic()-start,3))
assert len(samples)==600
for row in samples:
    p=json.loads(row)
    if p['region']==2:continue
    assert solve(p)==p['solution']
uid='aaaaaaaa-1111-1111-1111-111111111111'
code=sql(f"select chronicle_code from chronicles where owner_id='{uid}'")
assert code.startswith('AET-')
def pulse(action,**kw):
    req=json.dumps(dict(action=action,era=3,code=code,**kw))
    return json.loads(sql(f"set role authenticated;set mock.uid='{uid}';select pulse('{req}'::jsonb)"))
def reset():
    sql("update aeterna_private.pulses set wins='{3,5,5,7,0}',available=null,token=null where era=3")
def submit(a):
    try:return pulse('finish',answer=solve(a),token=a['token'],expected=a['last_seen'],amount=1000)['amount']
    except ValueError as e:
        assert 'serialization' in str(e) or 'memorize' in str(e),e
        return 0
day=pulse('status')['day']
assert day in (45,62)
if day==62:sql("update aeterna_private.world set origin=origin+interval '17 days'")
assert pulse('status')['day']==45
# Compatibilidade com uma sessão da 013, aberta antes da migração.
reset()
sql("""update aeterna_private.pulses set board=null,region=1,difficulty=1,token=gen_random_uuid(),
 deadline=now()+interval '90 seconds',clues='{1,5}',pieces='{2,4,1,3,6,5}',shift=2 where era=3""")
old=pulse('status')
assert pulse('finish',token=old['token'],expected=old['last_seen'],answer=[3,1])['amount']==2
reset()
wrong=pulse("start",region=6,level=5)
assert pulse("finish",token=wrong["token"],expected=wrong["last_seen"],answer=[1]*7,amount=500)["amount"]==0
assert submit(wrong)==0
boards=[]
for z in range(1,7):
    for level in range(1,6):
        reset()
        a=pulse('start',level=level,region=z)
        assert a['clues'] is None and a['pieces'] is None and a['shift'] is None
        assert a['board']==pulse('status')['board']
        assert len(a['board']['cards'])==[6,10,15,21,30][level-1]
        if level>=4:boards.append(a)
        if z==2:
            assert submit(a)==0
            sql("update aeterna_private.pulses set board=board||'{\"hideAt\":1}'::jsonb where era=3")
            assert 'flash' not in pulse('status')['board']
        with ThreadPoolExecutor(2) as pool:assert sorted(pool.map(submit,[a,a]))==[0,2]
        assert pulse('status')['board'] is None
print('30 combinações, retomada, ocultação e concorrência OK')
with sync_playwright() as pw:
    browser=pw.chromium.launch(executable_path='/usr/bin/chromium')
    page=browser.new_page()
    page.set_default_timeout(5000)
    errors=[]
    page.on('pageerror',lambda e:errors.append(str(e)))
    page.set_content('<meta name="viewport" content="width=device-width"><button id="atlasOpen">Mapa</button>')
    page.route('**/*',lambda r:r.abort())
    for css in re.findall(r'<style[^>]*>(.*?)</style>',Path('index.html').read_text(),re.S):
        page.add_style_tag(content=css)
    page.add_style_tag(path='mundo-vivo.css')
    page.add_style_tag(path='atlas.css')
    page.add_script_tag(content="""const state={initialized:true}, Mundo={era:3}, ascReady=true,
      ascCloudConflicts=new Set(),ascCloudVersions=new Map(),sbClient={rpc:async()=>({data:window.fixture})};
      let ascCloudQueue=Promise.resolve()""")
    for path in ['desafios.js','atlas.js']:page.add_script_tag(path=path)
    for w,h in [(320,568),(390,845),(1366,768),(740,360)]:
        page.set_viewport_size({'width':w,'height':h})
        worst=[0,0]
        for a in boards:
            diff=page.evaluate("""async a=>{
              window.fixture=a; document.querySelector('#atlasOpen').click();await ascCloudQueue;
              const d=document.querySelector('#atlas');
              if(d.querySelectorAll('[data-piece]').length!==a.board.cards.length)throw Error('peças');
              const size=[d.scrollWidth-d.clientWidth,d.scrollHeight-d.clientHeight];
              d.close();await new Promise(resolve=>d.addEventListener('close',resolve,{once:true}));
              if(d.getClientRects().length)throw Error("diálogo ainda visível");
              return size;
            }""",a)
            worst=list(map(max,worst,diff))
        print(w,h,'excesso horizontal e vertical',worst)
        assert worst==[0,0]
    page.set_viewport_size({'width':390,'height':845})
    for a in boards:
        if a['difficulty']!=5:continue
        page.evaluate('a=>{window.fixture=a;document.querySelector("#atlasOpen").click();return ascCloudQueue}',a)
        if a['region']==2:
            assert page.locator('.flash').count()==7 and page.is_disabled('[data-piece="1"]')
            page.wait_for_selector('.flash',state='detached',timeout=12000)
        for i,piece in enumerate(solve(a)):
            selector=f'[data-piece="{piece}"]'
            page.click(selector)
            assert page.is_disabled(selector)
            if i==0:
                page.click('[data-back]')
                page.click(selector)
        assert page.is_enabled('[data-finish]')
        page.click('[data-close]')
    print('Controles, memória, desfazer e seleção dos seis Lendários OK')
    assert not errors,errors
    browser.close()
