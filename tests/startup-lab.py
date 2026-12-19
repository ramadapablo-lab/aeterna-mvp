"""Chromium local: todos os recursos e SDK interceptados, sem conexão ao Supabase.
Uso: python tests/startup-lab.py /caminho/da/base
Tempos controlados de atraso das RPCs e imagem oculta; não são medições de produção.
"""
import asyncio, json, mimetypes, statistics, sys, os
from pathlib import Path
from urllib.parse import urlsplit, unquote
from playwright.async_api import async_playwright

SDK = r"""
const wait=()=>new Promise(r=>setTimeout(r,80));
const ok=data=>({data,error:null});
window.supabase={createClient:()=>({
 auth:{getUser:async()=>{await wait();return ok({user:{id:'11111111-1111-1111-1111-111111111111'}})},onAuthStateChange(){},signOut:async()=>ok(null)},
 channel(){return{on(){return this},subscribe(){return this}}},removeChannel(){},
 from(){return{select(){return this},eq(){return this},order(){return this},limit:async()=>ok([]),range:async()=>ok([]),maybeSingle:async()=>{await wait();return ok(null)}}},
 rpc:async(name)=>{await wait();if(name==='world_clock')return ok({era:1,day:7,ms:Date.now(),vigil:{mode:'live',revision:1,minimum:5,maximum:5},wealth:{},aureos:0});if(name==='pin_ready')return ok(true);if(name==='conflict_book')return ok({});return ok([])}
})};
"""
async def run_one(browser, root, viewport, mobile):
    ctx=await browser.new_context(viewport=viewport,is_mobile=mobile,has_touch=mobile,device_scale_factor=1)
    page=await ctx.new_page();errors=[]; requests=[]
    page.on('pageerror',lambda e:errors.append(str(e)))
    async def route(r):
        url=urlsplit(r.request.url)
        if url.hostname=='cdn.jsdelivr.net' and '@supabase/supabase-js' in url.path:
            await r.fulfill(body=SDK,content_type='application/javascript');return
        if url.hostname!='aeterna-lab.invalid':
            await r.abort();return
        path=(root/unquote(url.path.lstrip('/'))).resolve()
        if root.resolve() not in path.parents or not path.is_file():
            await r.fulfill(status=404,body='');return
        requests.append(path.name)
        if path.name=='ravena_trono.jpg':await asyncio.sleep(1.2)
        await r.fulfill(path=str(path),content_type=mimetypes.guess_type(path)[0] or 'application/octet-stream')
    await page.route('**/*',route)
    await page.add_init_script("""new MutationObserver(()=>{if(window.__gateTime==null&&document.getElementById('gameMainWrapper')&&!document.getElementById('ascAuthGate'))window.__gateTime=performance.now()}).observe(document,{childList:true,subtree:true});""")
    try:
        await page.goto('http://aeterna-lab.invalid/index.html',wait_until='domcontentloaded')
        await page.wait_for_function("typeof ascReady!=='undefined'&&ascReady&&!document.getElementById('ascAuthGate')")
        await page.wait_for_timeout(150)
        result=await page.evaluate("({gate:window.__gateTime||performance.now(),ready:ascReady,day:Mundo.day(),width:innerWidth})")
        assert result['ready'] and result['day']==7 and not errors,errors
        result['ravenaRequested']='ravena_trono.jpg' in requests
        return result
    finally:await ctx.close()

async def main():
    current=Path.cwd();base=Path(sys.argv[1]).resolve()
    async with async_playwright() as p:
        browser=await p.chromium.launch(executable_path=os.environ.get('CHROMIUM_EXECUTABLE') or None,args=['--no-sandbox'])
        out={}
        for label,viewport,mobile in [('desktop',{'width':1366,'height':844},False),('mobile',{'width':390,'height':844},True)]:
            group={}
            for name,root in [('base',base),('candidato',current)]:
                values=[await run_one(browser,root,viewport,mobile) for _ in range(3)]
                group[name]={'median_ms':round(statistics.median(x['gate'] for x in values)),'runs':values}
            out[label]=group
        await browser.close()
        print(json.dumps(out,ensure_ascii=False,indent=2))
asyncio.run(main())
