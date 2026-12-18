/** Integração do módulo real de Territórios, com DOM/RPC simulados.
 * Não usa Supabase, Vercel ou dados reais; não substitui teste visual Chromium.
 */
import assert from 'node:assert/strict';
import {readFile, readdir} from 'node:fs/promises';
import {createServer} from 'node:http';
import {once} from 'node:events';
import vm from 'node:vm';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../',import.meta.url));
const peoples = ['alvor','nyxel','ametis','solis','zefiro','florael','coralim','rosalia','aquaris','rubion'];
const slots = [8,12,18,24];
const residents = peoples.flatMap((people,i)=>[1,2,3,4].map(home=>({
  id:i*4+home,people,home,name:`Teste ${people} ${home}`,depot:1,
  armed:[],forts:[0,0,0,0],places:{},gold:0,revision:1
})));
const fixture = {me:residents[0],people:residents,room:500,stock:{},catalog:{},trips:[],
  notices:[],birds:[],day:1,rules:{carts:[4,5,6,6],capacity:[500,1500,4000,10000],
    slots,war:false,weakness:{},home_cost:[0,1,1,1],store_cost:[0,1,1,1],defense_cost:[1,1,1,1]}};
const el = {innerHTML:'',inert:false,addEventListener(){},querySelector(){return null}};
const toasts=[];
const context=vm.createContext({
  document:{getElementById:()=>el,activeElement:null},ascReady:true,Vigilia:{stop:()=>false},
  Mundo:{now:()=>Date.now()},sbClient:{rpc:async()=>({data:structuredClone(fixture)})},
  showToast:x=>toasts.push(x),clearTimeout,setTimeout
});
for(const f of ['riqueza-assets.js','riquezas.js'])
  vm.runInContext(await readFile(path.join(root,f),'utf8'),context,{filename:f});
const click=async(act,params={})=>{
  el.onclick({target:{closest:()=>({dataset:{act,params:JSON.stringify(params)},closest:()=>null})}});
  await new Promise(resolve=>setImmediate(resolve));
  assert(!el.inert);
};
vm.runInContext("Riquezas.tab('rotas')",context);
await new Promise(resolve=>setImmediate(resolve));
await click('tab',{id:'map'});
const expectedPaths=[];
for(const x of residents){
  fixture.me=residents.find(y=>y.id!==x.id);
  await click('read');
  await click('region',{key:x.people});
  assert(el.innerHTML.includes(x.name),x.name);
  await click('visit',{id:x.id});
  const ownPath=`./assets/riquezas/habitats/${x.people}/${x.people}_nivel_0${x.home}.webp`;
  function verify(){
    assert(el.innerHTML.includes(`<span class="wa habitat"><img loading="lazy" alt="" src="${ownPath}">`));
    assert(el.innerHTML.includes(`<h3>${slots[x.home-1]} · Livre</h3>`));
    assert(!el.innerHTML.includes(`<h3>${slots[x.home-1]+1} · Livre</h3>`));
  }
  verify();
  assert(el.innerHTML.includes('Invadir habitat'));
  fixture.me=x;
  await click('read');
  await click('visit',{id:x.id});
  verify();
  assert(!el.innerHTML.includes('Invadir habitat'));
  if(x.home<4) assert(el.innerHTML.includes('Evoluir habitat'));
  else assert(!el.innerHTML.includes('Evoluir habitat'));
  expectedPaths.push(ownPath.slice(2));
}
assert.equal(toasts.length,0,JSON.stringify(toasts));
assert.equal(new Set(expectedPaths).size,40);
const css=await readFile(path.join(root,'riquezas.css'),'utf8');
assert.match(css,/\.wa img\{[^}]*object-fit:contain/);
assert.match(css,/\.wa\.habitat\{[^}]*width:100%/);
const discovered=[];
for(const p of peoples){
  const folder=`assets/riquezas/habitats/${p}`;
  for(const f of await readdir(path.join(root,folder)))
    if(f.endsWith('.webp')) discovered.push(`${folder}/${f}`);
}
assert.deepEqual(discovered.sort(),expectedPaths.slice().sort());
const server=createServer(async(req,res)=>{
  const requested=req.url.slice(1);
  if(!expectedPaths.includes(requested)){res.writeHead(404).end();return;}
  try{
    const data=await readFile(path.join(root,requested));
    res.writeHead(200,{'Content-Type':'image/webp','Content-Length':data.length});
    res.end(data);
  }catch{res.writeHead(404).end();}
});
server.listen(0,'127.0.0.1');await once(server,'listening');
try{
  for(const asset of expectedPaths){
    const resp=await fetch(`http://127.0.0.1:${server.address().port}/${asset}`);
    assert.equal(resp.status,200);
    assert.equal(resp.headers.get('content-type'),'image/webp');
    const data=Buffer.from(await resp.arrayBuffer());
    assert.equal(data.subarray(0,4).toString(),'RIFF');
    assert.equal(data.subarray(8,12).toString(),'WEBP');
    assert.equal(data.length,Number(resp.headers.get('content-length')));
  }
}finally{server.close();}
console.log('OK: 40 habitats próprios e 40 visitados com DOM/RPC simulados; 40 respostas HTTP 200 WebP; limites 8/12/18/24 preservados.');
