import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const read=name=>readFileSync(name,'utf8');
const L=runInNewContext(read('legados.js')+';Legados');
const M=runInNewContext(read('mundo-vivo.js')+';Mundo');
test('Cinco níveis, prazos e substituição sem espera',()=>{
 for(let l=1;l<=5;l++){
   const r=L.rules(1,l);
   assert.deepEqual([r.goal,r.seconds,r.life,r.errors,r.reward],
     [[25,45,1500,5,5],[30,40,1300,4,8],[35,35,1100,3,12],[40,30,900,3,16],[45,25,700,2,20]][l-1]);
   assert.equal(new Set(L.training(1,l).cells).size,60);
   assert.ok(r.goal*500<r.seconds*1000 && r.life>=500);
   assert.equal(L.rules(2,l).seconds,65-l*5);
   assert.equal(L.rules(3,l).seconds,65-l*5);
 }
});
test('Cristais únicos e pista atualizada em toda casa aberta',()=>{
 for(let l=1;l<=5;l++){
   const {n,real,digs}=L.rules(2,l);
   assert.equal(digs,18+2*l);
   for(let t=0;t<100;t++){
     const {cells}=L.training(2,l);
     assert.equal(new Set(cells).size,real+Math.max(0,l-2));
     const left=cells.slice(0,real);
     for(let x=0;x<n*n;x++){
       if(cells.includes(x))continue;
       const dist=Math.min(...left.map(k=>Math.abs(x%n-k%n)+Math.abs(Math.floor(x/n)-Math.floor(k/n))));
       assert.equal(parseInt(L.clue(x,left,n).match(/\d+/)[0]),dist);
     }
   }
 }
});
test('Corrente: inverter as rotações da geração reconecta toda a árvore',()=>{
 for(let l=1;l<=5;l++){
   const {n,targets}=L.rules(3,l);
   for(let t=0;t<100;t++){
     const {tiles,targets:ends}=L.training(3,l);
     assert.equal(ends.length,targets);
     assert.equal(L.powered(tiles,n).size,1);
     // Ordem topológica: toda peça tem um único pai ao norte ou oeste.
     for(let i=1;i<tiles.length;i++){
       const parent=(i>=n&&tiles[i-n]&4?1:0)|(i%n&&tiles[i-1]&2?8:0);
       assert.ok(parent===1||parent===8);
       const degree=tiles[i].toString(2).split('1').length-1;
       // Um cotovelo com pai ao norte só pode virar a leste (e vice-versa).
       const options=[];
       for(let j=0;j<4;j++){
         const m=tiles[i];
         if((m&9)===parent && (i%n!==n-1||!(m&2)) && (i<n*n-n||!(m&4)))options.push(m);
         tiles[i]=L.rotate(m);
       }
       assert.ok(degree<=3&&options.length);
       tiles[i]=options[0];
     }
     assert.equal(L.powered(tiles,n).size,n*n);
   }
 }
});
test('Economia de 59 dias, três provas e sensibilidade aos saques',()=>{
 assert.equal(M.rules.goal,30000);
 assert.equal(M.level('demo',5,1231),6);
 const daily=(n,win,avg,legacy)=>{
   const echo=2-2*.82**n-n*.18*.82**(n-1);
   const sources={
     expeditions:n*(64*14+59*2),farm:59*3*8,echo:Math.round(59*echo*8),
     written:64*25,rare:2440,final:470+500+570,extra:3*200,
     raids:Math.round(54*3*(win*avg-(1-win)*45)),pulse:59*2*2,legacy:59*legacy
   };
   return Object.values(sources).reduce((a,b)=>a+b);
 };
 for(const args of [[8,.65,120,0],[8,.65,120,72],[8,.55,100,120],[7,.65,100,96],[7,.65,100,120],[8,.65,120,200]]){
   console.log(args.join('/'),daily(...args));
 }
 assert.ok(daily(8,.65,120,72)>=M.rules.goal);
});
