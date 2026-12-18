"""Verifica os 40 habitats no módulo de Territórios em Chromium local.

Usa a interface real do repositório com uma RPC simulada, sem credenciais,
Supabase, Vercel ou dados de jogadores. Requer Python Playwright e Chromium.
"""
import json
import os
import shutil
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
PEOPLE = ['alvor', 'nyxel', 'ametis', 'solis', 'zefiro', 'florael',
          'coralim', 'rosalia', 'aquaris', 'rubion']
SLOTS = [8, 12, 18, 24]
RESIDENTS = [
    dict(id=i*4+n, people=p, home=n, name=f'Teste {p} {n}', depot=1,
         armed=[], forts=[0, 0, 0, 0], places={}, gold=0, revision=1)
    for i, p in enumerate(PEOPLE) for n in range(1, 5)
]
STATE = dict(me=RESIDENTS[0], people=RESIDENTS, room=500, stock={}, catalog={},
             trips=[], notices=[], birds=[], day=1,
             rules=dict(carts=[4, 5, 6, 6], capacity=[500, 1500, 4000, 10000],
                        slots=SLOTS, war=False, weakness={}, home_cost=[0, 1, 1, 1],
                        store_cost=[0, 1, 1, 1], defense_cost=[1, 1, 1, 1]))
HTML = '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="stylesheet" href="/riquezas.css"><link rel="stylesheet" href="/habitat.css">
<style>body{background:#0c1628;color:#efdfbd;margin:8px;font-family:Arial,sans-serif}
#wealth{max-width:1100px;margin:auto} *{box-sizing:border-box}</style></head>
<body><main id="wealth"></main>
<script>
window.fixture = '''+json.dumps(STATE)+''';
window.ascReady=true;
window.Vigilia={stop:()=>false};
window.Mundo={now:()=>Date.now()};
window.toasts=[];
window.showToast=x=>window.toasts.push(x);
window.sbClient={rpc:async()=>({data:structuredClone(window.fixture)})};
</script><script src="/riqueza-assets.js"></script>
<script src="/habitat.js"></script><script src="/riquezas.js"></script><script>Riquezas.tab('rotas');</script>
</body></html>'''


class Handler(SimpleHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    def do_GET(self):
        if self.path == '/__habitat_test__':
            body = HTML.encode('utf-8')
            self.send_response(200)
            self.send_header('Content-Type', 'text/html; charset=utf-8')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            super().do_GET()


def assert_scene(page, p, n):
    img = page.locator('.aetScene .aetGround')
    expected = f'/assets/riquezas/habitats/{p}/{p}_nivel_0{n}.webp'
    img.wait_for(state='visible')
    actual = img.evaluate('''async img=>{
      await img.decode();
      const rect=img.getBoundingClientRect();
      return {path:new URL(img.src).pathname, width:img.naturalWidth,
        height:img.naturalHeight, hidden:img.hidden,
        fit:getComputedStyle(img).objectFit, left:rect.left, right:rect.right,
        viewport:innerWidth, boxWidth:rect.width, boxHeight:rect.height,
        lazy:img.loading};
    }''')
    assert actual['path'] == expected, actual
    assert (actual['width'], actual['height']) == (1152, 864), actual
    assert not actual['hidden'] and actual['fit'] == 'contain', actual
    assert actual['boxWidth'] > 0 and actual['boxHeight'] > 0, actual
    assert actual['left'] >= -1 and actual['right'] <= actual['viewport']+1, actual
    assert actual['lazy'] == 'lazy', actual
    assert page.locator('#wealth .wg').last.locator('article').count() == SLOTS[n-1]
    assert page.evaluate('window.toasts.length') == 0


def main():
    server = ThreadingHTTPServer(('127.0.0.1', 0), partial(Handler, directory=str(ROOT)))
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    base = f'http://127.0.0.1:{server.server_port}'
    try:
        with sync_playwright() as pw:
            executable = os.environ.get('CHROMIUM_BIN') or shutil.which('chromium') or shutil.which('chromium-browser')
            browser = pw.chromium.launch(executable_path=executable, headless=True)
            try:
                for width, height in [(360, 800), (1280, 900)]:
                    page = browser.new_page(viewport={'width': width, 'height': height})
                    errors, missing_habitats, missing_other = [], [], set()
                    page.on('pageerror', lambda err: errors.append(str(err)))
                    def response(resp):
                        if resp.status >= 400 and '/assets/riquezas/' in resp.url:
                            if '/habitats/' in resp.url:
                                missing_habitats.append(resp.url)
                            else:
                                missing_other.add(resp.url.split('/assets/riquezas/', 1)[1])
                    page.on('response', response)
                    page.goto(base+'/__habitat_test__')
                    page.get_by_role('button', name='Territórios', exact=True).click()
                    for i, p in enumerate(PEOPLE):
                        for n in range(1, 5):
                            # Visita pelo mapa real, como outro jogador simulado.
                            other_id = 2 if i*4+n == 1 else 1
                            page.evaluate('(id)=>window.fixture.me=window.fixture.people.find(x=>x.id===id)', other_id)
                            page.get_by_role('button', name='Atualizar', exact=True).click()
                            page.get_by_role('button', name='Mapa global', exact=True).click()
                            page.locator('svg.world g[data-act="region"]').nth(i).click()
                            page.locator('svg.world g[data-act="visit"]').nth(n-1).click()
                            assert_scene(page, p, n)
                            # Meu habitat, com os dados simulados de proprietário.
                            page.evaluate('(id)=>window.fixture.me=window.fixture.people.find(x=>x.id===id)', i*4+n)
                            page.get_by_role('button', name='Atualizar', exact=True).click()
                            page.get_by_role('button', name='Meu habitat', exact=True).click()
                            assert_scene(page, p, n)
                            if p=='aquaris' and n==4 and os.environ.get('HABITAT_SCREENSHOT_DIR'):
                                dest=Path(os.environ['HABITAT_SCREENSHOT_DIR'])
                                dest.mkdir(parents=True, exist_ok=True)
                                page.locator('.aetScene').screenshot(path=str(dest/f'aquaris-04-{width}.png'))
                    assert not errors, errors
                    assert not missing_habitats, missing_habitats
                    print(f'OK {width}px: 40 próprios e 40 visitados; imagens, proporção, slots, sem 404 de habitat ou erro JS.')
                    print('Arte de outras categorias ainda ausente (não coberta neste pacote):', ', '.join(sorted(missing_other)))
                    page.close()
            finally:
                browser.close()
    finally:
        server.shutdown()
        server.server_close()


if __name__ == '__main__':
    main()
