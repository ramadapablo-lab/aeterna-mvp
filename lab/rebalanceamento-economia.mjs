import assert from 'node:assert/strict';
export const capacity=[500,3000,6500,12000,24000,48000];
export const carts=[4,5,6,7,8,10];
export const depot=[[300,100,100],[1200,800,500],[2500,2000,1500],[5000,4000,2500],[10000,8000,6000]];
export const habitat=[[1000,900,600],[2500,2000,1500,1000],[5000,4500,3500,2500,1500,1000]];
export const equipment=[[150,100,20],[350,250,40],[800,600,80],[1800,1200,160],[4000,3000,350],[8000,6000,700]];
export const equipmentRecipe=tier=>{const [wood,iron,dust]=equipment[tier-1];return [wood,0,iron,0,dust,0];};
const sum=a=>a.reduce((x,y)=>x+y,0);
export const minDepot=recipe=>{const i=capacity.findIndex(c=>c>=sum(recipe));return i<0?null:i+1;};
// Ordem: madeira, pedra, ferro, cristal, pó, fragmento.
const yieldPerCart=[25,20,15,12,8,4], minutes=[10,15,20,25,30,40];
export function collectionWork(recipe,stock=[]){
 return recipe.map((target,i)=>{const deficit=Math.max(0,target-(stock[i]??0));const trips=Math.ceil(deficit/yieldPerCart[i]);return {deficit,trips,cartMinutes:trips*minutes[i]};});
}
// A coleta precisa reservar espaço para entregas pendentes e evitar excedentes.
// Caso não haja espaço, devolver bloqueio explícito, sem apagar patrimônio.
export function planCollection(recipe,stock,pending,level){
 const cap=capacity[level-1];
 if(!cap) throw new RangeError('Armazém inválido');
 const room=cap-sum(stock)-sum(pending);
 const deficits=recipe.map((n,i)=>Math.max(0,n-(stock[i]??0)-(pending[i]??0)));
 const options=deficits.map((n,i)=>({material:i,quantity:Math.min(n,yieldPerCart[i],Math.max(0,room))})).filter(x=>x.quantity>0);
 return {room,deficits,options,blocked:options.length===0&&deficits.some(n=>n>0)};
}
depot.forEach((r,i)=>assert.ok(sum(r)<=capacity[i]));
assert.deepEqual(habitat.map(minDepot),[2,4,5]);
assert.deepEqual(equipment.map(minDepot),[1,2,2,3,4,5]);
assert.equal(planCollection(depot[0],[300,100,99],[0,0,0],1).options[0].quantity,1);
assert.equal(planCollection(depot[0],[300,100,99,1],[0,0,0,0],1).blocked,true);
assert.deepEqual(equipmentRecipe(1),[150,0,100,0,20,0]);
assert.equal(collectionWork(equipmentRecipe(1))[4].trips,3);
// A coleta parcial é proposta de integração, não pressupõe suporte no servidor atual.
console.log('Capacidades e planejamento econômico: verificações concluídas');
