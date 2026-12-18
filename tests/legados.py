"""Somente laboratório descartável com GoTrue e PostgREST locais."""
import hashlib,hmac,json,os,secrets,subprocess,uuid,time
from concurrent.futures import ThreadPoolExecutor
from urllib.request import Request,urlopen
from urllib.error import HTTPError

def sql(query):
    return subprocess.run(['psql','-XqAt','-v','ON_ERROR_STOP=1'],input=query,
                          capture_output=True,text=True,check=True).stdout.strip()

assert not os.getenv("PGHOSTADDR") and os.environ['PGHOST'].startswith('/tmp/leg.') and not sql('show listen_addresses')
assert not os.getenv("PGHOSTADDR") and os.environ['PGRST_SERVER_HOST']==os.environ['GOTRUE_API_HOST']=='127.0.0.1'
def post(port,path,data,token=None,version='aeterna/5',fail=None):
    headers={'Content-Type':'application/json'}
    if token: headers['Authorization']='Bearer '+token
    if version: headers['X-Client-Info']=version
    try:
        with urlopen(Request('http://127.0.0.1:'+port+'/'+path,json.dumps(data).encode(),headers),timeout=10) as r:
            result=r.read()
            assert not fail,path
            return json.loads(result) if result else None
    except HTTPError as e:
        msg=json.loads(e.read())
        assert fail and fail in str(msg),(path,e.code,msg.get('message'))
def rpc(token,name,data=None,**kw):
    return post(os.environ['PGRST_SERVER_PORT'],'rpc/'+name,data or {},token,**kw)
def login():
    data=dict(email=secrets.token_hex(8)+'@example.org',password=secrets.token_hex(20))
    auth=os.environ['GOTRUE_API_PORT']
    uid=str(uuid.UUID(post(auth,'signup',data)['user']['id']))
    browser_account.update(data)
    token=post(auth,'token?grant_type=password',data)['access_token']
    assert not rpc(token,'pin_ready')
    sid=str(uuid.UUID(sql(f"select id from auth.sessions where user_id='{uid}' order by created_at desc limit 1")))
    pin=str(secrets.randbelow(1000000)).zfill(6)
    key=hmac.digest(secrets.token_bytes(32),(uid+':'+pin).encode(),'sha256')
    proof=hashlib.scrypt(key,salt=uid.encode(),n=16384,r=8,p=1,dklen=32).hex()
    browser_proof.append(proof)
    assert 'ready' in sql(f"select public.pin_access('create','{secrets.token_hex(32)}','{uid}','{sid}','{proof}')")
    assert rpc(token,'pin_ready')
    return token

abyss_only=os.getenv('ABISMOS')=='1'
browser_account={}
browser_proof=[]
digest="select md5(string_agg(to_jsonb(c)::text,'' order by chronicle_code)) from chronicles c"

# Usar a distribuição do SDK já carregada pelo jogo, fornecida localmente.
from pathlib import Path
from playwright.sync_api import sync_playwright
import re
player=login()
sdk=Path(os.environ['VIGIL_SDK'])
root=Path.cwd()
site='http://localhost:55880/'
def browser_test():
    with sync_playwright() as engine:
        browser=engine.chromium.launch(executable_path='/usr/bin/chromium',args=['--no-sandbox'])
        context=browser.new_context(viewport={'width':390,'height':844})
        errors=[]
        offline=False
        def route(r):
            url=r.request.url
            if url.startswith('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2'):
                return r.fulfill(path=sdk,content_type='application/javascript')
            if not url.startswith(site):return r.abort()
            path=url[len(site):].split('?')[0]
            for prefix,port in [('auth/v1/',os.environ['GOTRUE_API_PORT']),('rest/v1/',os.environ['PGRST_SERVER_PORT'])]:
                if path.startswith(prefix):
                    if offline and path.endswith('save_world'):return r.abort()
                    resp=r.fetch(url='http://127.0.0.1:'+port+'/'+url[len(site+prefix):],max_redirects=0)
                    if resp.status>=400:errors.append((path,resp.status,resp.json().get('message')))
                    return r.fulfill(response=resp)
            if path=='login':return r.fulfill(content_type='text/html',body='<script src="/sdk"></script>')
            if path=='sdk':return r.fulfill(path=sdk,content_type='application/javascript')
            if path=='index.html':
                html=re.sub(r'const SUPABASE_URL = "[^"]+";',f'const SUPABASE_URL = "{site[:-1]}";',Path(path).read_text())
                html=re.sub(r'const SUPABASE_ANON_KEY = "[^"]+";', 'const SUPABASE_ANON_KEY = "local";',html)
                assert 'supabase.co' not in html
                return r.fulfill(content_type='text/html',body=html)
            file=(root/path).resolve()
            if root in file.parents and file.is_file():return r.fulfill(path=file)
            return r.abort()
        context.route('**/*',route)
        page=context.new_page()
        page.on('pageerror',lambda e:errors.append(str(e)))
        page.set_default_timeout(6000)
        page.goto(site+'login')
        uid=page.evaluate("""async account=>{
           const client=supabase.createClient(location.origin,'local',{auth:{storage:sessionStorage}});
           const {data,error}=await client.auth.signInWithPassword(account);
           if(error)throw error;
           return data.user.id
        }""",browser_account)
        uid=str(uuid.UUID(uid))
        sid=str(uuid.UUID(sql(f"select id from auth.sessions where user_id='{uid}' order by created_at desc limit 1")))
        assert 'ready' in sql(f"select public.pin_access('confirm','{secrets.token_hex(32)}','{uid}','{sid}','{browser_proof[0]}')")
        try:
            page.goto(site+'index.html')
            page.wait_for_function('ascReady')
            page.fill('#entryNameInput','Vigilia'+secrets.token_hex(3))
            page.evaluate('confirmCharacterCreation()')
            assert page.evaluate('state.initialized && !!state._cloudLastSeen')
            page.evaluate('enterAeternaFromRavena()')
            page.evaluate('ascCloudQueue')
            if os.getenv('RIQUEZAS'):
                page.evaluate('aeternaPart1.start()')
                page.evaluate('ascCloudQueue')
                assert page.evaluate('Math.abs(state.expeditionChargeRegenAt-Mundo.now()-600000)<5000')
                page.click('[data-area="bau,rotas"]')
                page.click('[onclick*="rotas"]')
                page.wait_for_selector('#wealth [data-act=collect]')
                assert page.locator('#wealth [data-act=collect]').count()==6
                page.locator('#wealth [data-act=collect]').first.click()
                page.wait_for_selector('#wealth:has-text("3 carroças livres")')
                for width in [360,1280]:
                    page.set_viewport_size(dict(width=width,height=840))
                    for key in ['bag','map','forge','market','shop','chat']:
                        page.locator('#wealth [data-act=tab]').filter(has_text={'map':'Territórios','bag':'Inventário','forge':'Forja','market':'Mercado','shop':'Loja','chat':'Voz'}[key]).click()
                        page.wait_for_function('!document.querySelector("#wealth").inert')
                        if key=='map':
                            page.click('[data-act=visit]')
                            assert page.locator('.habitat').count()==1
                        assert page.evaluate('document.querySelector("#wealth").scrollWidth<=document.querySelector("#wealth").clientWidth+1'),key
                assert not errors,errors
                print('OK 10 min, distribuição, habitat e 7 abas em 360/1280')
                return uid
            if abyss_only:
                for width,height in [(360,740),(1366,820)]:
                    page.set_viewport_size(dict(width=width,height=height))
                    page.locator('#activities button').nth(4).click()
                    page.select_option('#legacy select',index=3)
                    assert page.locator('.abyss-help').evaluate('e=>e.open')==(width==360)
                    if width!=360:page.click('.abyss-help summary')
                    assert not page.locator('#legacy output').count()
                    assert 'Iniciar escavação' in page.locator('#legacy [data-train]').inner_text()
                    page.click('#legacy [data-train]')
                    assert page.locator('#legacy output').inner_text() in ('01:00','00:59')
                    page.click('[data-cell="0"]')
                    assert not page.locator('.game-2 .rift').count()
                    assert page.locator('.game-2 [data-count]').count()>8
                    assert page.evaluate('document.querySelector(".game-board").getBoundingClientRect().bottom<=innerHeight')
                    page.click('#legacy [data-close]')
                    page.click('#legacy [data-close]')
                page.locator('#activities button').nth(4).click()
                assert 'Iniciar escavação' in page.locator('#legacy [data-play]').inner_text()
                assert sql(f"select count(*) from aeterna_private.legacies where game=2 and owner_id='{uid}'")=='0'
                page.click('#legacy [data-play]')
                page.wait_for_selector('.game-2')
                board=json.loads(sql(f"select board from aeterna_private.legacies where game=2 and owner_id='{uid}'"))
                for i in [board['pits'][0],board['spare'],*board['pits'][1:3]]:
                    page.click(f'[data-cell="{i}"]')
                page.wait_for_selector('#legacy [data-train]')
                assert 'Vidas esgotadas' in page.locator('#legacy').inner_text()
                assert not errors
                return uid
            page.evaluate('aeternaPart1.start()')
            page.evaluate('ascCloudQueue')
            assert page.evaluate("state.expeditionCharges===4 && Math.abs(state.expeditionChargeRegenAt-Mundo.now()-600000)<5000")
            print('progress',page.evaluate('[state.expeditionCharges,(state.expeditionChargeRegenAt-Mundo.now())/1000,document.querySelector("#activities").innerText]'))
            sql(f"""insert into aeterna_private.pulses(era,owner_id,code,available)
                    select current_era,owner_id,chronicle_code,now()+interval '4 seconds'
                    from aeterna_private.world cross join chronicles where owner_id='{uid}'
                    on conflict(era,owner_id) do update set available=excluded.available""")
            page.evaluate('document.querySelector("#atlasOpen").click()')
            page.wait_for_selector('#atlas [data-start]')
            page.wait_for_selector('#atlas [data-start][data-activity=cool]:disabled',timeout=3000)
            page.wait_for_selector('#atlas [data-start][data-activity=ready]:enabled',timeout=8000)
            print('Pulso' ,page.locator('[data-start]').evaluate('(b)=>[b.dataset.activity,getComputedStyle(b).color,getComputedStyle(b).backgroundImage]'))
            assert page.locator('[data-start]').get_attribute('data-activity')=='ready'
            page.locator('#atlas [data-close]').click()
            for width,height in [(360,740),(1366,820)]:
                page.set_viewport_size(dict(width=width,height=height))
                for game in range(1,4):
                    page.locator('#activities button').nth(game+2).click()
                    page.select_option('#legacy select',index=3 if game==2 else 4)
                    page.click('#legacy [data-train]')
                    page.wait_for_selector('.game-board')
                    assert page.evaluate('document.querySelector("#legacy").scrollWidth<=document.querySelector("#legacy").clientWidth+1')
                    print(width,game,page.evaluate('document.querySelector(".game-board").getBoundingClientRect().bottom'))
                    assert page.evaluate('document.querySelector(".game-board").getBoundingClientRect().bottom<=innerHeight')
                    page.locator('.game-board button').nth(2).click()
                    page.click('#legacy [data-close]')
                    page.click('#legacy [data-close]')
            page.locator('#activities button').nth(3).click()
            page.click('#legacy [data-play]')
            page.wait_for_selector('.star')
            for i in range(25):
                page.wait_for_timeout(110)
                page.locator('.star').evaluate('(el)=>el.click()')
            page.wait_for_selector('#legacy [data-train]')
            print(page.locator('#legacy').inner_text())
            assert 'confirmados' in page.locator('#legacy').inner_text()
            assert not errors
            return uid
        finally:
            print('errors',errors[:4])
            browser.close()
uid=browser_test()
if os.getenv("RIQUEZAS"):raise SystemExit
# Só o jogador acabado de criar no laboratório. Sem aguardar recargas reais.
owner=f"owner_id='{uid}'"
code=sql(f"select chronicle_code from chronicles where {owner}")
era=int(sql('select current_era from aeterna_private.world'))
def request(game,action='start',level=1,**extra):
    return dict(action=action,game=game,code=code,level=level,era=era,
                expected=sql(f"select last_seen from chronicles where {owner}"),**extra)
def play(req,**opts):
    return rpc(player,'legacy_play',dict(request=req),**opts)
def cooldown(g):
    return int(sql(f"select round(extract(epoch from available-now())) from aeterna_private.legacies where {owner} and game={g}"))
def release(g):
    sql(f"update aeterna_private.legacies set available=null where {owner} and game={g}")
if abyss_only:
    assert 140<=cooldown(2)<=150
    before=int(sql(f"select steps from chronicles where {owner}"))
    for l in range(1,5):
        release(2)
        start=play(request(2,level=l))
        b=start['board']
        assert len(b['pits'])==[4,5,6,7][l-1]
        assert len(b['cells'])==l+3
        n=[6,7,8,8][l-1]
        for gem in b['cells']:
            def adjacent(i,j):
                return abs(i%n-j%n)<=1 and abs(i//n-j//n)<=1
            assert any(adjacent(i,gem) and all(j in b['hints']+b['cells'] for j in range(n*n) if adjacent(i,j)) for i in b['hints'])
        for bad in [[b['pits'][0],b['spare'],*b['pits'][1:l+2]], [0,0], [n*n]]:
            assert sql(f"select aeterna_private.legacy_win(2,{l},board,'{json.dumps(bad+b['cells'])}',1000) from aeterna_private.legacies where {owner} and game=2")=='f'
        moves=[b['pits'][0],b['spare']]+b['cells']
        assert play(request(2,'finish',token=start['token'],moves=moves))['amount']==[5,8,12,16,20][l-1]
        assert 295<=cooldown(2)<=300
        play(request(2,'finish',token=start['token'],moves=moves),fail='CLOSED')
    assert int(sql(f"select steps from chronicles where {owner}"))==before+41
    print('Abismos OK • tutorial, telas, quedas, dedução SQL, quatro prêmios, recargas e repetição')
    raise SystemExit
assert 165<=cooldown(1)<=180
play(request(1),fail='unavailable')
play(request(2),version='aeterna/1',fail='UPDATE_REQUIRED')
start=play(request(2))
play(request(3),fail='in progress')
attempt=request(2,'finish',token=start['token'],moves=start['board']['cells'][:4])
def race(_):
    try:return play(attempt)['amount']
    except AssertionError as err:
        assert 'STALE_STATE' in str(err)
        return 0
with ThreadPoolExecutor() as pool:
    assert sorted(pool.map(race,range(2)))==[0,5]
assert 290<=cooldown(2)<=300
play(request(2,'finish',token=start['token'],moves=attempt['moves']),fail='CLOSED')
start=play(request(3))
assert play(request(3,'finish',token=start['token'],moves=[2],score=10000))['amount']==0
assert 140<=cooldown(3)<=150
release(1)
start=play(request(1))
sql(f"update aeterna_private.legacies set deadline=now()-interval '1 second' where {owner} and game=1")
assert play(request(1,'finish',token=start['token'],moves=[[x,i*300] for i,x in enumerate(start['board']['cells'][:25],1)]))['amount']==0

def solve(board,n):
    code="""import {routes,moves} from './tests/circuitos.mjs';
    const {tiles,targets}=JSON.parse(process.argv[1]);
    const paths=routes(tiles,targets,Number(process.argv[2]));
    if(paths.length!==2)throw Error('routes');
    console.log(JSON.stringify(paths.map(p=>moves(tiles,p))));"""
    return json.loads(subprocess.check_output(['node','--input-type=module','-e',code,json.dumps(board),str(n)]))
for l in range(1,6):
    release(3)
    start=play(request(3,level=l))
    solutions=solve(start['board'],l+4)
    moves=solutions[0]
    assert int(sql(f"select round(extract(epoch from deadline-started)) from aeterna_private.legacies where {owner} and game=3"))==135-15*l
    for path in solutions:
        assert sql(f"select aeterna_private.legacy_win(3,{l},board,'{json.dumps(path)}',1000) from aeterna_private.legacies where {owner} and game=3")=='t'
    assert play(request(3,'finish',token=start['token'],moves=moves))['amount']==[5,8,12,16,20][l-1]
    if l==5:continue
    release(2)
    start=play(request(2,level=l))
    assert play(request(2,'finish',token=start['token'],moves=start['board']['cells'][:3+l]))['amount']==[5,8,12,16,20][l-1]
assert int(sql(f"select sum(paid) from aeterna_private.legacies where {owner}"))==112
for i in range(5):
    release(2)
    start=play(request(2,level=2))
    play(request(2,'finish',token=start['token'],moves=start['board']['cells']))
release(2)
play(request(2),fail='unavailable')
for l in [5,5,2]:
    release(3)
    start=play(request(3,level=l))
    play(request(3,'finish',token=start['token'],moves=solve(start['board'],l+4)[1]))
assert int(sql(f"select sum(paid) from aeterna_private.legacies where {owner}"))==200
release(1)
play(request(1),fail='unavailable')
assert sql(f"select steps=(dados_json->>'steps')::int from chronicles where {owner}")=='t'
sql(f"update aeterna_private.legacies set cycle=cycle-1 where {owner}")
assert rpc(player,'world_clock')['activities']['paid']==0
assert play(request(1))['token']
print('OK • concorrência, repetição, prazos, 5 níveis, 10 vitórias, 200 Passos e reset')
def pulse(**opts):
    return rpc(player,'pulse',dict(request=request(1,region=1,**opts)))
for l in range(1,6):
    sql(f"update aeterna_private.pulses set available=null,wins=array[3,5,5,7,0] where {owner}")
    start=pulse(level=l)
    solution=json.loads(sql(f"select to_json(clues) from aeterna_private.pulses where {owner}"))
    assert pulse(action='finish',level=l,token=start['token'],answer=solution)['amount']==2
    seconds=int(sql(f"select round(extract(epoch from available-now())) from aeterna_private.pulses where {owner}"))
    assert (3+2*l)*60-4<=seconds<=(3+2*l)*60
print('OK • Pulso 5/7/9/11/13 min')
