import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
test('80 distinct portrait files, 3:4 assets and legacy personas',()=>{
 const ctx={window:{}};vm.createContext(ctx);vm.runInContext(fs.readFileSync('portraits.js','utf8'),ctx);
 const names=new Set();
 for(const {id} of ctx.window.AETERNA_CREATURES){
  for(const portraitVariant of ['m','f'])for(let phaseTier=1;phaseTier<=4;phaseTier++){
   let path=ctx.window.getCreaturePortraitPath({creatureId:id,portraitVariant,phaseTier}).split('?')[0];
   assert.ok(fs.existsSync(path),path);names.add(path);
  }
  assert.ok(fs.existsSync(ctx.window.getCreaturePortraitPath({creatureId:id,phaseTier:2}).split('?')[0]));
 }
 assert.equal(names.size,80);
 const html=fs.readFileSync('index.html','utf8');assert.ok(html.includes('aspect-ratio:3/4'));assert.ok(html.indexOf('id="rareAlert"')>html.indexOf('id="portraitFrame"'));
 for(const m of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/g))if(!m[1].includes('src=')&&m[2].trim())new vm.Script(m[2]);
});
test('Corvo reads actual server report, respects concealment and handles empty data',()=>{
 const s=fs.readFileSync('riquezas.js','utf8');
 const ctx={data:{people:[{id:2,name:'Teste',people:'coralim'}]},art:{people:{coralim:'Coralim'}},forts:['Barreira'],slots:{attack:'Ataque'},esc:x=>String(x??''),time:x=>String(x),button:(op,txt)=>txt,fmt:x=>String(x),label:x=>x};
 vm.createContext(ctx);vm.runInContext(s.slice(s.indexOf(' function reportCard('),s.indexOf(' function map()')),ctx);
 const b={target:2,arrival:'2026-12-21T12:17:44Z'};
 let h=ctx.reportCard({...b,report:{escudo:'2026-12-21T13:00:00Z','égide':null,defesas:null,exposto:null,equipado:null}});
 for(const t of ['Relatório do Corvo','Teste','Recursos expostos','Nenhum registrado','Escudo:','Égide: Inativo'])assert.ok(h.includes(t),t);
 h=ctx.reportCard({...b,report:{exposto:{wood:12},equipado:{attack:'sword'},defesas:{1:2},escudo:null,'égide':null}});
 for(const t of ['wood: 12','Ataque: sword','Barreira · nível 2'])assert.ok(h.includes(t),t);
 assert.ok(!ctx.reportCard({...b,report:{oculto:true}}).includes('Recursos expostos'));
});
