import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Resolução militar: saque, estoque protegido, espólios, escudo, desonra e idempotência',async t=>{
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
 await assert.rejects(scalar(`public.military_action('{"op":"declare","target":2,"mode":"raid","grouped":false}'::jsonb)`),/Guerra indisponível/);
 assert.equal((await scalar('public.military_context()')).enabled,false);
 const time=Date.now();const at=seconds=>new Date(time+seconds*1000).toISOString();
 await db.exec("update wealth.rules set military_enabled=true;update wealth.homes set shield=null,depot=2 where id=2; select wealth.put(2,'wood',900); select wealth.put(2,'arch',10);select wealth.put(2,'fountain',10);insert into wealth.places values(2,'slot1','arch');");
 const id=await scalar("wealth.military_declare(1,2,'raid',true,$1::timestamptz)",[at(0)]);
 await scalar("wealth.military_reinforce($1,3,'attack',$2::timestamptz)",[id,at(5)]);
 await db.query(`update wealth.military_participants set snapshot=snapshot||case when side='attack' then '{"attack":2000,"power":1000,"counters":{}}'::jsonb else '{"defense":900,"territorial":100,"power":700,"counters":{}}'::jsonb end where battle_id=$1`,[id]);
 await db.exec("select wealth.put(2,'wood',100)");
 assert.equal(await scalar('wealth.military_resolve_due($1::timestamptz)',[at(29)]),0);
 assert.equal(await scalar('wealth.military_resolve_due($1::timestamptz)',[at(31)]),1);
 const report=await scalar('loot from wealth.military_battles where id=$1',[id]);
 assert.equal((await scalar('public.military_context()')).enabled,true);
 assert.equal(report.wood.eligible,1000);assert.equal(report.wood.protected,200);assert.equal(report.wood.taken,720);
 assert.equal(report.wood.distribution.H1.amount,504);assert.equal(report.wood.distribution.H3.amount,216);
 assert.equal(await scalar("qty from wealth.stock where h=2 and item='wood'"),380);
 assert.equal(await scalar("sum(qty+waiting)::int from wealth.stock where h in (1,3) and item='wood'"),720);
 assert.equal(await scalar("qty from wealth.stock where h=2 and item='fountain'"),10);
 assert.equal(await scalar("count(*)::int from wealth.places where h=2 and item='arch'"),1);
 assert.equal(await scalar("extract(epoch from shield-$1::timestamptz)::int from wealth.homes where id=2",[at(31)]),900);
 assert.equal(await scalar("wealth.military_locked('H2')"),false);
 assert.equal(await scalar('wealth.military_resolve_due($1::timestamptz)',[at(32)]),0);
 const reports=await scalar('public.military_reports()');assert.equal(reports[0].id,id);assert.equal(reports[0].participant_code,'H1');assert.equal(reports[0].labels.wood,'Madeira ancestral');
 await db.exec("set mock.uid='00000000-0000-0000-0000-000000000005'");
 assert.deepEqual(await scalar('public.military_reports()'),[]);
 const id2=await scalar("wealth.military_declare(1,2,'raid',false,$1::timestamptz)",[at(932)]);
 await db.query(`update wealth.military_participants set snapshot=snapshot||case when side='attack' then '{"attack":2000,"power":1000,"counters":{}}'::jsonb else '{"defense":500,"territorial":0,"power":200,"counters":{}}'::jsonb end where battle_id=$1`,[id2]);
 assert.equal(await scalar('wealth.military_resolve_due($1::timestamptz)',[at(963)]),1);
 assert.equal(await scalar("loot->'wood'->>'taken' from wealth.military_battles where id=$1",[id2]),'15');
 assert.equal(await scalar("extract(epoch from military_coward_until-$1::timestamptz)::int from wealth.homes where id=1",[at(963)]),86400);
 await db.exec("set mock.uid='00000000-0000-0000-0000-000000000001'");
 await assert.rejects(scalar(`public.military_action('{"op":"declare","target":5,"mode":"attack","grouped":false}'::jsonb)`),/Sessão desatualizada/);
 const expected=await scalar("last_seen::text from chronicles where chronicle_code='H1'");
 const action=await scalar("public.military_action($1::jsonb)",[JSON.stringify({op:'declare',target:5,mode:'attack',grouped:false,expected})]);
 assert.equal(await scalar("actor from wealth.military_battles where id=$1",[action.battle_id]),1);
 await scalar("public.military_action($1::jsonb)",[JSON.stringify({op:'cancel',battle_id:action.battle_id})]);
 assert.equal(await scalar("status from wealth.military_battles where id=$1",[action.battle_id]),'cancelled');
 const id3=await scalar("wealth.military_declare(1,5,'attack',false,$1::timestamptz)",[at(2000)]);
 await db.query(`update wealth.military_participants set snapshot=snapshot||case when side='attack' then '{"attack":400,"power":1000,"counters":{}}'::jsonb else '{"defense":500,"territorial":0,"power":700,"counters":{}}'::jsonb end where battle_id=$1`,[id3]);
 assert.equal(await scalar('wealth.military_resolve_due($1::timestamptz)',[at(2031)]),1);
 assert.equal(await scalar("result->>'outcome' from wealth.military_battles where id=$1",[id3]),'defense');
 assert.deepEqual(await scalar("loot from wealth.military_battles where id=$1",[id3]),{});
 assert.equal(await scalar("extract(epoch from shield-$1::timestamptz)::int from wealth.homes where id=5",[at(2031)]),900);
});
