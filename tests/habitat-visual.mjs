import {readFileSync,existsSync} from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
const root={dataset:{},replaceChildren(){this.innerHTML=''}},memory=new Map();
const scope=vm.createContext({document:{getElementById:()=>root},localStorage:{getItem:k=>memory.get(k),setItem:(k,v)=>memory.set(k,v)}});
for(const f of ['riqueza-assets.js','habitat.js'])vm.runInContext(readFileSync(f,'utf8'),scope);
const H=scope.Habitat;
const click=dataset=>root.onclick({target:{closest:()=>({dataset})}});
let count=0;
for(const p of vm.runInContext('Object.keys(ArteReino.people)',scope)){
 H.mount(p,'test','one');
 for(const n of [1,2,3,4]){
  click({level:String(n)});
  const total=[8,12,18,24][n-1];
  const places={};
  for(let i=1;i<=total;i++)places['d'+i]=['arch','garden','fountain'][i%3];
  for(let page=0;page<Math.ceil(total/8);page++){
   const html=H.scene(p,n,places,page,true);
   assert.equal(html.split('data-spot=').length-1,Math.min(8,total-8*page));
   assert(html.includes(p+'_nivel_0'+n+'.webp'));
   for(const [,path] of html.matchAll(/src="([^"]+)"/g))assert(existsSync(path),path);
   for(const [,x,y,w] of html.matchAll(/class="aetPiece" style="left:([\d.]+)%;top:([\d.]+)%;width:([\d.]+)%/g)){
    assert(+x-w/2>0&&+x+Number(w)/2<100&&+y<=96);count++;
   }
  }
 }
}
assert.equal(count,620);
click({piece:'arch'});click({spot:'1'});assert(root.innerHTML.includes('arch.webp'));
H.mount('rubion','test','other');assert(!root.innerHTML.includes('arch.webp'));
H.mount('rubion','test','one');assert(root.innerHTML.includes('arch.webp'));
click({piece:'remove'});click({spot:'1'});assert(!root.innerHTML.includes('arch.webp'));
console.log('OK 620 posições, 40 cenários, persistência local, isolamento entre crônicas e retirada');
