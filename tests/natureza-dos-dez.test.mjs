import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const read=f=>readFileSync(f,'utf8');
const styles=['Bastião','Sombra','Sentinela','Arcanista'];
const fixture=(species='alvor',day=1,style='Bastião')=>{
 const state={creatureId:species,realDay:day,style,initialized:true,raptureDay:Math.max(0,day-60),p22:{used:{exp:['old']},traits:{coragem:9}},expeditionsTotal:50};
 const ctx={Mundo:runInNewContext(read("mundo-vivo.js")+";Mundo"),window:{},state,document:{getElementById:()=>null},console};
 for(const f of ['natureza-catalogo.js','part22-narratives.js','part23-memory.js'])runInNewContext(read(f),ctx);
 return ctx;
};
test('2000 IDs e enunciados, 50 por fase e espécie, quatro escolhas válidas e sombrias',()=>{
 const ctx=fixture(),catalog=ctx.window.NaturezaDez;const ids=new Set(),prompts=new Set();
 for(const species of Object.keys(catalog.profiles)){
   const list=catalog.catalog(species);assert.equal(list.length,200);
   for(let phase=1;phase<=4;phase++)assert.equal(list.filter(x=>x.phase===phase).length,50);
   for(const s of list){ids.add(s.id);prompts.add(s.prompt);assert.equal(s.choices.length,4);assert.equal(new Set(s.choices.map(c=>c.label)).size,4);assert.ok(s.choices.every(c=>c.label&&c.text&&c.trait&&[0,1,2].includes(c.quality)));assert.ok(['traidor','corrupto','intimidador','impiedoso','mentiroso','vingativo','egoísta','ganancioso'].includes(s.choices[3].trait));}
 }
 assert.equal(ids.size,2000);assert.equal(prompts.size,2000);
});
test('Todas as espécies, estilos, fases e atividades retornam escolhas de quatro opções',()=>{
 const ctx=fixture(),game=ctx.window.aeterna22;
 for(const species of Object.keys(ctx.window.NaturezaDez.profiles))for(const style of styles)for(const day of [1,5,6,20,21,59,60,61,62,63]){
   Object.assign(ctx.state,{creatureId:species,style,realDay:day,p22:{used:{},traits:{}},p23:undefined});
   for(const kind of day<=60?['exp']:['prova','fenda','espectro','ancestral','oraculo']){
    const pool=game.eligible(kind);assert.ok(pool.length);assert.ok(pool.every(s=>s.id.startsWith('nd-'+species)&&s.choices.length===4));
    const rounds=game.draw(kind,12);assert.ok(rounds.every(s=>s&&s.choices.length===4));
   }
 }
});
test('Sessão antiga intacta, quarta opção contabilizada e progressão existente preservada',()=>{
 const ctx=fixture('aquaris',25),game=ctx.window.aeterna22;
 const legacy={round:1,score:2,rounds:[{id:'old',choices:[{label:'a'},{label:'b'},{label:'c'}]}]};
 ctx.state.expeditionActive=structuredClone(legacy);
 const scene=game.pick('exp'),c=scene.choices[3];game.record(c,scene);game.record(c,scene);
 assert.equal(ctx.state.p22.traits.coragem+(c.trait==='coragem'?0:ctx.state.p22.traits[c.trait]),10);
 assert.equal(ctx.state.expeditionsTotal,50);
 assert.deepEqual(ctx.state.expeditionActive,legacy);
 assert.ok(ctx.state.p22.used.exp.includes('old'));
});
test('Banco remoto prevalece sobre edição embarcada para a espécie',async()=>{
 const ctx=fixture('rubion',25),catalog=ctx.window.NaturezaDez;
 const rows=catalog.catalog('rubion').map(scene=>({scene:{...scene,prompt:scene.prompt+' remoto'}}));
 ctx.sbClient={from:t=>{assert.equal(t,'aeterna_narratives');return{select:()=>({eq:(k,v)=>{assert.equal(v,'rubion');return{order:()=>({order:()=>({limit:async()=>({data:rows})})})}}})}}};
 await ctx.window.aeterna22.load('rubion');assert.ok(ctx.window.aeterna22.eligible('exp').every(x=>x.prompt.endsWith(' remoto')));
});
