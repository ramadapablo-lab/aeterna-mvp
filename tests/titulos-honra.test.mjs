import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const src=fs.readFileSync('honor-titles.js','utf8'),html=fs.readFileSync('index.html','utf8'),sql=fs.readFileSync('supabase/migrations/065_titulos_honra.sql','utf8');
const ctx={};vm.createContext(ctx);vm.runInContext(src,ctx);const H=ctx.HonorTitles;
test('70 títulos distintos, 7 por povo, com flexão e Maestria',()=>{
 const peoples=['alvor','nyxel','ametis','solis','aquaris','florael','coralim','rosalia','rubion','zefiro'];
 const all=peoples.flatMap(p=>H.catalogue(p,'m'));assert.equal(new Set(all.map(x=>x.id)).size,70);
 assert.equal(H.catalogue('coralim','f')[0].name,'Discípula das Brasas');
 assert.equal(H.catalogue('coralim','m')[4].category,'Maestria');
 for(const p of peoples)assert.equal(H.catalogue(p,'f').length,7);
});
test('títulos históricos preservam honra, mas não equipam; títulos de outro povo são rejeitados',()=>{
 const s={initialized:true,creatureId:'coralim',portraitVariant:'f',unlockedTitles:['t_passo','alvor_honor_1','coralim_honor_2'],activeTitle:'Passo Oculto'};
 H.normalize(s);assert.equal(s.unlockedTitles.join(','),'coralim_honor_2');assert.equal(s.activeTitle,'');assert.ok(H.qualifies(s));
 s.unlockedTitles=[];assert.ok(H.qualifies(s));assert.equal(H.count(s),0);
});
test('apresentação não reaparece após autenticação; antigo apoio removido',()=>{
 assert.match(html,/if\(row\)\{state\.ravenaSeen=true;/);assert.doesNotMatch(html,/id="tab-familia"|function registerFamilySupport/);
 assert.doesNotMatch(sql,/perform earn\(new\.chronicle_code,daykey\|\|'family',3\)/);
 assert.match(sql,/prior->>'ravenaSeen'='true'/);
});
test('critérios conferidos no servidor, fabricação distinta e limite por adversário',()=>{
 assert.match(sql,/least\(n,3\)/);assert.match(sql,/primary key\(code,item\)/);assert.match(sql,/honor_eligible\(metrics,t.category\)/);
 assert.match(sql,/\(p->>'age'\)::int>=35/);assert.match(sql,/count\(\*\) filter\(where tier>=3\)/);
});
