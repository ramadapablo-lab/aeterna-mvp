import assert from 'node:assert/strict';
import {combat} from './rebalanceamento-combate.mjs';
import {naturalPower,runePoints} from './rebalanceamento-calculos.mjs';
export function gearPoints(tier){
 if(!Number.isInteger(tier)||tier<0||tier>6) throw new RangeError('Nível inválido');
 return tier===0?0:50*2**(tier-1);
}
export function build(style,age,gear,runes,structure,natural,legacyA=0,legacyD=0){
 if(runes.length>2) throw new RangeError('Máximo de duas runas');
 const base=naturalPower(age),shared=(gearPoints(gear.focus??0)+gearPoints(gear.speed??0))/2;
 const attack=base+gearPoints(gear.attack??0)+shared+runes.reduce((n,r)=>n+runePoints(r.type,r.rarity).attack,0);
 const defense=base+gearPoints(gear.defense??0)+shared+runes.reduce((n,r)=>n+runePoints(r.type,r.rarity).defense,0);
 return combat(style,attack,defense,structure,natural,legacyA,legacyD);
}
export function nextInheritance(style,age,legacyA=0,legacyD=0){
 const base=naturalPower(age);
 const p=combat(style,base,base,0,0,legacyA,legacyD);
 return {attack:Math.floor(p.attack*.5),defense:Math.floor(p.defense*.6)};
}
const gear={attack:6,defense:6,focus:6,speed:6};
const runes=type=>Array.from({length:2},()=>({type,rarity:5}));
const s=build('Sombra',30,gear,runes('Fúria'),2600,1000);
const t=build('Sentinela',30,gear,runes('Guardião'),2600,1000);
assert.equal(s.attack,8400);
assert.equal(t.raidDefense,10700);
assert.ok(t.raidDefense>=s.attack*1.25);
assert.deepEqual(nextInheritance('Sentinela',30),{attack:300,defense:360});
// Contraestilos e integração SQL permanecem pendentes.
