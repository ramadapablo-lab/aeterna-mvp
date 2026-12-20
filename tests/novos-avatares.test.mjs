import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,existsSync,readdirSync} from 'node:fs';
import vm from 'node:vm';
const scope={window:{}};vm.createContext(scope);vm.runInContext(readFileSync('portraits.js','utf8'),scope);
const {AETERNA_CREATURES:people,getCreaturePortraitPath:path}=scope.window;
test('80 retratos válidos e caminhos por fase, com fallback legado',()=>{
 const names=new Set();
 for(const {id} of people)for(const v of ['m','f'])for(let phase=1;phase<=4;phase++){
   const p=path({creatureId:id,portraitVariant:v,phaseTier:phase});
   assert.equal(p,`./assets/avatares/${id}_${v}_nivel_0${phase}.webp`);
   assert.ok(existsSync(p));const bytes=readFileSync(p);assert.equal(bytes.subarray(8,12).toString(),'WEBP');names.add(p);
 }
 assert.equal(names.size,80);assert.equal(readdirSync('assets/avatares').length,80);
 assert.equal(path({creatureId:'nyxel',phaseTier:3}),'./mai_nyxel.jpg');
 assert.equal(path({creatureId:'../x',portraitVariant:'x',phaseTier:1}),'./inf_alvor.jpg');
});

test('seleção exibe a fase 4 sem alterar a fase real do personagem',()=>{
 const html=readFileSync('index.html','utf8');
 const preview=html.match(/function updateEntryPreview\(\) \{[\s\S]*?\n    \}/)[0];
 const fields={entryPortraitVariant:{value:'f'},entryPreviewImg:{},entryCreatureColor:{},entryCreatureName:{},entryCreatureDesc:{},entryPreviewNote:{}};
 const context={state:{initialized:false},selectedEntryCreature:'nyxel',document:{getElementById:id=>fields[id]},getCreatureObj:id=>({id,title:'Nyxel',color:'Índigo',name:'Nyxel'}),resolvePortrait:(id,tier,variant)=>path({creatureId:id,phaseTier:tier,portraitVariant:variant})};
 vm.runInNewContext(preview+'\nupdateEntryPreview();',context);
 assert.equal(fields.entryPreviewImg.src,'./assets/avatares/nyxel_f_nivel_04.webp');
 assert.match(fields.entryPreviewNote.textContent,/fase atual da Era/);
 assert.match(html,/const nextPortrait = resolvePortrait\(creature.id, prog.phaseTier, state.portraitVariant\)/);
 assert.equal(context.resolvePortrait('nyxel',1,'f'),'./assets/avatares/nyxel_f_nivel_01.webp');
});
