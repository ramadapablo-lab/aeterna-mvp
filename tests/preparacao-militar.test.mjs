import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Preparação militar: proteção, reservas, reforços, congelamento, cancelamento, chat e privacidade',async t=>{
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
 const time=Date.now();const at=seconds=>new Date(time+seconds*1000).toISOString();
 const declare=async (a,b,sec=0)=>scalar("wealth.military_declare($1,$2,'raid',true,$3::timestamptz)",[a,b,at(sec)]);
 await assert.rejects(declare(1,2),/Alvo protegido/);
 await db.exec('update wealth.homes set shield=null where id=2');
 const id=await declare(1,2);
 assert.equal(await scalar("extract(epoch from deadline-declared_at)::int from wealth.military_battles where id=$1",[id]),30);
 assert.equal(await scalar("shield is null from wealth.homes where id=1"),true);
 assert.equal(await scalar("jsonb_array_length(excluded_trips) from wealth.military_battles where id=$1",[id]),1);
 assert.equal(await scalar("(target_stock->'wood'->>'qty')::int from wealth.military_battles where id=$1",[id]),100);
 await assert.rejects(declare(5,2),/EM_COMBATE/);
 await assert.rejects(scalar("wealth.military_reinforce($1,5,'defense',$2::timestamptz)",[id,at(5)]),/Reforço indisponível/);
 await scalar("wealth.military_reinforce($1,3,'attack',$2::timestamptz)",[id,at(5)]);
 await scalar("wealth.military_reinforce($1,4,'defense',$2::timestamptz)",[id,at(6)]);
 assert.equal(await scalar("count(*)::int from wealth.military_participants where battle_id=$1 and active",[id]),4);
 await assert.rejects(scalar("wealth.military_reinforce($1,3,'attack',$2::timestamptz)",[id,at(7)]),/EM_COMBATE/);
 await db.exec("set mock.uid='00000000-0000-0000-0000-000000000002'");
 const status=await scalar('public.military_status()');assert.equal(status[0].role,'defender');assert.equal(status[0].locked,true);assert.equal(status[0].snapshot,undefined);
 await assert.rejects(scalar(`public.riches('{"op":"discard"}'::jsonb)`),/EM_COMBATE/);
 await assert.rejects(db.exec("update chronicles set dados_json='{}' where chronicle_code='H2'"),/EM_COMBATE/);
 await assert.rejects(scalar(`public.named_alliance_room('{"op":"leave"}'::jsonb)`),/EM_COMBATE/);
 await scalar(`public.named_alliance_room('{"op":"send","body":"Ajuda!"}'::jsonb)`);
 assert.equal(await scalar("count(*)::int from public.named_alliance_chat"),1);
 await assert.rejects(scalar('wealth.military_cancel($1,2,$2::timestamptz)',[id,at(10)]),/Cancelamento indisponível/);
 await assert.rejects(scalar('wealth.military_cancel($1,1,$2::timestamptz)',[id,at(31)]),/Cancelamento indisponível/);
 assert.equal(await scalar("wealth.military_locked('H2')"),true);
 await scalar('wealth.military_cancel($1,1,$2::timestamptz)',[id,at(12)]);
 assert.equal(await scalar("wealth.military_locked('H2')"),false);
 await assert.rejects(declare(1,2,60),/Aguarde antes de atacar novamente/);
 await db.exec("delete from aeterna_private.named_alliance_members where code='H3'");
 await assert.rejects(declare(1,3,60),/Aliado protegido/);
 await db.exec("delete from aeterna_private.named_alliances where id='00000000-0000-0000-0000-000000000022'");
 assert.equal(await scalar("count(*)::int from wealth.military_ex_allies where code_a='H2' and code_b='H4'"),1);
 assert.equal(await scalar("has_function_privilege('authenticated','wealth.military_declare(bigint,bigint,text,boolean,timestamptz)','EXECUTE')"),false);
 assert.equal(await scalar("has_table_privilege('authenticated','wealth.military_battles','SELECT')"),false);
});
