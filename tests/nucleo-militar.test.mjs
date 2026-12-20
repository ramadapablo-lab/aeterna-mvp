import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM} from 'jsdom';
const read=p=>readFileSync(p,'utf8');
test('Motor de pontos: atributos, estilos, honra 55%, reforços, contrapesos, empates, privacidade',async t=>{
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
 const scalar=async (sql,args=[])=>Object.values((await db.query('select '+sql,args)).rows[0])[0];
 const profile=async (style,gear={},runes={},home=1)=>scalar("wealth.military_components($1,15,$2::jsonb,$3::jsonb,$4,'{}',0)",[style,JSON.stringify(runes),JSON.stringify(gear),home]);
 const outcome=async (mode,a,b)=>scalar("wealth.military_result($1,$2::jsonb,$3::jsonb)",[mode,JSON.stringify(a),JSON.stringify(b)]);
 const s=await profile('Sombra'),b=await profile('Bastião'),n=await profile('Sentinela'),m=await profile('Arcanista');
 assert.equal(Number(s.attack),888);assert.equal(Number(s.defense),798);
 assert.equal(Number(b.defense),888);assert.equal(Number(b.attack),798);
 assert.equal(Number(n.territorial),140);
 assert.equal(m.attributes.magic,133);assert.equal(m.attributes.strength,0);assert.equal(m.attack,s.attack);
 assert.equal((await outcome('attack',[s],[b])).outcome,'defense');
 assert.equal((await outcome('duel',[s],[b])).outcome,'draw');
 assert.equal((await outcome('duel',[s],[n])).outcome,'attack');
 assert.equal((await outcome('raid',[s],[n])).outcome,'defense');
 const gang=await outcome('attack',[s,s,s],[b]);
 assert.equal(Number(gang.attack_points),888+133+133);assert.equal(gang.honor_numbers_ok,false);
 assert.equal(gang.honorable,false);
 const support=await outcome('raid',[s,s],[b,n]);
 assert.equal(Number(support.defense_team.territorial),100);
 assert.equal(Number(support.defense_team.personal),888+119);
 const duel=await outcome('alliance_duel',[s,s,s],[b]);
 assert.equal(Number(duel.attack_points),2664);assert.equal(duel.honorable,null);
 const pwr=(p,power)=>({...p,power});
 assert.equal((await outcome('attack',[pwr(s,1000)],[pwr(b,550)])).honorable,true);
 assert.equal((await outcome('attack',[pwr(s,1000)],[pwr(b,549)])).honorable,false);
 const match=await profile('Bastião',{counters:{Sombra:100}});
 assert.equal(Number((await outcome('attack',[s],[match])).attack_counter_loss),100);
 assert.equal(Number((await outcome('attack',[m],[match])).attack_counter_loss),0);
 const cap=await profile('Bastião',{counters:{Sombra:99999}});
 assert.equal(Number((await outcome('attack',[s],[cap])).attack_points),0);
 await assert.rejects(outcome('attack',[{...s,code:'X'}],[{...b,code:'X'}]),/Participante repetido/);
 // Real data: two equipped rune IDs maximum, ignore untrusted rank and raw attributes.
 await db.exec(`update chronicles set dados_json='{"power":9999999,"attributes":{"strength":999999},"unlockedTitles":["fake"],"runeInventory":[{"id":"runa_Fúria","instanceId":"x","type":"Fúria","rarity":0},{"id":"runa_Divindade","instanceId":"y","type":"Divindade","rarity":1},{"id":"runa_Fúria","instanceId":"z","type":"Fúria","rarity":5}],"equippedRunes":["x","x","y","z"]}' where chronicle_code='H1';
 select wealth.put(1,'attack_1',1);select wealth.put(1,'speed_1',1);select wealth.place(1,'attack_1','attack');select wealth.place(1,'speed_1','speed');
 update wealth.homes set forts=array[2,0,0,4],armed=array[1,4] where id=1;
 `);
 const self=await scalar('public.military_self()');
 assert.equal(self.war_enabled,false);assert.equal(self.profile.code,'H1');
 assert.equal(Number(self.profile.attack),1023);assert.equal(Number(self.profile.defense),878);
 assert.equal(Number(self.profile.territorial),150);assert.equal(self.profile.runes.length,2);
 assert.equal(Number(self.profile.permanent_attack),888);
 assert.equal(Number(self.profile.permanent_defense),798);
 assert.equal((await scalar('wealth.military_snapshot(3)')).style,'Sentinela');
 assert.equal(await scalar("has_function_privilege('anon','public.military_self()','EXECUTE')"),false);
 assert.equal(await scalar("has_function_privilege('authenticated','wealth.military_snapshot(bigint)','EXECUTE')"),false);
 assert.equal(await scalar("has_function_privilege('authenticated','wealth.military_result(text,jsonb,jsonb)','EXECUTE')"),false);
 await db.exec("set mock.uid='00000000-0000-0000-0000-000000000002'");
 assert.equal((await scalar('public.military_self()')).profile.code,'H2');
});
test('Domínio Militar só consulta o próprio perfil e mostra memória de cálculo',async t=>{
 const {window:w}=new JSDOM('<div id="privateMilitaryPower" hidden></div><div id="militaryPanel"></div>',{runScripts:'outside-only'});t.after(()=>w.close());
 w.ascReady=true;w.Vigilia={stop:()=>false};let calls=0;
 w.sbClient={rpc:async(...args)=>{calls++;if(args[0]==='military_status')return {data:[]};assert.deepEqual(args,['military_self']);return{data:{
  profile:{style:'Sombra',attack:888,defense:798,territorial:100,power:843,attributes:{strength:133,magic:0,speed:133,armor:133},
   attack_detail:{base:798,style:90,gear:0,runes:0,legacy:0},defense_detail:{},territorial_detail:{natural:100},runes:[],counters:{}},
  rules:JSON.parse(read('supabase/migrations/037_nucleo_militar_pontos.sql').match(/select '({[\s\S]+?})'::jsonb/)[1]),war_enabled:false
 }};}};
 w.eval(read('manual-guerra.js'));w.eval(read('militar.js'));w.Militar.tab('militar');await new Promise(r=>setTimeout(r,10));
 assert.equal(calls,2);assert.match(w.document.querySelector('#privateMilitaryPower').textContent,/888 pts/);assert.match(w.document.querySelector('#privateMilitaryPower').textContent,/privada/);assert.equal(w.document.querySelector('[data-military-section=regulamento]').hidden,true);w.document.querySelector('[data-military-tab=regulamento]').click();assert.equal(w.document.querySelector('[data-military-section=regulamento]').hidden,false);assert.match(w.document.querySelector('[data-military-section=regulamento]').textContent,/3 × Força/);
 assert.match(w.document.body.textContent,/Combates ainda indisponíveis/);
});
