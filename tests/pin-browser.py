"""Teste de interface sem conexão com o Supabase ou o deploy real."""
from pathlib import Path
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright

with sync_playwright() as api:
    browser=api.chromium.launch(executable_path='/usr/bin/chromium',headless=True)
    for width in (390,1366):
        page=browser.new_page(viewport={'width':width,'height':844},is_mobile=width==390)
        errors=[]
        page.on('pageerror',lambda e:errors.append(str(e)))
        page.on('console',lambda m:errors.append(m.text) if m.type=='error' else None)
        known={'device':False,'registered':False}
        def route(r):
            url=urlparse(r.request.url)
            if url.hostname=='cdn.jsdelivr.net':
                return r.fulfill(content_type='application/javascript',body="""
                  let session=null;
                  window.supabase={createClient:()=>({auth:{
                    getSession:async()=>({data:{session}}),
                    signInWithOtp:async()=>({}),
                    verifyOtp:async()=>{session={access_token:'mock'};return {}},
                    setSession:async s=>{session=s;return {}}
                  }})};
                """)
            if url.hostname!='example.invalid':return r.abort()
            if url.path=='/api/pin':
                data=r.request.post_data_json
                op=data['op']
                if op=='device':
                    mode='pin' if known['device'] else 'email'
                elif op=='status':
                    mode='confirm' if known['registered'] else 'create'
                elif op in ('create','reset','confirm','check'):
                    mode='ready' if data['pin']=='001234' else 'wrong'
                    if mode=='ready':known.update(device=True,registered=True)
                else:
                    raise ValueError(op)
                result={'mode':mode,'email':'jogo@example.invalid'}
                if op=='check' and mode=='ready':result['session']={'access_token':'mock','refresh_token':'mock'}
                return r.fulfill(json=result)
            if url.path in ('/acesso.html','/acesso.js'):return r.fulfill(path=Path(url.path[1:]))
            if url.path=='/':return r.fulfill(content_type='text/html',body='<h1>Jogo</h1>')
            return r.fulfill(status=204)
        page.route('**/*',route)
        page.set_default_timeout(15000)
        def visit():page.goto('https://example.invalid/acesso.html')
        def verify():
            page.fill('#token','123456')
            page.click('#verify button')
        def enter(create=False):
            page.fill('#pin','001234')
            if create:page.fill('#confirmation','001234')
            page.click('#enter')
            page.wait_for_url('https://example.invalid/')
        visit()
        page.fill('#email','jogo@example.invalid')
        page.click('#login button')
        verify()
        enter(True)
        visit()
        page.fill('#pin','123456')
        page.click('#enter')
        page.get_by_text('PIN incorreto.',exact=False).wait_for()
        enter()
        visit()
        page.click('#forgot')
        verify()
        page.click('#forgot')
        enter(True)
        known['device']=False
        visit()
        page.wait_for_selector('#email')
        assert not page.is_visible('#pin')
        assert not errors,errors
        print(width,'PIN OK')
        page.close()
    browser.close()
