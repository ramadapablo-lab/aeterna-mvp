import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext, Script} from 'node:vm';
const read=p=>readFileSync(p,'utf8');
const sql=read('supabase/migrations/015_autonomos.sql');
test('Catálogo de expedições e validação das 60 respostas escritas',()=>{
  const window={};
  runInNewContext(read('part22-narratives.js'),{window});
  const list=window.aeterna22.bank.exp.filter(x=>x.id.startsWith('df-'));
  assert.equal(list.length,100);
  for(const [i,x] of list.entries()){
    assert.ok(sql.includes("("+i+",'"+x.id+"',"+x.minDay+",'"+(x.style||'')+"',"+!!x.rare+",'"+x.choices.map(y=>y.quality).join('')+"')"));
  }
  const html=read('index.html');
  const validate=runInNewContext(html.match(/const BLOCKED_WORDS = \[[\s\S]*?\];/)[0]+'\n'+html.match(/function validateText\([\s\S]*?\n    }/)[0]+';validateText');
  const texts=[...sql.split('(case a.style')[1].split('end)[prompt_no]')[0].matchAll(/'([^']*)'/g)].filter(([,line])=>line.length>=12);
  assert.equal(texts.length,60);
  for(const [,line] of texts)assert.ok(validate(line,12).ok,line);
});
test('Isolamento do cron, perfis e Arauto',()=>{
  assert.equal(sql.match(/cron.schedule\(/g).length,1);
  assert.doesNotMatch(sql,/insert into (auth\.|public.chronicles)|public.pulse\(/i);
  for(const f of ['autonomos.js','mundo-ui.js','atlas.js'])new Script(read(f));
  const ctx={document:{getElementById:()=>null},Mundo:{...runInNewContext(read('mundo-vivo.js')+';Mundo'),day:()=>1}};
  const api=runInNewContext(read('autonomos.js')+';Autonomos',ctx);
  api.receive([{agent:true,name:'A',code:'AUT-07',steps:22,years:0,style:'Bastião'},{code:'AET-1111'}]);
  const list=api.ranking([{code:'E',historical:true,steps:100},{code:'H',steps:21}],{steps:20,chronicleCode:'C'},1);
  assert.equal(api.count,1);
  assert.equal(list[0].code,'AUT-07');
  assert.equal(list[1].rank,2);
  assert.equal(list[2].rank,undefined);
  assert.equal(api.news('auto-encontrou uma runa'),'encontrou uma runa');
  assert.equal(api.news('entrada'),'');
});
