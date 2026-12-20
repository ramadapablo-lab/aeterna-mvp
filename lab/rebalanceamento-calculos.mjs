// Funções puras de laboratório. Não importadas pelo jogo publicado.
import assert from 'node:assert/strict';
const AGE=[[1,100],[10,250],[15,400],[20,500],[30,600],[40,550],[50,450],[60,350]];
const LOOT=[[50,0],[60,2],[70,5],[80,10],[90,15],[100,20],[110,30],[125,45],[150,60],[175,75],[200,90]];
function interpolate(x,points){
 if(!Number.isFinite(x)) throw new RangeError('Valor inválido');
 if(x<=points[0][0]) return points[0][1];
 for(let i=1;i<points.length;i++){
  const [b,y]=points[i], [a,z]=points[i-1];
  if(x<=b) return z+(y-z)*(x-a)/(b-a);
 }
 return points.at(-1)[1];
}
export const naturalPower=age=>Math.floor(interpolate(age,AGE));
export function lootPercent(attack,defense,honorable){
 if(!Number.isFinite(attack)||!Number.isFinite(defense)||attack<0||defense<0) throw new RangeError('Poder inválido');
 if(attack===0) return 0;
 return Math.min(honorable?90:20,interpolate(defense===0?200:100*attack/defense,LOOT));
}
export function runePoints(type,rarity){
 if(!Number.isInteger(rarity)||rarity<0||rarity>5) throw new RangeError('Raridade inválida');
 const p=50*2**rarity;
 return {attack:type==='Fúria'?p:type==='Divindade'?p/2:0,defense:type==='Guardião'?p:type==='Divindade'?p/2:0};
}
for(const [age,p] of AGE) assert.equal(naturalPower(age),p);
for(const [ratio,p] of LOOT) assert.equal(lootPercent(ratio,100,true),p);
assert.equal(lootPercent(95,100,true),17.5);
assert.equal(lootPercent(200,100,false),20);
assert.equal(lootPercent(0,0,true),0);
assert.deepEqual(runePoints('Divindade',5),{attack:800,defense:800});
assert.deepEqual(runePoints('Fúria',5),{attack:1600,defense:0});
console.log('Curvas e runas: verificações concluídas');
