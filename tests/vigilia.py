"""Somente laboratório descartável com GoTrue e PostgREST locais."""
import hashlib,hmac,json,os,secrets,subprocess,uuid,time
from concurrent.futures import ThreadPoolExecutor
from urllib.request import Request,urlopen
from urllib.error import HTTPError

def sql(query):
    return subprocess.run(['psql','-XqAt','-v','ON_ERROR_STOP=1'],input=query,
                          capture_output=True,text=True,check=True).stdout.strip()

assert os.environ['PGHOST'].startswith('/tmp/vig.') and not sql('show listen_addresses')
assert os.environ['PGRST_SERVER_HOST']==os.environ['GOTRUE_API_HOST']=='127.0.0.1'
def post(port,path,data,token=None,version='aeterna/1',fail=None):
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
def login(admin):
    data=dict(email=secrets.token_hex(8)+'@example.org',password=secrets.token_hex(20))
    auth=os.environ['GOTRUE_API_PORT']
    uid=str(uuid.UUID(post(auth,'signup',data)['user']['id']))
    if admin:
        sql(f"""update auth.users set raw_app_meta_data=raw_app_meta_data||'{{"aeterna_admin":true}}'
             where id='{uid}'""")
    if not admin: browser_account.update(data)
    token=post(auth,'token?grant_type=password',data)['access_token']
    assert not rpc(token,'pin_ready')
    sid=str(uuid.UUID(sql(f"select id from auth.sessions where user_id='{uid}' order by created_at desc limit 1")))
    pin=str(secrets.randbelow(1000000)).zfill(6)
    key=hmac.digest(secrets.token_bytes(32),(uid+':'+pin).encode(),'sha256')
    proof=hashlib.scrypt(key,salt=uid.encode(),n=16384,r=8,p=1,dklen=32).hex()
    if not admin: browser_proof.append(proof)
    assert 'ready' in sql(f"select public.pin_access('create','{secrets.token_hex(32)}','{uid}','{sid}','{proof}')")
    assert rpc(token,'pin_ready')
    return token

browser_account={}
browser_proof=[]
digest="select md5(string_agg(to_jsonb(c)::text,'' order by chronicle_code)) from chronicles c"
before=sql(digest)
admin,player=login(True),login(False)
def clock():return rpc(player,'world_clock')['vigil']
def change(mode):
    data=dict(target=mode,observed=clock()['revision'])
    rpc(player,'vigil_admin',data,fail='42501')
    assert rpc(admin,'vigil_admin',data)['mode']==mode
    rpc(admin,'vigil_admin',data,fail='STALE_REVISION')
    assert clock()['mode']==mode
rpc(player,'agent_admin',fail='42501')
assert clock()['mode']=='maintenance'
rpc(admin,"vigil_admin",dict(observed=clock()["revision"],target="live"),version=None,fail="UPDATE_REQUIRED")
for name,args in [('save_world',dict(snapshot={},expected=None,world_era=1)),('pulse',dict(request=dict(action='status'))),
                  ('realm_partner',dict(my_code='X',other_code='Y',enabled=True)),
                  ('realm_raid',dict(my_code='X',other_code='Y',team_mode=False,request_id=str(uuid.uuid4()),expected=None)),
                  ('share_traits',dict(my_code='X',visible=True)),('game_heartbeat',{})]:
    rpc(player,name,args,fail='MAINTENANCE')
    for v in (None,'aeterna/0','aeterna/99'):
        rpc(player,name,args,version=v,fail='UPDATE_REQUIRED')
post(os.environ['PGRST_SERVER_PORT'],'reino_logs',dict(actor_code='ADMIN',action_type='admin_broadcast',
    message='lab',target_code='ALL',steps_delta=0),admin,fail='MAINTENANCE')
change('prepare')
rpc(player,'pulse',dict(request=dict(action='start')),fail='PREPARING')
rpc(player,'save_world',dict(snapshot={},expected=None,world_era=1),fail='PREPARING')
rpc(player,'game_heartbeat')
def motor(on):
    return rpc(admin,'agent_admin',dict(config=dict(enabled=on,maintenance=False,batch=4,quota=384)))
assert motor(True)['enabled']
tick='select aeterna_private.agent_tick()'
assert sql(tick)=='0'
change('live')
full=rpc(player,'kingdom_profiles',dict(known=None))
assert len(full['agents'])==20
delta=rpc(player,'kingdom_profiles',dict(known=full['tag']))
assert delta['agents'] is None
print('Bytes JSON',*[len(json.dumps(x,ensure_ascii=False).encode()) for x in (full,delta)])
rpc(player,'recent_realm_events')
with ThreadPoolExecutor() as pool:
    lock=pool.submit(sql,"begin; select * from aeterna_private.vigil for share; select pg_sleep(1);commit")
    time.sleep(.2)
    change('maintenance')
    assert lock.done() or lock.result()
assert sql(tick)=='0'
change('live')
job=sql("select cron.schedule('vigil-lab','3 seconds','select aeterna_private.agent_tick()')")
try:
    time.sleep(7)
    assert sql(f"select count(*) from cron.job_run_details where jobid={int(job)} and status='succeeded'") not in ('','0')
    print('Cron',sql('select processed,failures from aeterna_private.autonomous_settings'))
    assert sql('select last_slot is not null and failures=0 from aeterna_private.autonomous_settings')=='t'
finally:
    sql("select cron.unschedule('vigil-lab')")
    motor(False)
    change('maintenance')
assert before==sql(digest)
print('OK • Auth, PIN no banco, perfis, permissões, estados, cron e crônicas')

# Usar a distribuição do SDK já carregada pelo jogo, fornecida localmente.
from pathlib import Path
from playwright.sync_api import sync_playwright
import re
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
            page.evaluate('aeternaPart1.start()')
            page.evaluate('ascCloudQueue')
            assert page.evaluate('!!state.expeditionActive && !pendingRetry()')
            change('prepare')
            page.evaluate('Mundo.sync()')
            page.evaluate('aeternaPart1.farm()')
            assert page.evaluate('!state.farmActive && Vigilia.notice.includes("pendentes")')
            for n in range(3):
                page.evaluate('aeternaPart1.choose(0)')
                page.evaluate('ascCloudQueue')
            page.wait_for_function('state.expeditionsTotal===1 && !pendingRetry()')
            change('maintenance')
            page.evaluate('Mundo.sync()')
            assert page.locator('#vigilPause').is_visible()
            assert page.evaluate("document.querySelector('#vigilPause').offsetWidth<=innerWidth")
            change('live')
            page.evaluate('Mundo.sync()')
            page.set_viewport_size(dict(width=1366,height=850))
            offline=True
            page.evaluate('aeternaPart1.farm()')
            page.evaluate('ascCloudQueue')
            assert page.evaluate('!!pendingRetry()')
            offline=False
            page.reload()
            page.wait_for_function('ascReady && !!state.farmActive && !pendingRetry()')
            assert page.evaluate('state.expeditionsTotal===1 && state.expeditionCharges===4')
            assert page.evaluate('!document.querySelector("#vigilPause").open')
            # Reenviar simultaneamente a mesma conclusão da crônica, sem trocar o last_seen.
            row=json.loads(sql(f"select row_to_json(c) from chronicles c where owner_id='{uid}'"))
            payload=dict(snapshot=row['dados_json'],expected=row['last_seen'],world_era=rpc(player,'world_clock')['era'])
            def repeat(_):
                try:
                    return bool(rpc(player,'save_world',payload)['last_seen'])
                except AssertionError as error:
                    if 'STALE_STATE' not in str(error):raise
                    return False
            with ThreadPoolExecutor() as pool:
                assert sorted(pool.map(repeat,range(2)))==[False,True]
            assert int(sql(f"select steps from chronicles where owner_id='{uid}'"))==row['steps']
            assert not errors,errors
            print('OK • navegador, expedição, coleta desconectada e retorno')
        finally:
            print('Erros',errors[:3])
            browser.close()
change('live')
try: browser_test()
finally:change('maintenance')
