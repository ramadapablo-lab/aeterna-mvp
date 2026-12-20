import {PGlite} from '@electric-sql/pglite';import {readFileSync,readdirSync} from 'node:fs';import assert from 'node:assert/strict';
const db=new PGlite();
const scalar=async(s,args=[])=>Object.values((await db.query('select '+s,args)).rows[0])[0];
try{
 await db.exec(readFileSync(process.argv[2]||'.production-schema-rehearsal.sql','utf8'));console.log('Estrutura real carregada (sem contas reais)');
 for(const f of readdirSync('supabase/migrations').filter(x=>Number(x.slice(0,3))>=33&&Number(x.slice(0,3))<=47).sort()){
  await db.exec(readFileSync('supabase/migrations/'+f,'utf8'));console.log('PASS',f);
 }
 // PIN simulado apenas para a sessão sintética isolada.
 await db.exec(`create or replace function public.pin_ready() returns boolean language sql as $$select true$$;
 set mock.uid='00000000-0000-0000-0000-000000000001';set request.headers='{"x-client-info":"aeterna/7"}';
 update aeterna_private.vigil set minimum=7,maximum=7,mode='live';
 update aeterna_private.world set origin=now()-interval '16 days',current_era=1;
 insert into auth.users(id) values('00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000002');
 insert into public.chronicles(owner_id,chronicle_code,player_name,creature_id,style,steps,real_day,years,dados_json) values
 ('00000000-0000-0000-0000-000000000001','LAB-A','Bravos lab','coralim','Sombra',0,16,25,'{"runeInventory":[],"equippedRunes":[],"chestItems":[]}'),
 ('00000000-0000-0000-0000-000000000002','LAB-B','Nocthar lab','nyxel','Sentinela',0,16,25,'{"runeInventory":[],"equippedRunes":[],"chestItems":[]}');
 select wealth.sync_homes(1);update wealth.homes set inherited_attack=2000,generation=1 where code='LAB-A';
 update wealth.homes set depot=4,gold=1000 where code='LAB-B';
 select wealth.put((select id from wealth.homes where code='LAB-B'),'wood',9000);
 select wealth.queue_production((select id from wealth.homes where code='LAB-B'),'depot',null,0,now());
 select wealth.finish_production(now()+interval '5 hours');
 update wealth.homes set shield=null,military_shield_cancelled_at=now() where code in ('LAB-A','LAB-B');
 select wealth.military_configure(true);
 `);
 assert.equal(await scalar("depot from wealth.homes where code='LAB-B'"),5);
 const a=await scalar("id from wealth.homes where code='LAB-A'"),b=await scalar("id from wealth.homes where code='LAB-B'");
 const bid=await scalar("wealth.military_declare($1,$2,'raid',false,now())",[a,b]);
 assert.equal(await scalar("wealth.military_locked('LAB-B')"),true);
 assert.equal(await scalar("wealth.military_resolve_due(now()+interval '31 seconds')"),1);
 assert.equal(await scalar("status from wealth.military_battles where id=$1",[bid]),'resolved');
 const context=await scalar('public.military_context()');
 assert.equal(context.generation,1);assert.equal(context.diary.agressividade,1);
 const feed=await scalar('public.military_public_feed()');assert.equal(feed[0].actor_generation,1);
 const power=await scalar("power from public.world_profiles() where code='LAB-A'");assert.equal(power,(await scalar('wealth.military_snapshot($1)',[a])).power);
 console.log('OK armazém V, combate real, trava, resolução, selo, Diário e poder de honra');
 console.log('HOMOLOGAÇÃO ESTRUTURAL OK');
}catch(e){console.error('FALHA:',e.message,e.code,e.detail,e.where);process.exitCode=1}
finally{await db.close()}
