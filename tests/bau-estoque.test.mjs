import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const source=fs.readFileSync('riquezas.js','utf8');
const catalog=Object.fromEntries([
 {id:'attack_3',label:'Crista de impacto',kind:'gear',effect:'attack',slot:'attack',tier:3,value:200},
 {id:'speed_2_coralim',label:'Membrana de impulso · Coralim',kind:'gear',effect:'speed',slot:'speed',people:'coralim',tier:2,value:100},
 {id:'counter',label:'Véu da Imprecisão',kind:'counter',effect:'Sentinela',tier:3,value:100},
 {id:'small',label:'Escudo Comum',kind:'use',value:6,price:100},
 {id:'wood',label:'Madeira',kind:'material',price:50,lot:100},
 {id:'aspect',label:'Aspecto',kind:'aspect',slot:'aspect'},
].map(x=>[x.id,x]));
function setup(){
 const storage=new Map(),root={addEventListener(){}};
 const ctx={document:{getElementById:()=>root,addEventListener(){}},ArteReino:{people:{coralim:'Coralim'},item:()=>''},location:{search:''},URLSearchParams,sessionStorage:{getItem:()=>null},localStorage:{getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v)},state:{chronicleCode:'TEST'},Mundo:{fmt:x=>String(x),now:()=>0}};
 vm.createContext(ctx);
 vm.runInContext(source.replace('return {syncPayments,chestUnread,primeChest','return {bag,chest,shop,updateWealthChest,setFixture(x){({data,me,r,catalog}=x)},setCategory(x){category=x},setFilter(x){bagSlot=x},syncPayments,chestUnread,primeChest'),ctx);
 const data={stock:{attack_3:[1,0,0],speed_2_coralim:[1,0,0],counter:[1,0,0],small:[1,0,1],wood:[100,0,100],aspect:[1,0,0]},places:{attack:'attack_3',speed:'speed_2_coralim',choice:'counter',aspect:'aspect'},room:500};
 ctx.Riquezas.setFixture({catalog,data,me:{code:'TEST',style:'Sombra',people:'coralim',gold:1000},r:{shop:true,military_rules:{version:'B2-1',counter_multiplier:1,gear_attack_pct:{generic:{attack:100},racial:{speed:60}}}}});
 return {app:ctx.Riquezas,data,ctx};
}
test('Estoque mostra equipamento equipado uma vez, pontos e reserva separada',()=>{
 const {app,data}=setup();let html=app.bag();
 assert.equal((html.match(/Crista de impacto/g)||[]).length,1);
 assert.match(html,/\+200/);assert.match(html,/\+60/);assert.match(html,/\+40/);
 assert.doesNotMatch(html,/Coralim|Escudo Comum|Madeira|Aspecto|Desmontar/);
 data.stock.attack_3=[2,0,1];html=app.bag();
 assert.equal((html.match(/Crista de impacto/g)||[]).length,2);assert.match(html,/Desmontar · 40%/);
});
test('Baú separa itens de equipamentos e recursos, alerta ao receber e limpa ao abrir',()=>{
 const {app,data}=setup();assert.match(app.chest(),/Escudo Comum/);assert.doesNotMatch(app.chest(),/Crista de impacto|Madeira/);
 app.updateWealthChest();assert.equal(app.chestUnread(),2);app.chestUnread(true);assert.equal(app.chestUnread(),0);
 data.stock.small=[2,0,2];app.updateWealthChest();assert.equal(app.chestUnread(),1);
 app.setCategory('aspect');assert.match(app.chest(),/Retirar/);assert.doesNotMatch(app.chest(),/Escudo Comum/);
});
test('Mercado mantém preço e quantidade',()=>{
 const {app}=setup();assert.match(app.shop(),/50 Áureos/);assert.match(app.shop(),/100 unidades/);
});
