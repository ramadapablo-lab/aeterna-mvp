import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext,Script} from 'node:vm';
import {JSDOM} from 'jsdom';
const read=file=>readFileSync(file,'utf8');
const styles=['Bastião','Sombra','Sentinela','Arcanista'];
const size={exp:100,fenda:40,espectro:30,ancestral:15,oraculo:15,prova:40};
const files=['part22-narratives.js','part23-memory.js','part1-expeditions.js','part2-rapture.js','part21.js'];
function fixture(day=1,style=styles[0]){
  const diary={};
  const context={Mundo:runInNewContext(read("mundo-vivo.js")+";Mundo"),window:{},state:{initialized:true,style,realDay:day,steps:0},document:{getElementById:()=>diary}};
  for(const f of files.slice(0,2))runInNewContext(read(f),context);
  return {ctx:context,diary,game:context.window.aeterna22,memory:context.window.aeterna23};
}
const daily=JSON.parse(read(files[2]).match(/const dfDailyPrompts=([\s\S]*?);\n  function dfDailyPrompt/)[1]);
test('Sintaxe de scripts e blocos da página',()=>{
  for(const f of [...files,'acesso.js','portraits.js'])new Script(read(f),{filename:f});
  for(const [,code] of read('index.html').matchAll(/<script[^>]*>([\s\S]*?)<\/script>/gi))new Script(code);
});
test('300 premissas, distribuição, ações, traços, magia e similaridade lexical',()=>{
  const {game,memory}=fixture();
  const ids=[],texts=[],traits={};
  for(const [k,n] of Object.entries(size)){
    const rows=game.bank[k].filter(x=>x.id.startsWith('df-'));
    assert.equal(rows.length,n);
    for(const r of rows){
      ids.push(r.id);texts.push(r.prompt);
      assert.equal(new Set(r.choices.map(x=>x.label)).size,3);
      assert.equal(r.choices.map(x=>x.quality).sort().join(''),'012');
      for(const c of r.choices){
        assert.ok(c.text&&c.trait&&c.label,r.id);
        traits[c.trait]=1;
        if(/conjurar|feitiço|magia|encantamento|arcana|mana\b|dissipar sua aura/i.test(c.label))assert.equal(r.style,'Arcanista',r.id);
      }
    }
  }
  assert.equal(Object.keys(traits).length,16);
  assert.equal(memory.personality(traits).length,16);
  for(const style of styles){
    assert.equal(daily[style].length,15);
    daily[style].forEach((text,i)=>{ids.push(style+i);texts.push(text)});
  }
  assert.equal(new Set(ids).size,300);
  assert.equal(new Set(texts).size,300);
  const words=texts.map(x=>new Set(x.toLowerCase().match(/[a-zà-ú]{4,}/g)));
  for(const [i,a] of words.entries())for(const [j,b] of words.slice(0,i).entries()){
    const shared=[...a].filter(w=>b.has(w)).length;
    assert.ok(shared/(a.size+b.size-shared)<0.65,texts[i]+' / '+texts[j]);
  }
});
test('Estilo, faixas de maturidade, ciclos completos e preservação do histórico',()=>{
  for(const style of styles)for(const day of [1,5,6,20,21,44,45,59,60,61,62,63]){
    for(const k of Object.keys(size)){
      const {game,ctx}=fixture(day,style);
      const available=game.eligible(k);
      if((k==='exp')!==(day<=60)){assert.equal(available.length,0);continue}
      assert.ok(available.some(x=>!x.style));
      const seen=new Set();
      let last;
      for(let i=0;i<available.length;i++){
        const x=game.pick(k);
        assert.ok(x.minDay<=day&&(!x.style||x.style===style));
        assert.ok(!seen.has(x.id),x.id);
        last=x.id;seen.add(x.id);
        // Próximo dia elegível para evento raro, sem mudar a fase em teste.
        delete ctx.state.p22.rareDay;
      }
      assert.notEqual(game.pick(k).id,last);
      assert.equal(ctx.state.p22.history[k].length,available.length);
    }
  }
});
test('Uma ocorrência rara por dia e prioridade para estreias ao mudar de fase',()=>{
  const {ctx,game}=fixture();
  ctx.state.p22={used:{exp:game.eligible('exp').filter(x=>!x.rare).map(x=>x.id)}};
  assert.ok(game.pick('exp').rare);
  ctx.state.realDay=26;
  const unused=game.eligible('exp').filter(x=>!ctx.state.p22.used.exp.includes(x.id));
  const next=game.pick('exp');
  assert.ok(unused.some(x=>x.id===next.id));
  for(let i=0;i<160;i++)game.pick('exp');
  assert.equal(ctx.state.p22.rareDay,26);
  for(let i=0;i<100;i++)assert.ok(!game.pick('exp').rare);
});
test('Diário atualiza 1/50, barras proporcionais e registros anteriores',()=>{
  const {game,ctx,diary}=fixture(26);
  ctx.state.p22={used:{exp:['exp-0-1']},traits:{coragem:49,lealdade:0}};
  const x=structuredClone(game.bank.exp.find(x=>x.id==='df-exp-c3'));
  const c=x.choices.find(c=>c.trait==='traidor');
  assert.equal(c.quality,2);
  game.record(c,x);game.record(c,x);
  const el=new JSDOM(diary.innerHTML).window.document;
  assert.deepEqual([...el.querySelectorAll('strong')].map(n=>n.textContent),['98%','2%']);
  assert.ok(el.querySelector('[style*="width:2%"]'));
  assert.ok(!el.body.textContent.includes('Leal'));
  assert.ok(el.body.textContent.includes('Sua personalidade é moldada pelas escolhas que você faz ao longo das missões.'));
  assert.equal(ctx.state.steps,0);
});
test('Reencontro persistido, sessão abandonada, reserva ativa e resolução única',()=>{
  const {ctx,game}=fixture(26);
  const scene=structuredClone(game.bank.exp.find(x=>x.id==='df-exp-c3'));
  game.record(scene.choices[0],scene);
  ctx.state=JSON.parse(JSON.stringify(ctx.state));
  const m=ctx.state.p23.pending[0];
  ctx.state.realDay=m.due-1;
  assert.ok(!game.pick('exp').memoryId);
  ctx.state.realDay++;
  const used=ctx.state.p22.used.exp.length;
  const first=game.pick('exp');
  assert.equal(first.memoryId,m.id);
  assert.match(first.prompt,/Orla/);
  assert.equal(ctx.state.p22.used.exp.length,used);
  ctx.state.expeditionActive={rounds:[first]};
  ctx.state.realDay++;
  assert.ok(!game.pick('exp').memoryId);
  ctx.state.expeditionActive=null;
  const again=game.pick('exp');
  assert.equal(again.memoryId,m.id);
  game.record(again.choices[0],again);game.record(first.choices[1],first);
  assert.equal(ctx.state.p23.entries.length,2);
  assert.equal(ctx.state.p23.pending.length,0);
  assert.equal(Object.values(ctx.state.p22.traits).reduce((a,b)=>a+b),2);
});
test('Memória antiga sem metadados retorna com escolhas próprias e não altera a rodada em curso',()=>{
  const {ctx,game}=fixture(61);
  ctx.state.p23={entries:[{text:'legado'}],pending:[{id:'mem-10-1',day:10,due:15,trait:'prudência',choice:'Esperar',offered:15}]};
  const active={round:0,rounds:[game.bank.exp[0]],score:0};
  ctx.state.expeditionActive=structuredClone(active);
  const scene=game.pick('oraculo');
  assert.equal(scene.memoryId,'mem-10-1');
  assert.equal(scene.choices.length,4);
  game.record(scene.choices[0],scene);
  assert.equal(ctx.state.p23.entries[0].text,'legado');
  assert.deepEqual(ctx.state.expeditionActive,structuredClone(active));
});

test('Lote no último dia do Arrebatamento reserva uma vez, recupera abandono e mantém sessão simultânea',()=>{
  const {ctx,game}=fixture(63);
  ctx.state.p23={pending:[{id:'mem-61-4',day:62,due:63,trait:'egoísta',choice:'Guardar o lote'}]};
  const batch=game.draw('prova',12);
  assert.equal(batch.filter(x=>x.memoryId).length,1);
  ctx.state.raptureTrial={narratives:batch};
  assert.ok(!game.draw('fenda',4).some(x=>x.memoryId));
  ctx.state.raptureTrial=null;
  assert.equal(game.draw('fenda',4).filter(x=>x.memoryId).length,1);
});
test('Traço de escolha salva sem associação e novidades ao mudar a maturidade',()=>{
  const {ctx,game}=fixture();
  const scene=structuredClone(game.bank.exp.find(x=>x.id==='df-exp-001'));
  delete scene.choices[0].trait;
  game.record(scene.choices[0],scene);
  assert.equal(ctx.state.p22.traits['prudência'],1);
  assert.equal(scene.choices[0].trait,undefined);
  ctx.state.p22.history={exp:game.eligible('exp').map(x=>x.id)};
  ctx.state.p23.pending=[];
  ctx.state.realDay=6;
  assert.equal(game.pick('exp').minDay,6);
});
