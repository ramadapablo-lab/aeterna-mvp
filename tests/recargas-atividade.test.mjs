import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
const read=p=>readFileSync(p,'utf8');
test('Recargas compradas: servidor preserva estoque, limite, relógio, proprietário e versão',async t=>{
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


 await db.exec(`alter table public.chronicles add column dados_json jsonb,add column last_seen timestamptz;
 create function public.pin_ready() returns boolean language sql as $$select true$$;
 update chronicles set last_seen=clock_timestamp(),dados_json=jsonb_build_object(
 'part1Version',6,'dailyResetKey',((clock_timestamp() at time zone 'UTC'-interval '10 hours')::date)::text,
 'expeditionCharges',0,'expeditionsToday',0,'expeditionChargeRegenAt',floor(extract(epoch from clock_timestamp())*1000)+500000,
 'runeInventory','[]'::jsonb,'equippedRunes','[]'::jsonb);
 `);
 await db.exec(read('supabase/migrations/035_recargas_atividade.sql'));
 const scalar=async sql=>Object.values((await db.query('select '+sql)).rows[0])[0];
 const req=async args=>(await db.query('select public.riches($1::jsonb) as d',[JSON.stringify(args)])).rows[0].d;
 let data=await req({op:'read',init:'yes',view:'shop'});
 assert.deepEqual(['recharge_1','recharge_2','recharge_5'].map(k=>data.catalog[k].price),[50,90,200]);
 for(const item of ['recharge_2','recharge_2','recharge_1','recharge_5']){
  data=await req({op:'shop',view:'shop',home:data.me.id,rev:data.me.revision,item,qty:1,expected_price:{recharge_1:50,recharge_2:90,recharge_5:200}[item]});
 }
 assert.equal(Number(data.me.gold),4570);
 const current=async()=>({expected:await scalar("last_seen::text from chronicles where chronicle_code='H1'"),home:1,rev:await scalar('revision from wealth.homes where id=1')});
 const redeem=async args=> (await db.query('select public.recharge_activity($1::jsonb) as d',[JSON.stringify(args)])).rows[0].d;
 const original=await current(),due=Number(await scalar("dados_json->>'expeditionChargeRegenAt' from chronicles where chronicle_code='H1'"));
 const two=await redeem({...original,item:'recharge_2'});
 assert.equal(two.charges,2);assert.equal(Number(two.due),due);
 await assert.rejects(redeem({...original,item:'recharge_2'}),/STALE_STATE/);
 await assert.rejects(redeem({...await current(),item:'recharge_5'}),/Nenhum item consumido/);
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='recharge_5'"),1);
 await assert.rejects(redeem({...await current(),home:2,item:'recharge_2'}),/Estado desatualizado/);
 assert.equal((await redeem({...await current(),item:'recharge_2'})).charges,4);
 const full=await redeem({...await current(),item:'recharge_1'});
 assert.equal(full.charges,5);assert.equal(Number(full.due),0);
 await db.exec("update chronicles set dados_json=dados_json||jsonb_build_object('expeditionCharges',0,'expeditionChargeRegenAt',floor(extract(epoch from clock_timestamp())*1000)-1000,'expeditionsToday',0) where chronicle_code='H1'");
 await assert.rejects(redeem({...await current(),item:'recharge_5'}),/Nenhum item consumido/);
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='recharge_5'"),1);
 await db.exec("update chronicles set dados_json=dados_json||jsonb_build_object('expeditionCharges',0,'expeditionChargeRegenAt',floor(extract(epoch from clock_timestamp())*1000)+500000,'expeditionsToday',10) where chronicle_code='H1'");
 await assert.rejects(redeem({...await current(),item:'recharge_5'}),/Limite diário/);
 await db.exec("update chronicles set dados_json=jsonb_set(dados_json,'{expeditionsToday}','0') where chronicle_code='H1'");
 assert.equal((await redeem({...await current(),item:'recharge_5'})).charges,5);
 assert.equal(await scalar("qty from wealth.stock where h=1 and item='recharge_5'"),0);
 assert.equal(await scalar("has_function_privilege('anon','public.recharge_activity(jsonb)','EXECUTE')"),false);
});
