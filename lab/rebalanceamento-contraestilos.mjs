import assert from 'node:assert/strict';
import {build} from './rebalanceamento-equipamentos.mjs';
const styles=['Sombra','Bastião','Sentinela','Arcanista'];
export function counterLoss(counter,target){
 if(!counter)return 0;
 if(!styles.includes(counter.target)||!Number.isInteger(counter.tier)||counter.tier<3||counter.tier>6)throw new RangeError('Contraestilo inválido');
 return counter.target===target?100*(counter.tier-2):0;
}
export function resolveSolo(mode,a,b){
 if(!['duel','raid'].includes(mode))throw new RangeError('Modo inválido');
 const attack=Math.max(0,(mode==='duel'?a.points.duel:a.points.attack)-counterLoss(b.counter,a.style));
 const defense=Math.max(0,(mode==='duel'?b.points.duel:b.points.raidDefense)-counterLoss(a.counter,b.style));
 return {attack,defense,outcome:attack>defense?'attack':attack===defense&&mode==='duel'?'draw':'defense'};
}
const gear={attack:6,defense:6,focus:6,speed:6};
const player=(style,type,target)=>({style,points:build(style,30,gear,[{type,rarity:5},{type,rarity:5}],2600,1000),counter:target?{target,tier:6}:null});
assert.equal(resolveSolo('duel',player('Sombra','Guardião','Bastião'),player('Bastião','Guardião')).outcome,'defense');
assert.equal(resolveSolo('raid',player('Sombra','Fúria','Sentinela'),player('Sentinela','Guardião')).outcome,'defense');
assert.equal(resolveSolo('raid',player('Sombra','Fúria'),player('Bastião','Guardião','Sombra')).outcome,'attack');
assert.equal(counterLoss({target:'Sombra',tier:6},'Bastião'),0);
assert.equal(counterLoss({target:'Sombra',tier:3},'Sombra'),100);
console.log('Contraestilos: cinco verificações');
