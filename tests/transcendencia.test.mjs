import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Transcendência: patrimônio, pontos permanentes e sucessão',async t=>{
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
 await db.exec(`
 alter table aeterna_private.world add column origin timestamptz default now();
 create table aeterna_private.era_end(era int,ended_at timestamptz);
 create table aeterna_private.finalists(era int,owner_id uuid,code text,position bigint,divo boolean,record jsonb);
 create table aeterna_private.vigil(mode text); insert into aeterna_private.vigil values('live');
 alter table public.chronicles add column years int default 20;
 alter table public.chronicles add column raids_won int default 0;
 create or replace function aeterna_private.qualified(j jsonb) returns boolean language sql immutable as $$select coalesce((j->>'raidsWon')::int>=40,false)$$;
 create function public.pulse(request jsonb) returns jsonb language plpgsql as $$declare c public.chronicles;cal record;begin select * into c from public.chronicles where owner_id=auth.uid();select * into cal from aeterna_private.calendar_at(now());return jsonb_build_object('qualified',cal.day=63 and aeterna_private.qualified(c.dados_json));end$$;
 create function public.world_clock() returns jsonb language plpgsql as $$begin return (select jsonb_build_object('era',era,'day',day,'ms',1,'vigil',to_jsonb(v)) from aeterna_private.calendar_at(now()) cal cross join aeterna_private.vigil v);end$$;
 `);
 const lifecycle=read('supabase/migrations/030_ciclo_de_vida_descarte.sql');
 await db.exec(lifecycle.slice(lifecycle.indexOf('CREATE OR REPLACE FUNCTION aeterna_private.roll_world()'),lifecycle.indexOf('CREATE OR REPLACE FUNCTION aeterna_private.save_chronicle')));
 await db.exec(read('supabase/migrations/044_meta_amaravati.sql'));
 await db.exec(`
 alter table chronicles add column real_day int default 15,add column steps int default 0,add column creature_id text default 'coralim';
 alter table aeterna_private.autonomous_agents add column persona text default 'coralim',add column name text default 'Bot';
 `);
 await db.exec(read('supabase/migrations/023_riquezas_fase1.sql').split('create function sync_homes(e int)')[1].split('create function upkeep()')[0].replace(/^/,'create function wealth.sync_homes(e int)'));
 await db.exec(read('supabase/migrations/045_transcendencia_sucessao.sql'));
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
 insert into aeterna_private.named_alliance_members(alliance_id,era,code) values
 ('00000000-0000-0000-0000-000000000011',1,'H1'),('00000000-0000-0000-0000-000000000011',1,'H3'),
 ('00000000-0000-0000-0000-000000000022',1,'H2'),('00000000-0000-0000-0000-000000000022',1,'H4');
 update wealth.homes set shield=now()+interval '1 hour' where id in (1,2);
 insert into wealth.trips(h,item,carts,amount,due) values(2,'wood',1,25,now()+interval '1 hour');
 select wealth.put(2,'wood',100);
 `);
 await db.exec(`alter table aeterna_private.named_alliance_members add foreign key(alliance_id) references aeterna_private.named_alliances(id) on delete cascade;
 alter table public.named_alliance_chat add foreign key(alliance_id) references aeterna_private.named_alliances(id) on delete cascade;
 update chronicles set real_day=61 where chronicle_code='H1';`);
 assert.equal(await scalar("leader_code from aeterna_private.named_alliances where name='A1'"),'H3');
 assert.equal(await scalar("count(*)::int from wealth.military_ex_allies where code_a='H1' and code_b='H3'"),1);
 await db.exec(`insert into wealth.reward_grants(h,event,amount) values(1,'exp:1',3); select wealth.put(1,'wood',100);`);
 const owner='00000000-0000-0000-0000-000000000001';
 const fulfilled={runeInventory:[],equippedRunes:[],chestItems:[{id:'init_gala',type:'gala_skin',used:false}],expeditionsTotal:350,completedRare:[1,2,3,4],unlockedTitles:['t_andarilho'],raptureCompletedDays:[1,2,3],raidsWon:999,insignias:999999};
 await db.query("update chronicles set dados_json=$1::jsonb where owner_id=$2",[JSON.stringify(fulfilled),owner]);
 await db.query("insert into wealth.military_progress values($1,249,999,999)",[owner]);
 assert.equal(await scalar('aeterna_private.qualified($1::jsonb,$2::uuid)',[JSON.stringify(fulfilled),owner]),false);
 assert.equal((await scalar("public.world_clock()")).amaravati.goal,250);
 assert.equal((await scalar("public.military_rewards_self()")).goal,250);
 await db.query("update wealth.military_progress set insignias=250 where owner_id=$1",[owner]);
 assert.equal(await scalar('aeterna_private.qualified($1::jsonb,$2::uuid)',[JSON.stringify(fulfilled),owner]),true);
 for(const patch of [{expeditionsTotal:349},{completedRare:[1,2,3]},{unlockedTitles:[]},{raptureCompletedDays:[1,2]}])assert.equal(await scalar('aeterna_private.qualified($1::jsonb,$2::uuid)',[JSON.stringify({...fulfilled,...patch}),owner]),false);
 assert.equal(await scalar('aeterna_private.qualified($1::jsonb,null::uuid)',[JSON.stringify(fulfilled)]),false);
 assert.equal(await scalar('aeterna_private.qualified($1::jsonb)',[JSON.stringify({...fulfilled,expeditionsTotal:351})]),false);
 await db.exec("create or replace function aeterna_private.calendar_at(timestamptz) returns table(era int,day int) language sql as $$select 1,63$$;");
 assert.equal((await scalar("public.pulse('{}')")).qualified,true);
 await db.query("update chronicles set dados_json=$1::jsonb where chronicle_code='H2'",[JSON.stringify(fulfilled)]);
 await db.exec("insert into wealth.military_progress values('00000000-0000-0000-0000-000000000002',249,999,999)");
 await db.exec("create or replace function aeterna_private.calendar_at(timestamptz) returns table(era int,day int) language sql as $$select 2,1$$;");
 await scalar('aeterna_private.roll_world()');
 assert.equal(await scalar("count(*)::int from aeterna_private.named_alliances"),0);
 await db.exec(`insert into aeterna_private.autonomous_agents(code,active,style,persona,name) values('BOT',true,'Sentinela','alvor','Autônomo');
 insert into wealth.homes(era,code,people,style,nickname,gold) values(1,'BOT','alvor','Sentinela','Autônomo',90);
 select wealth.inherit_bots(2);select wealth.inherit_bots(2);`);
 assert.equal(await scalar("generation from wealth.homes where code='BOT'"),1);
 assert.equal(Number(await scalar("gold from wealth.homes where code='BOT'")),90);
 assert.equal(await scalar("count(*)::int from wealth.existence_history where to_code='BOT'"),1);
 const permanent=await scalar("wealth.military_components('Sombra',60,'{}','{}',1,'{}',0)");
 await db.query("insert into chronicles(owner_id,chronicle_code,style,creature_id,player_name,dados_json) values($1,'NEW','Bastião','alvor','Nova','{}')",[owner]);
 assert.equal(await scalar("generation from wealth.homes where code='NEW'"),1);
 assert.equal(await scalar("id::int from wealth.homes where code='NEW'"),1);
 assert.equal(Number(await scalar("inherited_attack from wealth.homes where code='NEW'")),Math.floor(permanent.permanent_attack/2));
 assert.equal(Number(await scalar("inherited_defense from wealth.homes where code='NEW'")),Math.floor(permanent.permanent_defense*0.6));
 assert.equal(Number(await scalar("gold from wealth.homes where code='NEW'")),5000);
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='wood'"),100);
 assert.equal(await scalar("count(*)::int from wealth.reward_grants where h=1 and event='era:1:exp:1'"),1);
 assert.equal((await scalar("public.existence_history('NEW')")).history[0].code,'H1');
 assert.equal((await scalar("dados_json from chronicles where chronicle_code='NEW'")).chestItems[0].id,'init_gala');
 assert.equal((await scalar("wealth.military_snapshot(1)")).generation,1);
 const result=await scalar('wealth.amaravati_status($1::uuid)',[owner]);
 assert.equal(result.finalized.divo,true);assert.equal(result.finalized.insignias,250);
 assert.equal(await scalar("is_divo from chronicles where chronicle_code='H1'"),true);
 assert.equal(await scalar("is_divo from chronicles where chronicle_code='H2'"),false);
 await db.query("update wealth.military_progress set insignias=100 where owner_id=$1",[owner]);
 assert.equal((await scalar('wealth.amaravati_status($1::uuid)',[owner])).finalized.insignias,250);
 assert.equal(await scalar("has_function_privilege('authenticated','aeterna_private.qualified(jsonb,uuid)','EXECUTE')"),false);
});
