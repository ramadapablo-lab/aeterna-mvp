import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
test('o relógio do personagem usa aniversário, não virada civil',async()=>{
 const epoch=Date.UTC(2026,11,20,9,59,0);
 let elapsed=0;
 const context={performance:{now:()=>elapsed},sbClient:{rpc:async()=>({data:{era:1,day:1,ms:epoch,life:{worldEra:1,worldDay:8,lifeDay:1,nextBirthday:epoch+86400000},vigil:{}},error:null})},Vigilia:{receive(){}},document:{querySelectorAll:()=>[]}};
 vm.createContext(context);vm.runInContext(readFileSync('mundo-vivo.js','utf8'),context);
 await vm.runInContext('Mundo.sync()',context);
 elapsed=120000;assert.equal(vm.runInContext('Mundo.day()',context),1);assert.equal(vm.runInContext('Mundo.worldDay()',context),9);
 elapsed=86400000;assert.equal(vm.runInContext('Mundo.day()',context),2);assert.equal(vm.runInContext('Mundo.lifeDeadline()',context),epoch+2*86400000);
});
test('aniversário fora da virada civil não recarrega expedições',()=>{
 const source=readFileSync('part1-expeditions.js','utf8');const fn=source.slice(source.indexOf('  function applyDailyReset()'),source.indexOf('  function applyChargeRegen()'));
 let saves=0;const state={initialized:true,dailyResetKey:'2026-12-20',realDay:1,raptureDay:0,expeditionCharges:2,expeditionsToday:5};
 const ctx={state,Mundo:{era:1,day:()=>2,rules:{journey:60}},brasiliaDayKey:()=>state.dailyResetKey,dayDiff:()=>0,saveState:()=>saves++};
 vm.runInNewContext(fn+'\napplyDailyReset()',ctx);assert.equal(state.realDay,2);assert.equal(state.expeditionCharges,2);assert.equal(state.expeditionsToday,5);assert.equal(saves,1);
});
