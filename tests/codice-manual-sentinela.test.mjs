import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {JSDOM} from 'jsdom';
import {PGlite} from '@electric-sql/pglite';
const read=p=>readFileSync(p,'utf8');
const config=JSON.parse(read('supabase/migrations/037_nucleo_militar_pontos.sql').match(/select '({[\s\S]+?})'::jsonb/)[1]);

test('Códice dos povos e página de Ravena; manual e simulador sem rede',t=>{
 const {window:w}=new JSDOM('<div id="codexPanel"></div><div id="manual"></div>',{runScripts:'outside-only'});t.after(()=>w.close());
 w.eval(read('codice-dados.js'));w.eval(read('codice.js'));w.eval(read('manual-guerra.js'));
 assert.equal(w.AETERNA_CODEX.length,10);
 assert.ok(w.AETERNA_CODEX.every(x=>x.sections.length>=2&&x.sections.every(s=>s.paragraphs.length)));
 w.document.querySelector('[data-people=nyxel]').click();
 assert.match(w.document.querySelector('.codex-page').textContent,/Nyxeis/);
 assert.match(w.document.querySelector('.codex-page').textContent,/Noite da Omissão/);
 assert.equal(w.document.querySelector('.codex-intro img').getAttribute('src'),'./mai_nyxel.jpg');
 w.document.querySelector('[data-people=ravena]').click();
 assert.equal(w.document.querySelector('.codex-page').textContent,'Ravena é a Eterna.');
 assert.equal(w.document.querySelector('.codex-page img'),null);
 assert.match(read('index.html'),/data-area="perfis,alianca,codice"/);
 const root=w.document.getElementById('manual');root.innerHTML=w.ManualGuerra.html(config);w.ManualGuerra.bind(root,config);
 assert.equal(root.querySelectorAll('details').length,10);
 const form=root.querySelector('form');form.elements.mode.value='raid';
 form.dispatchEvent(new w.Event('submit',{cancelable:true}));
 assert.match(form.querySelector('output').textContent,/Vitória do defensor/);
 const base={mode:'raid',attack:[{points:85000,power:85000}],defense:[{points:50000,power:50000}],territory:0,warehouse:4,stock:150000};
 let r=w.ManualGuerra.calculate(config,base);
 assert.equal(r.taken,47250);assert.equal(r.remaining,102750);assert.equal(r.honor,true);
 r=w.ManualGuerra.calculate(config,{...base,defense:[{points:50000,power:10000}]});
 assert.equal(r.honor,false);assert.equal(r.taken,3750);
 r=w.ManualGuerra.calculate(config,{...base,mode:'duel',attack:[{points:50000,power:85000}],territory:1000});
 assert.equal(r.outcome,'draw');assert.equal(r.honor,null);assert.equal(r.taken,0);
 r=w.ManualGuerra.calculate(config,{...base,mode:'attack',attack:[{points:50000,power:50000},{points:1000,power:1000},{points:2000,power:2000}]});
 assert.equal(r.ap,50450);assert.equal(r.honor,false);assert.equal(r.taken,0);
});

test('Sentinela sinaliza padrões, deduplica alertas, sem mudar resultado ou bloquear ataques',async t=>{
 const db=new PGlite();t.after(()=>db.close());
 await db.exec(`create role anon;create role authenticated;create schema wealth;
 create table wealth.homes(id bigint primary key,code text,owner_id uuid);
 insert into wealth.homes values(1,'A',gen_random_uuid()),(2,'B',gen_random_uuid()),(3,'C',gen_random_uuid()),(4,'D',gen_random_uuid()),(5,'BOT',null);
 create table wealth.military_battles(id uuid primary key default gen_random_uuid(),era int,actor bigint,target bigint,mode text,status text,ended_at timestamptz,result jsonb,recognition jsonb,loot jsonb);
 create table wealth.military_participants(battle_id uuid,home_id bigint);
 create table public.aeterna_security_alerts(kind text,subject text,asc_key text unique,created_at timestamptz,chronicle_code text,reason text,evidence jsonb);
 `);
 await db.exec(read('supabase/migrations/046_sentinela_militar.sql'));
 async function resolve(actor,target,mode,outcome,honorable=true){
   const result=JSON.stringify({outcome,honorable,attack_points:1000,defense_points:500});
   const {rows}=await db.query("insert into wealth.military_battles(era,actor,target,mode,status,ended_at,result,loot) values(1,$1,$2,$3,'resolved','2026-12-19 10:00:00+00',$4,'{}') returning id",[actor,target,mode,result]);
   await db.query("insert into wealth.military_participants values($1,$2),($1,$3)",[rows[0].id,actor,target]);
   await db.query("update wealth.military_battles set recognition='{\"reason\":\"window\"}' where id=$1",[rows[0].id]);
   return rows[0].id;
 }
 const count=async()=>Number((await db.query('select count(*) from aeterna_security_alerts')).rows[0].count);
 await resolve(1,2,'duel','attack');await resolve(1,2,'duel','defense');await resolve(1,2,'duel','attack');assert.equal(await count(),0);
 const last=await resolve(1,2,'duel','defense');assert.equal(await count(),1);
 await db.query("update wealth.military_battles set recognition='{\"reason\":\"recognized\"}' where id=$1",[last]);assert.equal(await count(),1);
 await resolve(1,2,'duel','attack');assert.equal(await count(),1);
 for(let n=0;n<6;n++)await resolve(1,5,'raid','attack',false);
 assert.equal(await count(),1);
 for(let n=0;n<5;n++)await resolve(1,2,'raid','attack',false);
 assert.equal(await count(),1);
 await resolve(1,3,'raid','attack',false);assert.equal(await count(),1);
 await resolve(1,4,'raid','attack',false);assert.equal(await count(),2);
 const {rows}=await db.query("select evidence from aeterna_security_alerts");
 assert.ok(rows.every(r=>r.evidence.review_only&&r.evidence.battles.length>=4));
 assert.equal(Number((await db.query("select count(*) from wealth.military_battles where status<>'resolved'")).rows[0].count),0);
});
