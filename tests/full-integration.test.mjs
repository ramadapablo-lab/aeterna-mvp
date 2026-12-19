import {test} from 'node:test';
import assert from 'node:assert/strict';
import {fullLab} from './full-lab.js';
test('Cadeia integral de migrações, agenda e permissões',async t=>{
 const db=await fullLab(t);
 const rows=async q=>(await db.query(q)).rows;
 assert.deepEqual(await rows("select jobname,schedule,command from cron.job where jobname='aeterna-world'"),[{jobname:'aeterna-world',schedule:'*/5 * * * *',command:'select aeterna_private.roll_world(); select wealth.upkeep()'}]);
 assert.equal((await rows("select count(*)::int n from aeterna_private.autonomous_agents where active"))[0].n,20);
 assert.equal((await rows("select has_function_privilege('authenticated','wealth.bot_economy(bigint)','EXECUTE') b"))[0].b,false);
 const qualified=async x=>(await db.query('select aeterna_private.qualified($1::jsonb) ok',[JSON.stringify(x)])).rows[0].ok;
 const good={expeditionsTotal:350,raidsWon:40,completedRare:['r1','r2','r3','r4'],unlockedTitles:['t1'],raptureCompletedDays:[1,2,3]};
 assert.equal(await qualified(good),true);
 for(const change of [{expeditionsTotal:349,steps:999999},{raidsWon:39},{completedRare:['r1','r2','r3']},{unlockedTitles:[]},{raptureCompletedDays:[1,2]}])assert.equal(await qualified({...good,...change}),false);

});

test('Migração 031 sobre dados existentes: loja, aliança, Pulso, cron econômico, Vigília e Era',async t=>{
 const a='11111111-1111-1111-1111-111111111111', b='22222222-2222-2222-2222-222222222222';
 let before;
 const db=await fullLab(t,async db=>{
   await db.exec(`update aeterna_private.vigil set mode='live',minimum=6,maximum=6;
     update wealth.rules set enabled=true,shop=true,scouting=true,war=false,market=false,bots=false;
     insert into auth.users(id,email,email_confirmed_at) values('${a}','bravos@example.invalid',now()),('${b}','aliado@example.invalid',now());
     insert into auth.sessions(id,user_id) select id,id from auth.users;
     insert into aeterna_private.pins(owner_id,verifier) select id,'dummy' from auth.users;
     insert into aeterna_private.unlocked(sid,owner_id) select id,id from auth.users;
     insert into chronicles(owner_id,chronicle_code,player_name,creature_id,style,real_day,years,steps,raids_won,defenses_won,rares_completed,last_seen,dados_json)
     values('${a}','AET-BRAVOS','Bravos','coralim','Bastião',7,16,120,0,0,0,now(),'{"steps":120,"expeditionsTotal":4,"completedRare":[],"unlockedTitles":[],"raptureCompletedDays":[]}'),
       ('${b}','AET-ALIADO','Aliado','nyxel','Sombra',7,16,120,0,0,0,now(),'{"steps":120,"expeditionsTotal":4,"completedRare":[],"unlockedTitles":[],"raptureCompletedDays":[]}');
     select wealth.sync_homes(1);
     update wealth.homes set gold=1000 where owner_id='${a}';
     insert into aeterna_private.presence_rules(code,legacy_until) values('AET-BRAVOS',now()+interval '1 day') on conflict(code) do update set legacy_until=excluded.legacy_until;`);
   before=(await db.query("select to_jsonb(c) c from chronicles c order by chronicle_code")).rows;
 });
 const rows=async(q,p)=>(await db.query(q,p)).rows;
 const scalar=async(q,p)=>Object.values((await rows(q,p))[0])[0];
 const login=id=>db.exec(`reset role;set mock.uid='${id}';set request.headers='{"x-client-info":"aeterna/6"}';set role authenticated;`);
 const rpc=(name,p)=>scalar('select public.'+name+'($1::jsonb)',[JSON.stringify(p)]);
 assert.deepEqual(await rows("select to_jsonb(c) c from chronicles c order by chronicle_code"),before);
 assert.deepEqual(await rows("select bots,shop,war,market from wealth.rules"),[{bots:true,shop:true,war:false,market:false}]);
 await db.exec('select wealth.upkeep()');
 assert.equal(await scalar("select count(distinct h)::int from wealth.trips"),20);
 assert.equal(await scalar("select sum(carts)::int from wealth.trips"),80);
 // Manutenção impede novas rotas e entregas, mesmo com vencimento.
 await db.exec("update wealth.trips set due=now()-interval '1 minute';update aeterna_private.vigil set mode='maintenance';select wealth.upkeep()");
 assert.equal(await scalar("select sum(carts)::int from wealth.trips"),80);
 await db.exec("update aeterna_private.vigil set mode='live';select wealth.upkeep()");
 assert.ok(await scalar("select sum(qty)::int from wealth.stock")>0);
 // Exercitar a rotina real de upkeep para todos, com vencimento simulado somente no banco descartável.
 for(let i=0;i<250;i++){
   await db.exec("update wealth.trips set due=clock_timestamp()-interval '1 second';select wealth.upkeep()");
   if(await scalar("select count(*)::int from wealth.homes where owner_id is null and home=4 and depot=4 and forts[1]=4 and forts[2]=4")===20 &&
      await scalar("select count(*)::int from wealth.places")===80)break;
 }
 assert.equal(await scalar("select count(*)::int from wealth.homes where owner_id is null and home=4 and depot=4 and forts[1]=4 and forts[2]=4"),20);
 assert.equal(await scalar("select count(*)::int from wealth.places"),80);
 assert.equal(await scalar("select count(*)::int from wealth.stock s join wealth.homes h on h.id=s.h where h.owner_id is not null"),0);
 await login(a);
 assert.equal(await scalar('select pin_ready()'),true);
 assert.equal((await scalar('select world_clock()')).day,7);
 const group=(await rpc('named_alliance_room',{op:'create',name:'Bravos'})).group;
 await rpc('named_alliance_room',{op:'invite',target:'AET-ALIADO'});
 await rpc('named_alliance_room',{op:'send',body:'Teste'});
 await login(b);
 assert.equal(await scalar("select count(*)::int from public.named_alliance_chat"),0);
 assert.equal((await rpc('named_alliance_room',{op:'read'})).invites.length,1);
 const joined=await rpc('named_alliance_room',{op:'accept',alliance_id:group.id});
 assert.equal(joined.group.members.length,2);
 assert.equal(joined.group.messages[0].body,'Teste');
 assert.equal(await scalar("select count(*)::int from public.named_alliance_chat"),1);
 await login(a);
 assert.ok((await scalar('select conflict_book()')).offers.includes('AET-ALIADO'));
 const shop=await rpc('riches',{op:'read',view:'shop',init:'yes'});
 const buy=await rpc('riches',{op:'shop',view:'shop',item:'wood',qty:2,home:shop.me.id,rev:shop.me.revision});
 assert.equal(buy.me.gold,shop.me.gold-2*shop.catalog.wood.price);assert.equal(buy.stock.wood[0],2*shop.catalog.wood.lot);
 await assert.rejects(rpc('riches',{op:'shop',view:'shop',item:'wood',qty:2,home:shop.me.id,rev:shop.me.revision}),/Estado desatualizado/);
 await assert.rejects(rpc('riches',{op:'shop',view:'shop',item:'wood',qty:100,home:buy.me.id,rev:buy.me.revision}),/insuficientes|capacidade/i);
 const map=await rpc('riches',{op:'read',view:'map',init:'yes'});
 const ally=map.people.find(p=>p.code==='AET-ALIADO');assert.equal(ally.relation,'ally');
 assert.equal(map.people.filter(p=>p.code.startsWith('AUT-')).length,20);
 await assert.rejects(rpc('riches',{op:'scout',view:'map',id:ally.id,home:map.me.id,rev:map.me.revision}),/Aliado/);
 const req={action:'start',era:1,code:'AET-BRAVOS',region:2,level:1};
 const started=await rpc('pulse',req);assert.equal(started.board.count,6);assert.equal(started.clues,null);
 const answer=started.board.flash.map(x=>started.board.cards.indexOf(x)+1);
 await db.exec("reset role;update aeterna_private.pulses set board=jsonb_set(board,'{hideAt}','0') where code='AET-BRAVOS'");
 await login(a);
 const done=await rpc('pulse',{...req,action:'finish',token:started.token,expected:started.last_seen,answer});
 assert.equal(done.outcome,'won');assert.equal(done.aureos,buy.me.gold+2);
 await assert.rejects(rpc('pulse',{...req,action:'finish',token:started.token,expected:started.last_seen,answer}),{code:'PT409'});
 await db.exec('reset role');
 await db.exec("update aeterna_private.world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-60)::timestamp at time zone 'UTC'");
 await login(a);assert.equal((await scalar('select world_clock()')).day,61);
 await assert.rejects(rpc('named_alliance_room',{op:'send',body:'Encerrada'}),{code:'42501'});
 assert.equal((await rpc('named_alliance_room',{op:'read'})).eligible,false);
 await assert.rejects(rpc('pulse',req),/unavailable/);
 await db.exec("reset role;update aeterna_private.world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-63)::timestamp at time zone 'UTC';select aeterna_private.roll_world()");
 assert.equal(await scalar('select current_era from aeterna_private.world'),2);
 assert.equal(await scalar('select count(*)::int from aeterna_private.finalists'),2);
 assert.equal(await scalar('select count(*)::int from public.chronicles where owner_id is not null'),0);
});

