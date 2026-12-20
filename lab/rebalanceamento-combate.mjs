import assert from 'node:assert/strict';
// Protótipo: entradas pessoais antes de bônus de estilo e herança.
export function combat(style,attack,defense,structure,natural,legacyA=0,legacyD=0){
 const modifiers={'Sombra':[1.2,1],'Bastião':[1,1.2],'Sentinela':[1,1],'Arcanista':[1.15,1.05]};
 if(!Object.hasOwn(modifiers,style)) throw new RangeError('Estilo inválido');
 if([attack,defense,structure,natural,legacyA,legacyD].some(n=>!Number.isFinite(n)||n<0)||natural>structure) throw new RangeError('Pontos inválidos');
 const [a,d]=modifiers[style];
 const personalAttack=Math.floor(attack*a+legacyA);
 const personalDefense=Math.floor(defense*d+legacyD);
 return {attack:personalAttack,defense:personalDefense,duel:Math.floor((2*personalAttack+3*personalDefense)/5),raidDefense:Math.floor((defense+legacyD)*(style==='Sentinela'?110:65)/100+structure+(style==='Sentinela'?.4*natural:0))};
}
const full=style=>combat(style,5400,5400,2600,1000);
const s=full('Sombra'),b=full('Bastião'),t=full('Sentinela'),a=full('Arcanista');
assert.ok(b.duel>s.duel);
assert.ok(s.duel>t.duel);
assert.ok(s.attack>b.raidDefense);
assert.ok(t.raidDefense>=s.attack*1.25);
assert.ok(s.attack>a.attack);
assert.ok(combat('Sombra',9000,9000,2600,1000).duel>b.duel);
const offensive= combat('Sombra',7000,3800,2600,1000);
const defensive= combat('Sentinela',3800,7000,2600,1000);
assert.equal(offensive.attack,8400);
assert.equal(defensive.raidDefense,10700);
assert.ok(defensive.raidDefense>=offensive.attack*1.25);
// Ainda validar contraestilos, herança e equipamentos reais antes de substituir SQL.
console.log({s,b,t,a});
