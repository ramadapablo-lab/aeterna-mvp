import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Runas: sorteio autoritativo, inventário imutável, jornada e coleta válidas',async t=>{
 const db=new PGlite();t.after(()=>db.close());
 const old=read('supabase/migrations/023_riquezas_fase1.sql');
 await db.exec('create role anon;create role authenticated;');
 await db.exec(old.slice(old.indexOf('create schema wealth;'),old.indexOf('create function sell(')));
 await db.exec(`
 create schema auth;create schema aeterna_private;
 create function auth.uid() returns uuid language sql as $$select current_setting('mock.uid')::uuid$$;
 set mock.uid='00000000-0000-0000-0000-000000000001';
 create table aeterna_private.world(current_era int);insert into aeterna_private.world values(1);
 create table aeterna_private.autonomous_agents(code text,active boolean,gear jsonb,style text);
 create table public.chronicles(owner_id uuid,chronicle_code text,style text,dados_json jsonb);
 insert into chronicles values
 ('00000000-0000-0000-0000-000000000001','H1','Sombra','{}'),
 ('00000000-0000-0000-0000-000000000002','H2','Bastião','{}');
 create function aeterna_private.gate(text) returns void language sql as $$select$$;
 create function aeterna_private.calendar_at(timestamptz) returns table(era int,day int) language sql as $$select 1,15$$;
 create function public.pin_ready() returns boolean language sql as $$select true$$;
 insert into wealth.homes(era,code,owner_id,people,style,nickname) values
 (1,'H1','00000000-0000-0000-0000-000000000001','coralim','Sombra','A'),
 (1,'H2','00000000-0000-0000-0000-000000000002','coralim','Bastião','B'),
 (1,'BOT',null,'coralim','Sentinela','C');
 insert into aeterna_private.autonomous_agents values('BOT',true,'{}','Sentinela');
 `);
 await db.exec(read('supabase/migrations/037_nucleo_militar_pontos.sql'));
 await db.exec(`alter table public.chronicles add column last_seen timestamptz;
 create function aeterna_private.rune_bonus(jsonb,text) returns int language sql as $$select 0$$;
 `);
 await db.exec(read('supabase/migrations/038_runas_autoritativas.sql'));
 
 const scalar=async (sql,args=[])=>Object.values((await db.query('select '+sql,args)).rows[0])[0];

 const prior={runeInventory:[{id:'runa_Fúria',name:'Runa de Fúria',instanceId:'old',type:'Fúria',rarity:1}],equippedRunes:['old'],expeditionsTotal:0,farmSessionsToday:0};
 const draft={...prior,chronicleCode:'H1',runeInventory:[{instanceId:'forged',rarity:5,type:'Divindade'}],equippedRunes:['old','forged','old']};
 const auth=async (p,s,fresh=false,ts=1000000)=>scalar('wealth.authoritative_runes($1::jsonb,$2::jsonb,15,$3,$4,null)',[JSON.stringify(p),JSON.stringify(s),fresh,ts]);
 let c=await auth(prior,draft);assert.deepEqual(c.snapshot.runeInventory,prior.runeInventory);assert.deepEqual(c.snapshot.equippedRunes,['old']);
 assert.equal(await scalar("count(*)::int from wealth.rune_issuance"),0);
 let expedition={id:'exp-1',round:0,rounds:[{},{},{},{}],answers:[]};
 await auth(prior,{...draft,expeditionActive:expedition});
 await assert.rejects(auth(prior,{...draft,expeditionActive:{...expedition,round:2,answers:[{},{}]}}),/Início de expedição inválido/);
 const active={...prior,expeditionActive:expedition};
 await assert.rejects(auth(active,{...draft,expeditionActive:null,expeditionsTotal:1,expeditionHistory:[{id:'exp-1'}]}),/Expedição não concluída/);
 const finish={...active,expeditionActive:{...expedition,round:3,answers:[{},{},{}]}};
 const completed={...draft,expeditionActive:null,expeditionsTotal:1,expeditionHistory:[{id:'exp-1',rune:'forged'}]};
 c=await auth(finish,completed);assert.equal(await scalar("count(*)::int from wealth.rune_issuance where event='exp:exp-1'"),1);
 assert.notEqual(c.snapshot.expeditionHistory[0].rune,'forged');
 assert.equal((await auth(finish,completed)).awarded.length,0);
 const farm={startedAt:800000,endsAt:950000};
 await assert.rejects(auth(prior,{...draft,farmSessionsToday:1,farmActive:{...farm,endsAt:800001}}),/Início de coleta inválido/);
 const started={...prior,farmActive:farm,farmSessionsToday:1};
 await assert.rejects(auth(started,{...draft,farmSessionsToday:1,farmActive:null},false,900000),/Coleta ainda em andamento/);
 await auth(started,{...draft,farmSessionsToday:1,farmActive:null});
 assert.equal(await scalar("count(*)::int from wealth.rune_issuance where event='farm:800000'"),1);
 assert.equal((await auth(started,{...draft,farmSessionsToday:1,farmActive:null})).awarded.length,0);
 const forced=await scalar("wealth.issue_rune('H1','forced',1,1000000)");
 assert.match(forced.instanceId,/^r-srv-/);assert.equal(await scalar("wealth.issue_rune('H1','forced',1,1000000)"),null);
 assert.equal(await scalar("has_function_privilege('authenticated','wealth.issue_rune(text,text,numeric,bigint)','EXECUTE')"),false);
});
