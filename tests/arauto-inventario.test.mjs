import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const html=fs.readFileSync('index.html','utf8'), riqueza=fs.readFileSync('riquezas.js','utf8');
test('apresentação: quatro cards, replay sem nova gravação, conclusão salva na nuvem',()=>{
 const ids=new Map(),element=id=>{if(!ids.has(id)){let hidden=true;ids.set(id,{classList:{contains:()=>hidden,remove:()=>hidden=false,add:()=>hidden=true},focus(){}})}return ids.get(id)};
 const state={ravenaSeen:false};let saves=0;
 const ctx={document:{getElementById:element},Image:class{},state,renderAll:sync=>{assert.equal(sync,true);saves++}};
 vm.createContext(ctx);vm.runInContext(html.slice(html.indexOf('    const welcomeCards='),html.indexOf('    function chooseExistingPortrait()')),ctx);
 for(let i=1;i<=4;i++)assert.ok(fs.existsSync('assets/apresentacao/card_0'+i+'.webp'));
 assert.ok(fs.existsSync('assets/apresentacao/arauto.webp'));
 ctx.openRavenaWelcomeModal();assert.match(element('welcomeArt').src,/card_01/);
 ctx.advanceWelcome(1);ctx.advanceWelcome(1);ctx.advanceWelcome(1);
 assert.match(element('welcomeArt').src,/card_04/);ctx.advanceWelcome(1);
 assert.equal(state.ravenaSeen,true);assert.equal(saves,1);
 ctx.openAeternaPresentation(true);ctx.enterAeternaFromRavena();assert.equal(saves,1);
 assert.match(html,/ravenaSeen: true/);assert.match(html,/if\(row\)\{state\.ravenaSeen=true;/);
});
test('Loja independente antes de Legado',()=>{
 const nav=html.match(/<nav id="ascensaoAreas"[^>]*>(.*?)<\/nav>/s)[1];
 assert.match(nav,/data-area="rotas,estoque,forja,runas,mercado,bau"/);
 assert.ok(nav.indexOf('data-area="loja"')<nav.indexOf('>Legado<'));
 assert.equal((nav.match(/data-area="loja"/g)||[]).length,1);
});
test('Foco é nome de uma categoria, slots e filtros internos preservados',()=>{
 assert.match(riqueza,/focus:'Foco'/);
 assert.match(riqueza,/a.effect===forgeSlot/);
 assert.match(riqueza,/a.effect===bagSlot/);
 assert.match(riqueza,/shopKind/);
 assert.ok(!riqueza.includes("focus:'Essência'"));
});
test('cache somente da Alvor II alterado',()=>{
 const ctx={window:{}};vm.createContext(ctx);vm.runInContext(fs.readFileSync('portraits.js','utf8'),ctx);
 const path=ctx.window.getCreaturePortraitPath;
 assert.match(path({creatureId:'alvor',portraitVariant:'f',phaseTier:2}),/alvor_f_nivel_02\.webp\?v=12$/);
 assert.match(path({creatureId:'alvor',portraitVariant:'f',phaseTier:4}),/alvor_f_nivel_04\.webp\?v=11$/);
});
