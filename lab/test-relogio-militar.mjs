import {PGlite} from '@electric-sql/pglite';import {readFileSync,readdirSync} from 'node:fs';import assert from 'node:assert/strict';import vm from 'node:vm';
const db=new PGlite();const get=async(s,a=[])=>Object.values((await db.query('select '+s,a)).rows[0])[0];
const uid1='00000000-0000-0000-0000-000000000001',uid2='00000000-0000-0000-0000-000000000002';
try{
 await db.exec(readFileSync('.production-schema-rehearsal.sql','utf8'));
 for(const f of readdirSync('supabase/migrations').filter(x=>Number(x.slice(0,3))>=33&&Number(x.slice(0,3))<=52).sort())await db.exec(readFileSync('supabase/migrations/'+f,'utf8'));
 await db.exec(`create or replace function public.pin_ready() returns boolean language sql as $$select true$$;
 set request.headers='{"x-client-info":"aeterna/9"}';update aeterna_private.vigil set minimum=9,maximum=9,mode='live';
 update aeterna_private.world set origin=now()-interval '16 days',current_era=1;
 insert into auth.users(id) values('${uid1}'),('${uid2}');
 insert into public.chronicles(owner_id,chronicle_code,player_name,creature_id,style,steps,real_day,years,dados_json) values ('${uid1}','AET-LAB1','Antigo','coralim','Sombra',0,16,25,'{"runeInventory":[],"equippedRunes":[],"chestItems":[]}');
 set mock.uid='${uid2}';`);
 await db.exec(readFileSync('lab/relogio-individual.sql','utf8'));await db.exec(readFileSync('lab/relogio-progressao.sql','utf8'));
 await db.exec(readFileSync('lab/relogio-militar.sql','utf8'));
 const clock=await get('public.world_clock()');console.log('relógio inicial',clock.day,clock.life);
 assert.equal(clock.day,1);assert.equal(clock.life.lifeDay,1);assert.ok(clock.life.worldDay>5);
 const html=readFileSync('index.html','utf8');const raw=html.slice(html.indexOf('    function defaultState()'),html.indexOf('    let state = defaultState()'));
 const state=vm.runInNewContext(raw+'\ndefaultState()', {generateChronicleCode:()=> 'AET-LAB2'});
 Object.assign(state,{initialized:true,playerName:'Novo',creatureId:'nyxel',portraitVariant:'f',createdAt:Date.now(),dailyResetKey:await get("((now() at time zone 'UTC'-interval '10 hours')::date)::text"),expeditionCharges:5,expeditionChargeRegenAt:0,expeditionsToday:0,expeditionsTotal:0,expeditionActive:null,expeditionHistory:[],farmSessionsToday:0,farmActive:null,farmStepsToday:0,runeInventory:[],equippedRunes:[],part1Version:7,shieldExpiresAt:0});
 for(const k of ['rivals','etereos','divos'])delete state[k];
 const result=await get('public.save_world($1::jsonb,null,1)',[JSON.stringify(state)]);
 assert.ok(result.last_seen);const saved=await get("to_jsonb(c) from public.chronicles c where c.owner_id=auth.uid()");assert.equal(saved.real_day,1);assert.equal(saved.years,10);assert.equal(saved.dados_json.portraitVariant,'f');
 const after=await get('public.world_clock()');assert.equal(after.day,1);assert.equal(after.life.lifeCode,'AET-LAB2');assert.ok(after.life.nextBirthday>Date.now());
 state.realDay=16;state.createdAt=result.createdAt;state.steps=saved.steps;await assert.rejects(get('public.save_world($1::jsonb,$2::timestamptz,1)',[JSON.stringify(state),result.last_seen]));
 await db.exec(`set mock.uid='${uid1}';`);const ancient=await get('public.world_clock()');assert.ok(ancient.day>=16);assert.equal(ancient.life.worldDay,after.life.worldDay);
 await db.exec("select wealth.sync_homes(1)");
 const a=await get("id from wealth.homes where code='AET-LAB1'");const b=await get("id from wealth.homes where code='AET-LAB2'");
 assert.ok(a&&b);
 for(const pair of [[a,b],[b,a]]) {
  await assert.rejects(get('wealth.military_declare($1,$2,\'raid\',false,now())',pair),/Fase protegida/);
  await assert.rejects(get('wealth.duel_declare($1,$2,null,now())',pair),/Fase protegida|Adversário indisponível/);
 }
 const map=await get("wealth.map_profile(b,a,16) from wealth.homes b,wealth.homes a where b.id=$1 and a.id=$2",[b,a]);
 assert.equal(map.phase,'Infância');assert.equal(map.relation,'protected');assert.equal(map.portrait_tier,1);assert.equal(map.duel_eligible,false);
 const old=await get("wealth.map_profile(a,b,1) from wealth.homes b,wealth.homes a where b.id=$1 and a.id=$2",[b,a]);
 assert.equal(old.phase,'Juventude');assert.equal(old.portrait_tier,2);
 await assert.rejects(get("wealth.scout(a,b,now()) from wealth.homes a,wealth.homes b where a.id=$1 and b.id=$2",[a,b]),/Fase protegida/);
 assert.equal(await get("real_day from public.aeterna_public_profiles where chronicle_code='AET-LAB1'"),6);
 assert.equal(await get("real_day from public.aeterna_public_profiles where chronicle_code='AET-LAB2'"),1);
 await db.exec(`set mock.uid='${uid2}';`);
 assert.equal((await get("public.named_alliance_room('{}')")).eligible,false);
 await db.exec(`set mock.uid='${uid1}';`);
 const alliance=await get("public.named_alliance_room('{\"op\":\"create\",\"name\":\"Laboratorio\"}')");
 await assert.rejects(get("public.named_alliance_room('{\"op\":\"invite\",\"target\":\"AET-LAB2\"}')"),/permission|privilege/i);
 console.log('OK: ataque/duelo/Corvo contra infância bloqueados; fases simultâneas corretas; perfil público sem idade exata');
}finally{await db.close()}
