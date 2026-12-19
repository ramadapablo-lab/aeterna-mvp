import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Duelos consentidos: prazo, políticas, aceite, composição e ausência de saque',async t=>{
 const db=new PGlite();t.after(()=>db.close());
 const old=read('supabase/migrations/023_riquezas_fase1.sql');
 await db.exec('create role anon;create role authenticated;');
 await db.exec(old.slice(old.indexOf('create schema wealth;'),old.indexOf('create function sell(')));
 await db.exec(`
 create schema auth;create schema aeterna_private;
 create function auth.uid() returns uuid language sql as $$select current_setting('mock.uid')::uuid$$;
 set mock.uid='00000000-0000-0000-0000-000000000001';
 create table aeterna_private.world(current_era int);insert into aeterna_private.world values(1);
 create table aeterna_private.autonomous_agents(code text,active boolean);
 create table public.chronicles(owner_id uuid,chronicle_code text);
 insert into chronicles values('00000000-0000-0000-0000-000000000001','H1'),('00000000-0000-0000-0000-000000000002','H2');
 create function aeterna_private.gate(text) returns void language sql as $$select$$;
 create function aeterna_private.calendar_at(timestamptz) returns table(era int,day int) language sql as $$select 1,15$$;
 create function public.asc_admin() returns boolean language sql as $$select false$$;
 alter table wealth.homes add column caravan_until timestamptz;
 alter table wealth.catalog add column lot int not null default 1;
 alter table wealth.rules add column scouting boolean default true;
 update wealth.rules set enabled=true,shop=true,war=false;
 create function wealth.resolve(timestamptz) returns void language sql as $$select$$;
 create function wealth.habitat_visual(bigint,timestamptz) returns jsonb language sql as $$select '{}'::jsonb$$;
 create function wealth.home_recipes() returns jsonb language sql as $$select '{"2":{"wood":120,"rock":100,"iron":60},"3":{"wood":270,"rock":210,"iron":150,"crystal":90},"4":{"wood":600,"rock":480,"iron":360,"crystal":240,"dust":140,"shard":80}}'::jsonb$$;
 create function wealth.map_profile(wealth.homes,wealth.homes,int) returns jsonb language sql as $$select '{}'::jsonb$$;
 create table wealth.ravens(id bigint,h bigint,target bigint,bird int,arrival timestamptz,ready timestamptz,report jsonb);
 create table wealth.muted(h bigint,other bigint);
 create table wealth.messages(id bigint,h bigint,body text,at timestamptz,hidden boolean);
 create table wealth.reports(msg bigint);
 insert into wealth.homes(era,code,owner_id,people,style,nickname,gold) values
 (1,'H1','00000000-0000-0000-0000-000000000001','coralim','Sombra','A',5000),
 (1,'H2','00000000-0000-0000-0000-000000000002','coralim','Sombra','B',5000);
 `);
 await db.exec(read('supabase/migrations/033_mercado_escudos.sql'));
 await db.exec(`alter table wealth.trips add column extra_carts int not null default 0;
 create table wealth.reward_grants(h bigint references wealth.homes(id),event text not null,amount numeric(18,2) not null check(amount>0),at timestamptz not null default now(),primary key(h,event));
 `);
 await db.exec(read('supabase/migrations/034_acelerador_coleta_garimpo.sql'));


 await db.exec(`alter table public.chronicles add column dados_json jsonb,add column last_seen timestamptz;
 create function public.pin_ready() returns boolean language sql as $$select true$$;
 alter table chronicles add column style text default 'Sombra',add column is_eternal boolean default false,add column is_divo boolean default false,add column player_name text default 'Jogador';
 alter table aeterna_private.autonomous_agents add column gear jsonb default '{}',add column style text default 'Sentinela';
 create function aeterna_private.rune_bonus(jsonb,text) returns int language sql as $$select 0$$;
 create function aeterna_private.gate(text,jsonb) returns void language sql as $$select$$;
 create function aeterna_private.roll_world() returns void language sql as $$select$$;
 create function wealth.protection(bigint) returns timestamptz language sql as $$select shield from wealth.homes where id=$1$$;
 create table public.wealth_signal(id bigint generated always as identity primary key,recipient uuid,at timestamptz default now(),scout_name text);
 create table aeterna_private.named_alliances(id uuid primary key,era int,name text,leader_code text);
 create table aeterna_private.named_alliance_members(alliance_id uuid,era int,code text,primary key(era,code));
 create table aeterna_private.named_alliance_invites(alliance_id uuid,era int,target_code text);
 create table aeterna_private.partners(era int,actor text,target text);
 create table public.named_alliance_chat(id bigint generated always as identity primary key,alliance_id uuid,sender_code text,sender_name text,body text,created_at timestamptz default now());
 
 update chronicles set last_seen=clock_timestamp(),dados_json=jsonb_build_object(
 'part1Version',6,'dailyResetKey',((clock_timestamp() at time zone 'UTC'-interval '10 hours')::date)::text,
 'expeditionCharges',0,'expeditionsToday',0,'expeditionChargeRegenAt',floor(extract(epoch from clock_timestamp())*1000)+500000,
 'runeInventory','[]'::jsonb,'equippedRunes','[]'::jsonb);
 `);
 await db.exec(read('supabase/migrations/035_recargas_atividade.sql'));

 await db.exec(read('supabase/migrations/036_producao_global.sql'));

 await db.exec(read('supabase/migrations/037_nucleo_militar_pontos.sql'));
 await db.exec(read('supabase/migrations/038_runas_autoritativas.sql'));
 const named=read('supabase/migrations/032_aliancas_nomeadas.sql');
 await db.exec(named.slice(named.indexOf('create function public.named_alliance_room'),named.indexOf('revoke all on function public.named_alliance_room')));
 await db.exec(read('supabase/migrations/039_preparacao_militar.sql'));
 await db.exec(read('supabase/migrations/040_resolucao_militar.sql'));
 await db.exec(read('supabase/migrations/041_interface_militar.sql'));
 await db.exec(read('supabase/migrations/042_duelos_consentidos.sql'));
 await db.exec(read('supabase/migrations/043_reconhecimento_militar.sql'));
 const scalar=async (sql,args=[])=>Object.values((await db.query('select '+sql,args)).rows[0])[0];
 await db.exec(`
 insert into chronicles(owner_id,chronicle_code,style,dados_json,last_seen) values
 ('00000000-0000-0000-0000-000000000003','H3','Sombra','{}',now()),
 ('00000000-0000-0000-0000-000000000004','H4','Bastião','{}',now()),
 ('00000000-0000-0000-0000-000000000005','H5','Sombra','{}',now());
 insert into wealth.homes(era,code,owner_id,people,style,nickname) values
 (1,'H3','00000000-0000-0000-0000-000000000003','coralim','Sombra','C'),
 (1,'H4','00000000-0000-0000-0000-000000000004','coralim','Bastião','D'),
 (1,'H5','00000000-0000-0000-0000-000000000005','coralim','Sombra','E');
 insert into aeterna_private.named_alliances values
 ('00000000-0000-0000-0000-000000000011',1,'A1','H1'),('00000000-0000-0000-0000-000000000022',1,'A2','H2');
 insert into aeterna_private.named_alliance_members values
 ('00000000-0000-0000-0000-000000000011',1,'H1'),('00000000-0000-0000-0000-000000000011',1,'H3'),
 ('00000000-0000-0000-0000-000000000022',1,'H2'),('00000000-0000-0000-0000-000000000022',1,'H4');
 update wealth.homes set shield=now()+interval '1 hour' where id in (1,2);
 insert into wealth.trips(h,item,carts,amount,due) values(2,'wood',1,25,now()+interval '1 hour');
 select wealth.put(2,'wood',100);
 `);
 const time=Date.now();const at=s=>new Date(time+s*1000).toISOString();
 await db.exec("update wealth.rules set military_enabled=true;");
 // Escudos dos dois devem permanecer intactos.
 const first=await scalar("wealth.duel_declare(1,2,null,$1::timestamptz)",[at(0)]);
 assert.equal(await scalar("extract(epoch from deadline-declared_at)::int from wealth.military_battles where id=$1",[first]),60);
 assert.equal(await scalar("wealth.military_locked('H2')"),false);
 await scalar("wealth.duel_join($1,2,$2::timestamptz)",[first,at(20)]);
 await assert.rejects(scalar("wealth.military_cancel($1,1,$2::timestamptz)",[first,at(21)]),/Cancelamento indisponível/);
 await assert.rejects(scalar("wealth.military_reinforce($1,3,'attack',$2::timestamptz)",[first,at(22)]),/Preparação encerrada/);
 await db.query(`update wealth.military_participants set snapshot=snapshot||'{"attack":500,"defense":500,"power":500,"counters":{}}'::jsonb where battle_id=$1`,[first]);
 const shield1=await scalar("shield::text from wealth.homes where id=1"),shield2=await scalar("shield::text from wealth.homes where id=2");
 assert.equal(await scalar("wealth.military_resolve_due($1::timestamptz)",[at(59)]),0);
 assert.equal(await scalar("wealth.military_resolve_due($1::timestamptz)",[at(60)]),1);
 assert.equal(await scalar("result->>'outcome' from wealth.military_battles where id=$1",[first]),'draw');
 assert.deepEqual(await scalar("loot from wealth.military_battles where id=$1",[first]),{});
 assert.equal(await scalar("shield::text from wealth.homes where id=1"),shield1);
 assert.equal(await scalar("shield::text from wealth.homes where id=2"),shield2);
 assert.equal(await scalar("qty from wealth.stock where h=2 and item='wood'"),100);
 const second=await scalar("wealth.duel_declare(1,2,null,$1::timestamptz)",[at(61)]);
 assert.equal(await scalar("wealth.military_resolve_due($1::timestamptz)",[at(121)]),1);
 assert.equal(await scalar("status from wealth.military_battles where id=$1",[second]),'cancelled');
 await assert.rejects(scalar("wealth.duel_declare(1,2,null,$1::timestamptz)",[at(122)]),/dez minutos/);
 await db.exec("update aeterna_private.named_alliances set duel_policy='leader' where name='A2'");
 const group=await scalar("wealth.duel_declare(1,null,'00000000-0000-0000-0000-000000000022',$1::timestamptz)",[at(122)]);
 assert.equal(await scalar("extract(epoch from deadline-declared_at)::int from wealth.military_battles where id=$1",[group]),120);
 await db.exec("update aeterna_private.named_alliances set duel_policy='any' where name='A2'");
 await assert.rejects(scalar("wealth.duel_join($1,4,$2::timestamptz)",[group,at(123)]),/aceite autorizado/);
 await assert.rejects(scalar("wealth.duel_join($1,3,$2::timestamptz)",[group,at(124)]),/aceite autorizado/);
 await scalar("wealth.duel_join($1,2,$2::timestamptz)",[group,at(125)]);
 await scalar("wealth.duel_join($1,3,$2::timestamptz)",[group,at(126)]);
 await scalar("wealth.duel_join($1,4,$2::timestamptz)",[group,at(127)]);
 await assert.rejects(scalar("wealth.duel_join($1,5,$2::timestamptz)",[group,at(128)]),/Não pertence/);
 await db.query(`update wealth.military_participants set snapshot=snapshot||case when side='attack' then '{"attack":700,"power":900,"counters":{}}'::jsonb else '{"defense":100,"power":100,"counters":{}}'::jsonb end where battle_id=$1`,[group]);
 assert.equal(await scalar("wealth.military_resolve_due($1::timestamptz)",[at(242)]),1);
 const r=await scalar("result from wealth.military_battles where id=$1",[group]);
 assert.equal((await scalar('public.military_rewards_self()')).insignias,5);
 assert.equal((await scalar('public.military_rankings()')).alliance_attack[0].wins,1);
 assert.equal(r.attack_points,1400);assert.equal(r.defense_points,200);assert.equal(r.honorable,null);
 assert.equal(await scalar("military_coward_until is null from wealth.homes where id=1"),true);
 assert.equal(await scalar("shield::text from wealth.homes where id=2"),shield2);
 assert.equal(await scalar("has_function_privilege('authenticated','wealth.duel_declare(bigint,bigint,uuid,timestamptz)','EXECUTE')"),false);
 assert.equal((await scalar('public.duel_directory()')).alliances.length,2);
 await db.exec("set mock.uid='00000000-0000-0000-0000-000000000004'");
 await assert.rejects(scalar(`public.duel_action('{"op":"policy","policy":"blocked"}'::jsonb)`),/insufficient_privilege|permission denied/);
 await db.exec("set mock.uid='00000000-0000-0000-0000-000000000002'");
 await scalar(`public.duel_action('{"op":"block","blocked":true}'::jsonb)`);
 assert.equal((await scalar('public.military_context()')).duel_blocked,true);
 await db.exec("set mock.uid='00000000-0000-0000-0000-000000000001'");
 await assert.rejects(scalar("wealth.duel_declare(1,2,null,$1::timestamptz)",[at(900)]),/Adversário indisponível/);
 await db.exec("create or replace function aeterna_private.calendar_at(timestamptz) returns table(era int,day int) language sql as $$select 1,61$$;");
 await assert.rejects(scalar("wealth.duel_declare(1,null,'00000000-0000-0000-0000-000000000022',$1::timestamptz)",[at(900)]),/Arrebatamento/);
 const expected=await scalar("last_seen::text from chronicles where chronicle_code='H1'");
 const rpc=await scalar("public.duel_action($1::jsonb)",[JSON.stringify({op:'declare',target:5,expected})]);
 assert.ok(rpc.battle_id);
 const st=await scalar('public.military_status()');assert.equal(st[0].mode,'duel');assert.equal(st[0].can_cancel,true);
 await scalar("public.duel_action($1::jsonb)",[JSON.stringify({op:'cancel',battle_id:rpc.battle_id})]);
 
});
