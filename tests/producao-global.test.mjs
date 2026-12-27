import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Produção global: materiais, relógios, conclusão única, isolamento e Autônomos usam a mesma fila',async t=>{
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
 update chronicles set last_seen=clock_timestamp(),dados_json=jsonb_build_object(
 'part1Version',6,'dailyResetKey',((clock_timestamp() at time zone 'UTC'-interval '10 hours')::date)::text,
 'expeditionCharges',0,'expeditionsToday',0,'expeditionChargeRegenAt',floor(extract(epoch from clock_timestamp())*1000)+500000,
 'runeInventory','[]'::jsonb,'equippedRunes','[]'::jsonb);
 `);
 await db.exec(read('supabase/migrations/035_recargas_atividade.sql'));

 await db.exec(read('supabase/migrations/036_producao_global.sql'));
 const scalar=async sql=>Object.values((await db.query('select '+sql)).rows[0])[0];
 const req=async args=>(await db.query('select public.riches($1::jsonb) as d',[JSON.stringify(args)])).rows[0].d;
 let data=await req({op:'read',init:'yes',view:'shop'});
 assert.deepEqual(['produce_10','produce_30','produce_60','produce_180'].map(k=>data.catalog[k].price),[50,120,200,500]);
 assert.deepEqual(data.rules.production_times.home,[0,60,120,240]);
 await db.exec("select wealth.put(1,'rock',120);select wealth.put(1,'wood',150);select wealth.put(1,'iron',100);select wealth.put(2,'rock',80);");
 const op=async (action,extra={})=>{data=await req({op:action,view:'forge',home:1,rev:data.me.revision,...extra});};
 await op('craft',{item:'arch'});
 assert.equal(data.stock.rock[0],110);
 assert.equal(data.stock.arch,undefined);
 assert.equal(data.production.length,1);
 await assert.rejects(op('craft',{item:'arch'}),/Produção já em andamento/);
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='rock'"),110);
 await op('home');
 assert.equal(data.me.home,1);
 assert.equal(data.production.length,2);
 await db.exec("select wealth.queue_production(2,'fort',null,1,'2030-01-01 00:00:00+00');update wealth.production_jobs set due='2030-01-01 00:15:00+00' where h=1 and kind='craft';update wealth.production_jobs set due='2030-01-01 00:40:00+00' where h=1 and kind='home'");
 await op('shop',{item:'produce_10',expected_price:50});
 await op('shop',{item:'produce_10',expected_price:50});
 await db.exec("select wealth.production_boost_add(1,'produce_10',1,'2030-01-01 00:00:00+00')");
 const due=async (h,k)=>new Date(await scalar("due from wealth.production_jobs where h="+h+" and kind='"+k+"'")).toISOString();
 assert.equal(await due(1,'craft'),'2030-01-01T00:10:00.000Z');
 assert.equal(await due(1,'home'),'2030-01-01T00:35:00.000Z');
 assert.equal(await due(2,'fort'),'2030-01-01T00:10:00.000Z');
 await db.exec("select wealth.production_boost_add(1,'produce_10',1,'2030-01-01 00:02:00+00')");
 assert.equal(await due(1,'home'),'2030-01-01T00:30:00.000Z');
 // Novo trabalho iniciado durante a vigência também recebe 1,5x.
 await db.exec("select wealth.put(1,'rock',20);select wealth.queue_production(1,'fort',null,1,'2030-01-01 00:03:00+00')");
 assert.equal(await due(1,'fort'),'2030-01-01T00:09:40.000Z');
 await db.exec("select wealth.finish_production('2030-01-01 00:10:00+00');select wealth.finish_production('2030-01-01 00:10:00+00')");
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='arch'"),1);
 assert.equal(await scalar("forts[1] from wealth.homes where id=1"),1);
 assert.equal(await scalar("home from wealth.homes where id=1"),1);
 assert.equal(await scalar("count(*)::int from wealth.production_jobs where h=1"),1);
 await db.exec("select wealth.finish_production('2030-01-01 00:30:00+00')");
 assert.equal(await scalar("home from wealth.homes where id=1"),2);
 assert.equal(await scalar("count(*)::int from wealth.production_jobs"),0);
 // Upgrade do armazém também espera e não requer um novo worker.
 await db.exec("select wealth.put(1,'wood',350);select wealth.queue_production(1,'depot',null,0,'2030-01-01 01:00:00+00')");
 assert.equal(await scalar("depot from wealth.homes where id=1"),1);
 await db.exec("select wealth.finish_production('2030-01-01 01:30:00+00')");
 assert.equal(await scalar("depot from wealth.homes where id=1"),2);
 // Bot usa materiais e fila, sem bônus.
 await db.exec("insert into aeterna_private.autonomous_agents values('BOT',true);insert into wealth.homes(era,code,people,style,nickname) values(1,'BOT','coralim','Sombra','Bot');update wealth.rules set bots=true;select wealth.put(3,'wood',120);select wealth.put(3,'rock',100);select wealth.put(3,'iron',60);select wealth.bot_economy(3)");
 assert.equal(await scalar("home from wealth.homes where id=3"),1);
 assert.equal(await scalar("count(*)::int from wealth.production_jobs where h=3 and kind='home'"),1);
 assert.equal(await scalar("qty from wealth.stock where h=3 and item='wood'"),0);
 assert.equal(await scalar("wealth.expedition_bonus_for_roll(0.001)"),'shield_24h');
 assert.equal(await scalar("wealth.expedition_bonus_for_roll(0.11)"),'recharge_1');
 assert.equal(await scalar("wealth.expedition_bonus_for_roll(0.132)"),'recharge_2');
 assert.equal(await scalar("wealth.expedition_bonus_for_roll(0.1355)"),'recharge_5');
 assert.equal(await scalar("wealth.expedition_bonus_for_roll(0.14)"),null);
 await db.exec(`create or replace function wealth.expedition_bonus_for_roll(p double precision) returns text language sql immutable as $$select 'recharge_1'::text$$;
 insert into wealth.reward_grants(h,event,amount) values(1,'exp:1',3);
 insert into wealth.reward_grants(h,event,amount) values(1,'exp:1',3) on conflict do nothing;
 insert into wealth.reward_grants(h,event,amount) values(1,'farm:1',1);`);
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='recharge_1'"),1);
 assert.equal(await scalar("has_table_privilege('authenticated','wealth.production_jobs','SELECT')"),false);
 assert.equal(await scalar("has_function_privilege('anon','wealth.queue_production(bigint,text,text,int,timestamptz)','EXECUTE')"),false);
});

test('Forja apresenta cronômetro global e trabalho pendente sem consultar banco por segundo',async t=>{
 const {window:w}=new JSDOM('<div id="tab-forja"></div><section id="wealth"></section>',{runScripts:'outside-only',pretendToBeVisual:true,url:'https://aeterna.test/'});t.after(()=>w.close());
 const end=new Date(Date.now()+600000).toISOString(),due=new Date(Date.now()+300000).toISOString();
 const catalog={arch:{id:'arch',label:'Arco de pedra',kind:'decor',recipe:{rock:10}},rock:{id:'rock',label:'Pedra',kind:'material'}};
 w.state={chronicleCode:'LAB-TEST',initialized:true};w.ascReady=true;w.Vigilia={stop:()=>false};w.Mundo={fmt:String,setGold(){},now:Date.now};
 w.showToast=()=>{};let calls=0;
 w.sbClient={rpc:async()=>{calls++;return {data:{me:{id:1,code:'LAB-TEST',revision:0,gold:0,depot:1,people:'coralim',production_boost_until:end},room:500,catalog,rules:{shop:true,war:false,capacity:[500],production_times:{craft:[5,10,15,20,25,30]}},stock:{rock:[20,0,20]},production:[{kind:'craft',job_key:'arch',item:'arch',target:1,due}]}};}};
 w.eval(read('riqueza-assets.js')+'\n'+read('riquezas.js'));w.Riquezas.tab('forja');await new Promise(r=>setTimeout(r,10));
 assert.equal(w.document.querySelectorAll('[data-production-countdown]').length,2);
 assert.match(w.document.querySelector('[data-production-countdown]').textContent,/00:10:00|00:09:59/);
 assert.equal(w.document.querySelector('[data-act="craft"]').disabled,true);
 await new Promise(r=>setTimeout(r,1050));assert.equal(calls,1);
});
