import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {JSDOM} from 'jsdom';
import {webcrypto} from 'node:crypto';

function lab(){
  const {window}=new JSDOM('<aside id="vigilNotice"></aside><p id="vigilState"></p><dialog id="vigilPause"><p></p></dialog>',{url:'https://lab.invalid'});
  const {document,localStorage}=window;
  const dialog=document.querySelector('dialog');
  dialog.showModal=()=>dialog.open=true;
  dialog.close=()=>dialog.open=false;
  function tab(){
    const ctx={crypto:webcrypto,document,localStorage,STORAGE_KEY:'lab',showToast(){},isAdminRoute:()=>false,pendingRetry:()=>false};
    runInNewContext(readFileSync('vigilia.js','utf8'),ctx);
    return ctx.Vigilia;
  }
  return {tab,localStorage,dialog};
}
const row={chronicle_code:'LAB',last_seen:'a'};
const draft=JSON.stringify({chronicleCode:'LAB',_worldEra:2,_cloudLastSeen:'a',farmActive:{startedAt:1}});
test('Arauto bloqueia cliente incompatível, ignora revisão atrasada e mantém rascunho',()=>{
  const {tab,localStorage,dialog}=lab(),v=tab();
  localStorage.setItem(v.key('id'),draft);
  const live={minimum:v.version,maximum:v.version,revision:1,mode:'live'};
  v.receive(live);
  assert.equal(v.stop(),false);
  v.receive({...live,mode:'prepare',revision:2});
  assert.equal(v.stop(),true);
  assert.equal(v.blocked,false);
  v.receive({...live,mode:'maintenance',revision:3});
  v.receive(live);
  assert.equal(dialog.open,true);
  v.receive({...live,minimum:v.version+1,maximum:v.version+1,revision:4});
  assert.match(v.notice,/Atualize/);
  assert.equal(localStorage.getItem(v.key('id')),draft);
  v.receive({...live,revision:5});
  assert.equal(dialog.open,false);
  assert.match(v.notice,/voltou/);
});
test('Recuperação de rascunho legado e isolamento por conta e Era',()=>{
  const {tab,localStorage}=lab();
  localStorage.setItem('lab_pending_A',draft);
  assert.equal(tab().recover('B',row,2),undefined);
  assert.equal(tab().recover('A',row,2),draft);
  assert.equal(tab().recover('A',row,3),undefined);
  assert.equal(Object.keys(localStorage).filter(k=>k.startsWith('lab_conflict_A')).length,1);
});
test('Duas abas com rascunhos concorrentes preservam ambas as versões sem somar recompensas',()=>{
  const {tab,localStorage}=lab();
  for(const steps of [14,19])localStorage.setItem(tab().key('A'),JSON.stringify({...JSON.parse(draft),steps}));
  assert.equal(tab().recover('A',row,2),undefined);
  assert.deepEqual(Object.keys(localStorage).filter(k=>k.startsWith('lab_conflict_A')).map(k=>JSON.parse(localStorage[k]).steps).sort(),[14,19]);
});
