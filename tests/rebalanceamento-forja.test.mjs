import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {JSDOM} from 'jsdom';
test('Forja: pontos, requisitos, categorias e contrapesos sem consultar outro painel',async t=>{
 const {window:w}=new JSDOM('<div id="tab-forja"></div><section id="wealth"></section>',{runScripts:'outside-only',pretendToBeVisual:true});t.after(()=>w.close());
 const catalog={
 attack_1:{id:'attack_1',label:'Crista de impacto',kind:'gear',tier:1,effect:'attack',slot:'attack',value:50,recipe:{wood:150}},
 eye1:{id:'eye1',label:'Olho do Revelador',kind:'counter',tier:3,effect:'Sombra',value:100,recipe:{crystal:200,shard:50}},
 ward_1:{id:'ward_1',label:'Totem de defesa · Comum',kind:'decor',tier:1,military_defense_points:25,recipe:{wood:150}},
 wood:{id:'wood',kind:'material',label:'Madeira'},crystal:{id:'crystal',kind:'material',label:'Cristal'},shard:{id:'shard',kind:'material',label:'Fragmento'}};
 w.ascReady=true;w.Vigilia={stop:()=>false};w.Mundo={fmt:String,setGold(){},now:Date.now};w.showToast=()=>{};
 let calls=0;
 w.sbClient={rpc:async()=>{calls++;return {data:{me:{id:1,revision:0,gold:0,depot:1,people:'coralim',style:'Sombra'},room:500,catalog,rules:{shop:true,capacity:[500],military_rules:{version:'B2-1',counter_multiplier:1},production_times:{craft:[10,20,40,60,120,240]}},stock:{wood:[150,0,150]},production:[]}};}};
 w.eval(readFileSync('riqueza-assets.js','utf8')+'\n'+readFileSync('riquezas.js','utf8'));w.Riquezas.tab('forja');await new Promise(r=>setTimeout(r,10));
 assert.match(w.document.querySelector('.forge-benefit').textContent,/50 pts ataque/);
 assert.match(w.document.querySelector('.forge-cost').textContent,/150/);
 assert.equal(w.document.querySelector('[data-act="craft"]').disabled,false);
 const filter=[...w.document.querySelectorAll('[data-act="forgeFilter"]')].find(b=>b.textContent==='Contrapesos');filter.click();
 assert.match(w.document.querySelector('.forge-benefit').textContent,/100 pts/);
 assert.equal(w.document.querySelector('[data-act="craft"]').disabled,true);
 assert.equal(calls,1);
});
