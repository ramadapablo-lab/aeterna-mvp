import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Pontuação militar: janela de 6h, saldo, glória, condecorações, desonra e rankings',async t=>{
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
 await db.exec("update wealth.rules set military_enabled=true;update wealth.homes set shield=null");
 const fight=async (sec,mode='attack',group=false,defenseWins=false,dishonor=false)=>{
   const id=await scalar("wealth.military_declare(1,2,$1,$2,$3::timestamptz)",[mode,group,at(sec)]);
   if(group){await scalar("wealth.military_reinforce($1,3,'attack',$2::timestamptz)",[id,at(sec+2)]);await scalar("wealth.military_reinforce($1,4,'defense',$2::timestamptz)",[id,at(sec+3)]);}
   await db.query(`update wealth.military_participants set snapshot=snapshot||case when side='attack' then jsonb_build_object('attack',$2::int,'power',1000,'counters','{}'::jsonb) else jsonb_build_object('defense',$3::int,'territorial',0,'power',$4::int,'counters','{}'::jsonb) end where battle_id=$1`,[id,defenseWins?100:1000,defenseWins?1000:100,dishonor?100:900]);
   assert.equal(await scalar("wealth.military_resolve_due($1::timestamptz)",[at(sec+30)]),1);
   return id;
 };
 const a=await fight(0);
 assert.equal((await scalar('public.military_rewards_self()')).insignias,5);
 assert.equal((await scalar('public.military_rewards_self()')).gloria,5);
 const repeat=await fight(931);
 assert.equal(await scalar("recognition->>'reason' from wealth.military_battles where id=$1",[repeat]),'window');
 assert.equal((await scalar('public.military_rewards_self()')).insignias,5);
 const opposite=await fight(1862,'attack',false,true,true);
 assert.equal(await scalar("recognition->>'reason' from wealth.military_battles where id=$1",[opposite]),'recognized');
 assert.equal((await scalar('public.military_rewards_self()')).insignias,2);
 assert.equal((await scalar('public.military_rewards_self()')).gloria,5);
 const coward=await fight(2793,'raid',false,false,true);
 assert.equal(await scalar("recognition->>'reason' from wealth.military_battles where id=$1",[coward]),'dishonorable');
 const later=await fight(21631,'attack',true);
 assert.equal((await scalar('public.military_rewards_self()')).insignias,5);
 const rankings=await scalar('public.military_rankings()');
 assert.equal(rankings.player_attack[0].wins,2);
 assert.equal(rankings.alliance_attack[0].name,'A1');
 assert.equal(rankings.alliance_attack[0].wins,1);
 assert.equal(rankings.alliance_defense[0].losses,1);
 assert.equal(rankings.player_defense[0].wins,1);
 assert.equal(await scalar("count(*)::int from wealth.military_awards where battle_id=$1",[later]),4);
 // Atualizar a pontuação anterior para verificar condecoração permanente.
 await db.exec("update wealth.military_progress set insignias=99,gloria=99,peak=99 where owner_id='00000000-0000-0000-0000-000000000001'");
 await scalar("wealth.military_award($1,'00000000-0000-0000-0000-000000000001','attack',true,5)",[coward]);
 await scalar("wealth.military_award($1,'00000000-0000-0000-0000-000000000001','attack',true,5)",[coward]);
 assert.equal((await scalar('public.military_rewards_self()')).medals[0].name,'Combatente');
 await scalar("wealth.military_award($1,'00000000-0000-0000-0000-000000000001','attack',false,-10)",[repeat]);
 const p=await scalar('public.military_rewards_self()');assert.equal(p.insignias,94);assert.equal(p.gloria,104);assert.equal(p.medals[0].name,'Combatente');
 // Autônomo permanece saqueável, mas não concede reconhecimento.
 await db.exec("insert into aeterna_private.autonomous_agents(code,active,gear,style) values('BOT1',true,'{}','Sombra');insert into wealth.homes(era,code,people,style,nickname) values(1,'BOT1','coralim','Sombra','Bot');");
 const bot=await scalar("id from wealth.homes where code='BOT1'");
 const botId=await scalar("wealth.military_declare(1,$1,'attack',false,$2::timestamptz)",[bot,at(23000)]);
 await db.query(`update wealth.military_participants set snapshot=snapshot||case when side='attack' then '{"attack":1000,"power":1000,"counters":{}}'::jsonb else '{"defense":100,"power":900,"counters":{}}'::jsonb end where battle_id=$1`,[botId]);
 await scalar("wealth.military_resolve_due($1::timestamptz)",[at(23030)]);
 assert.equal(await scalar("recognition->>'reason' from wealth.military_battles where id=$1",[botId]),'autonomous');
 assert.equal((await scalar('public.military_rewards_self()')).insignias,94);
 const publicRows=await scalar('public.military_public_feed()');assert.equal(publicRows[0].result,undefined);assert.equal(publicRows[0].loot,undefined);
 assert.equal(await scalar("has_table_privilege('authenticated','wealth.military_progress','UPDATE')"),false);
 // Arquivo de aliança fica no ranking mesmo após exclusão.
 await db.exec("delete from aeterna_private.named_alliances where name='A1'");
 assert.equal((await scalar('public.military_rankings()')).alliance_attack[0].historical,true);
});
