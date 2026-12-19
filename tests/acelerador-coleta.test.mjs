import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Acelerador global: tempos exatos, estoque preservado, extensão sem empilhar velocidade, sem afetar outro jogador',async t=>{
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
 create function wealth.home_recipes() returns jsonb language sql as $$select '{}'::jsonb$$;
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

 const scalar=async sql=>Object.values((await db.query('select '+sql)).rows[0])[0];
 const req=async args=>(await db.query('select public.riches($1::jsonb) as d',[JSON.stringify(args)])).rows[0].d;
 let data=await req({op:'read',init:'yes',view:'shop'});
 assert.deepEqual(['wind','breath','collect_60','collect_180'].map(k=>data.catalog[k].price),[50,120,200,500]);
 assert.deepEqual(data.rules.store_cost,[0,350,1300,3000]);
 assert.equal(data.rules.war,false);
 const op=async (action,k,n=1)=>{data=await req({op:action,view:'routes',home:data.me.id,rev:data.me.revision,item:k,qty:n,expected_price:{wind:50,breath:120}[k]});};
 await op('shop','wind');await op('shop','wind');
 // Horários fixos permitem verificar as duas formas de redução sem tolerância.
 await db.exec(`insert into wealth.trips(h,item,carts,amount,due) values
 (1,'rock',1,20,'2030-01-01 00:15:00+00'),(1,'iron',1,15,'2030-01-01 00:40:00+00'),
 (2,'rock',1,20,'2030-01-01 00:40:00+00');`);
 await db.exec("select wealth.collection_boost_add(1,'wind',1,'2030-01-01 00:00:00+00')");
 const due=async (h,k)=>new Date(await scalar("due from wealth.trips where h="+h+" and item='"+k+"'")).toISOString();
 assert.equal(await due(1,'rock'),'2030-01-01T00:10:00.000Z');
 assert.equal(await due(1,'iron'),'2030-01-01T00:35:00.000Z');
 assert.equal(await due(2,'rock'),'2030-01-01T00:40:00.000Z');
 await db.exec("select wealth.collection_boost_add(1,'wind',1,'2030-01-01 00:02:00+00')");
 assert.equal(await due(1,'rock'),'2030-01-01T00:10:00.000Z');
 assert.equal(await due(1,'iron'),'2030-01-01T00:30:00.000Z');
 assert.equal(new Date(await scalar('collection_boost_until from wealth.homes where id=1')).toISOString(),'2030-01-01T00:20:00.000Z');
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='wind'"),0);
 await assert.rejects(db.exec("select wealth.collection_boost_add(1,'wind',1,'2030-01-01 00:03:00+00')"),/Estoque livre insuficiente/);
 // Rota iniciada durante o efeito: 10 min de trabalho / 1,5 = 6m40s.
 await db.exec("delete from wealth.trips where h=1; update wealth.homes set collection_boost_until=clock_timestamp()+interval '20 minutes' where id=1");
 await op('collect','wood');
 const duration=Date.parse(data.trips[0].due)-Date.now();
 assert.ok(duration>398000&&duration<=401000,duration);
 // Antigo cliente não pode consumir acelerador como desconto individual.
 await assert.rejects(req({op:'collect',home:1,rev:data.me.revision,item:'wood',qty:1,boost:'wind'}),/global/);
 // Sorteio único, só em expedição validada pelo ledger.
 assert.equal(await scalar("wealth.expedition_shield_for_roll(0.001)"),'shield_24h');
 assert.equal(await scalar("wealth.expedition_shield_for_roll(0.005)"),'large');
 assert.equal(await scalar("wealth.expedition_shield_for_roll(0.03)"),'small');
 assert.equal(await scalar("wealth.expedition_shield_for_roll(0.05)"),null);
 await db.exec(`create or replace function wealth.expedition_shield_for_roll(p double precision) returns text language sql immutable as $$select 'small'::text$$;
 insert into wealth.reward_grants(h,event,amount) values(1,'exp:1',3);
 insert into wealth.reward_grants(h,event,amount) values(1,'exp:1',3) on conflict do nothing;
 insert into wealth.reward_grants(h,event,amount) values(1,'farm:1',1);`);
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='small'"),1);
 assert.equal(await scalar("bonus_item from wealth.reward_grants where h=1 and event='exp:1'"),'small');
 assert.equal(await scalar("count(*)::int from wealth.notices where h=1"),1);
});
test('Carroças exibem um cronômetro local e nenhuma seleção de acelerador individual',async t=>{
 const {window:w}=new JSDOM('<div id="tab-rotas"></div><section id="wealth"></section>',{runScripts:'outside-only',pretendToBeVisual:true});
 t.after(()=>w.close());
 const end=new Date(Date.now()+600000).toISOString();
 const catalog={wood:{id:'wood',label:'Madeira',kind:'material',minutes:10,yield:25},wind:{id:'wind',label:'Coleta 10 min',kind:'use',price:50}};
 w.ascReady=true;w.Vigilia={stop:()=>false};w.Mundo={fmt:String,setGold(){},now:Date.now};
 w.showToast=()=>{};let calls=0;
 w.sbClient={rpc:async()=>{calls++;return {data:{me:{id:1,revision:0,gold:0,depot:1,people:'coralim',collection_boost_until:end},room:500,catalog,rules:{shop:true,war:false,capacity:[500],carts:[4]}}};}};
 w.eval(read('riqueza-assets.js')+'\n'+read('riquezas.js'));
 w.Riquezas.tab('rotas');await new Promise(r=>setTimeout(r,10));
 assert.equal(w.document.querySelectorAll('[data-collection-countdown]').length,1);
 assert.match(w.document.querySelector('[data-collection-countdown]').textContent,/00:10:00|00:09:59/);
 assert.equal(w.document.querySelectorAll('[name=boost]').length,0);
 await new Promise(r=>setTimeout(r,1050));assert.equal(calls,1);
});
