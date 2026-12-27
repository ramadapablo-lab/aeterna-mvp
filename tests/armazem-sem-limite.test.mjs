import test from 'node:test';
import assert from 'node:assert/strict';
import {fullLab} from './full-lab.js';

test('Migração libera reservas humanas e Autônomos, mantém proteção e não limita entradas',async t=>{
 let human,bot,protection;
 const db=await fullLab(t,null,async db=>{
  const result=await db.query(`insert into wealth.homes(era,code,owner_id,people,style,nickname,depot,home)
    values((select current_era from aeterna_private.world),'TEST-HUMAN','aaaaaaaa-1111-1111-1111-111111111119','coralim','Sombra','Bravos',4,3) returning id`);
  human=result.rows[0].id;
  bot=(await db.query('select id from wealth.homes where owner_id is null order by id limit 1')).rows[0].id;
  await db.query(`insert into wealth.stock(h,item,qty,waiting) values($1,'wood',400,7426),($1,'rock',100,4959),($1,'iron',0,1690),($2,'wood',100,321) on conflict(h,item) do update set qty=excluded.qty,waiting=excluded.waiting`,[human,bot]);
  protection=(await db.query("select wealth.military_rules()->'warehouse_protection' p")).rows[0].p;
 },66);
 const rows=async h=>(await db.query('select item,qty,waiting from wealth.stock where h=$1 and item in (\'wood\',\'rock\',\'iron\') order by item',[h])).rows;
 assert.deepEqual(await rows(human),[{item:'iron',qty:1690,waiting:0},{item:'rock',qty:5059,waiting:0},{item:'wood',qty:7826,waiting:0}]);
 assert.equal((await rows(bot)).find(x=>x.item==='wood').qty,421);
 assert.deepEqual((await db.query("select wealth.military_rules()->'warehouse_protection' p")).rows[0].p,protection);
 assert.equal(protection[3],50);
 const pre=(await db.query('select sum(qty::bigint+waiting)::text total from aeterna_private.warehouse_release_066_backup')).rows[0].total;
 assert.equal((await db.query('select sum(qty::bigint+waiting)::text total from wealth.stock')).rows[0].total,pre);
 assert.equal((await db.query('select count(*)::int n from wealth.stock where waiting>0')).rows[0].n,0);
 await db.query(`select wealth.put($1,'wood',50000)`,[human]);
 await db.query(`select wealth.put($1,'wood',50000)`,[bot]);
 await db.query(`insert into wealth.trips(h,item,carts,amount,due) values($1,'wood',1,123,now()-interval '1 second'),($2,'wood',1,234,now()-interval '1 second')`,[human,bot]);
 await db.exec('select wealth.deliver(now())');await db.exec('select wealth.deliver(now())');
 assert.equal((await rows(human)).find(x=>x.item==='wood').qty,57949);
 assert.equal((await rows(bot)).find(x=>x.item==='wood').qty,50655);
 await db.query(`update wealth.stock set waiting=11 where h=$1 and item='iron'`,[human]);
 await db.query('select wealth.flush($1)',[human]);await db.query('select wealth.flush($1)',[human]);
 assert.equal((await rows(human))[0].qty,1701);
 // Nível máximo do habitat, mesmo com armazém inicial, só exige a receita vigente.
 await db.query('update wealth.homes set depot=1 where id=$1',[human]);
 const recipe=(await db.query("select wealth.home_recipes()->'4' r")).rows[0].r;
 for(const [item,n] of Object.entries(recipe))await db.query('select wealth.put($1,$2,$3)',[human,item,n]);
 await db.query("select wealth.queue_production($1,'home',null,0,now())",[human]);
 assert.equal((await db.query("select count(*)::int n from wealth.production_jobs where h=$1 and kind='home'",[human])).rows[0].n,1);
 assert.equal((await db.query("select count(*)::int n from wealth.stock where waiting>0")).rows[0].n,0);
});
