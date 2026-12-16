import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import {JSDOM,VirtualConsole} from 'jsdom';
import checkout from '../api/mp/create-preference.js';
import webhook from '../api/mp/webhook.js';
import admin from '../api/god-auth.js';

const read=path=>readFileSync(path,'utf8');
const html=read('index.html');
const tick=()=>new Promise(resolve=>setTimeout(resolve,30));
const response={status(status){return {json:body=>({status,body})}}};
test('Financeiro desativado, autenticação administrativa no servidor',async t=>{
  const fetch=t.mock.method(global,'fetch',async()=>({ok:true,json:async()=>({app_metadata:{}})}));
  const req={method:'POST',body:{password:'mock',status:'approved'},headers:{authorization:'Bearer mock'}};
  assert.equal((await checkout(req,response)).status,410);
  assert.equal((await webhook(req,response)).body.granted,false);
  assert.equal(fetch.mock.callCount(),0);
  process.env.GOD_MODE_PASSWORD='mock';
  process.env.SUPABASE_URL='https://example.invalid';
  process.env.SUPABASE_ANON_KEY='mock';
  assert.equal((await admin(req,response)).status,403);
  fetch.mock.mockImplementation(async url=>({ok:true,json:async()=>url.pathname.endsWith('pin_ready')?true:{app_metadata:{aeterna_admin:true}}}));
  assert.equal((await admin(req,response)).status,200);
  assert.doesNotMatch(html+read('part21.js')+read('part2-rapture.js'),/\bloja\b|mercado pago|mp_status|R\$|checkout|buyRaptureReset/i);
});

test('Cadastro e verificação de código por e-mail',async t=>{
  let sent,verified;
  const {window:w}=new JSDOM(read('acesso.html'),{url:'https://example.invalid',runScripts:'outside-only'});
  t.after(()=>w.close());
  w.supabase={createClient:()=>({auth:{
    getSession:async()=>({data:{session:verified?{access_token:'mock'}:null}}),
    signInWithOtp:async args=>{sent=args;return {}},
    verifyOtp:async args=>{verified=args;return {}}
  }})};
  w.fetch=async (_,req)=>({ok:true,json:async()=>JSON.parse(req.body).op==='device'?{mode:'email'}:{mode:'create',email:sent.email}});
  w.eval(read('acesso.js'));
  await tick();
  const $=id=>w.document.getElementById(id);
  $('email').value='test@example.invalid';
  $('token').value='123456';
  for(const id of ['login','verify']) await $(id).onsubmit({preventDefault(){},currentTarget:$(id)});
  assert.equal(sent.options.shouldCreateUser,true);
  assert.equal(verified.email,sent.email);
  assert.equal(verified.token,'123456');
  assert.equal($('login').hidden,true);
  assert.equal($('verify').hidden,true);
  assert.equal($('unlock').hidden,false);
  assert.equal($('confirmation').required,true);
  $('pin').value='001234';
  $('confirmation').value='123456';
  await $('unlock').onsubmit({preventDefault(){}});
  assert.match($('status').textContent,/não coincidem/);
});

async function game(t,client){
  const errors=[];
  const virtualConsole=new VirtualConsole().on('jsdomError',e=>errors.push(e));
  const source=html.replace(/<script src="\.\/(.*?)"><\/script>/g,(_,path)=>'<script>'+read(path)+'</script>');
  const {window:w}=new JSDOM(source,{url:'https://example.invalid/?mp_status=approved&item_id=shield_1d',
    runScripts:'dangerously',virtualConsole,beforeParse(w){
      w.supabase={createClient:()=>client};
      w.sessionStorage.setItem('aeterna_admin_unlocked_v1','1');
      w.confirm=()=>true;
      w.HTMLElement.prototype.scrollIntoView=()=>{};
    }});
  t.after(()=>w.close());
  for(let attempt=0;attempt<150 && w.document.getElementById("ascAuthGate") && !errors.length;attempt++)await tick();
  assert.deepEqual(errors,[]);
  assert.equal(w.eval('adminUnlocked'),false);
  return w;
}

test('Jogo, banco local, isolamento, versões, falhas e Sentinela',async t=>{
  const db=new PGlite();
  t.after(()=>db.close());
  await db.exec(`
    create role anon; create role authenticated; create schema auth;
    create function auth.uid() returns uuid language sql as $$select current_setting('mock.uid')::uuid$$;
    create function auth.jwt() returns jsonb language sql as $$select current_setting('mock.jwt')::jsonb$$;
    grant usage on schema auth to authenticated;
    create table chronicles(owner_id uuid,chronicle_code text,player_name text,creature_id text,style text,
      real_day int,years int,steps int,raids_won int,defenses_won int,rares_completed int,last_seen timestamptz,dados_json jsonb);
    alter table chronicles add created_at timestamptz default now(),add is_eternal boolean default false,add is_divo boolean default false;
    create schema aeterna_private; create table aeterna_private.unlocked(owner_id uuid,game_seen_at timestamptz);
    create function pin_ready() returns boolean language sql as $$select true$$;
    create view aeterna_public_profiles as select chronicle_code,player_name from chronicles where owner_id is not null;
    create table mp_payments(payment_id text);
    create table reino_logs(actor_code text,actor_name text,target_code text,target_name text,action_type text,steps_delta int,message text);
    create policy legacy on chronicles using(true);
    create policy legacy on reino_logs using(true);
  `);
  for(const file of ['001_gratuito','002_sentinela','007_reino'])await db.exec(read('supabase/migrations/'+file+'.sql'));
  await db.exec(`alter function public.save_chronicle(jsonb,timestamptz) set schema aeterna_private;
    create function public.save_chronicle(jsonb,timestamptz) returns jsonb language sql as $$select '{}'::jsonb$$;`);
  for(const file of ['008_mundo','009_conflitos','010_equilibrio','012_cargas','013_pulso','014_desafios'])await db.exec(read('supabase/migrations/'+file+'.sql'));
  await db.exec("update aeterna_private.world set origin=((now() at time zone 'UTC'-interval '10 hours')::date)::timestamp at time zone 'UTC'");
  const owner='11111111-1111-1111-1111-111111111111';
  const user=id=>db.exec(`set role authenticated;set mock.uid='${id}';set mock.jwt='{}'`);
  await user(owner);
  const rows=async sql=>(await db.query(sql)).rows;
  const save=async(snapshot,expected=null)=>(await db.query('select save_world($1,$2,1) as result',[JSON.stringify(snapshot),expected])).rows[0].result;
  let offline=false,signouts=0;
  const client={
    auth:{getUser:async()=>({data:{user:{id:owner}}}),signOut:async()=>{signouts++;return {}}},
    from(){return {select(){return this},eq(){return this},order(){return this},range(){return {data:[]}},limit(){return {data:[]}},
      async maybeSingle(){return {data:(await rows('select *,last_seen::text as last_seen from chronicles'))[0]}}}},
    async rpc(name,{snapshot,expected}={}){
      if(name==='world_clock')return {data:{era:1,day:1,ms:Date.now()}};
      if(['world_profiles','kingdom_profiles','world_history'].includes(name))return {data:[]};
      if(name==='conflict_book')return {data:{}};
      if(name==='pin_ready')return {data:true};
      if(name==='game_heartbeat')return {data:null};
      assert.equal(name,'save_world');
      if(offline)return {error:{message:'offline'}};
      try{return {data:await save(snapshot,expected)}}catch(error){return {error}}
    }
  };
  const w=await game(t,client);
  assert.equal(w.eval('ascReady'),true);
  w.document.getElementById('entryNameInput').value='Amanhecer';
  await w.confirmCharacterCreation();
  assert.equal(w.eval('state.steps'),120,w.document.getElementById('toast').textContent);
  w.enterAeternaFromRavena();
  await w.eval('ascCloudQueue');
  assert.equal(w.eval('state.shieldDays'),0);
  assert.equal(w.eval('getProgressInfo().isInfancy'),true);
  assert.equal(w.eval('state.realDay=5;getProgressInfo().isInfancy'),true);
  assert.equal(w.eval('state.realDay=6;getProgressInfo().isInfancy'),false);
  w.eval('state.realDay=1;state.steps+=20');
  w.applyChestItem('init_gala');
  assert.equal(w.eval('state.galaSkinEquipped'),true);
  assert.equal(await w.pushChronicleToCloud(),true);
  const other=await game(t,client);
  assert.equal(other.eval('state.steps'),140);
  assert.equal(other.eval('state.galaSkinEquipped'),true);
  offline=true;
  w.eval('state.steps+=15');
  await w.document.getElementById('playerLogoutBtn').onclick();
  assert.equal(signouts,0);
  assert.ok(w.eval('pendingRetry()'));
  offline=false;
  assert.equal(await w.pushChronicleToCloud(),true);
  assert.equal(await other.pushChronicleToCloud(),undefined);
  assert.ok(other.eval('ascCloudConflicts.has(state.chronicleCode)'));
  const [{dados_json:s,last_seen:v}]=await rows('select dados_json,last_seen::text last_seen from chronicles');
  assert.equal(s.steps,155);
  assert.deepEqual(await rows('select milestone from recent_realm_events()'),[{milestone:'entrada'}]);
  await assert.rejects(db.exec('update chronicles set steps=0'));
  await assert.rejects(db.exec('select * from mp_payments'));
  await assert.rejects(db.exec("insert into reino_logs values('ADMIN','A','ALL','Global','admin_broadcast',0,'x')"));
  for(const delta of [{expeditionCharges:6},{part1Version:3},{owner_id:owner},{steps:'12'},{shieldDays:1},{bonusGameDays:45},{raidsWon:1},{alliance:{members:[]}},
    {chestItems:[{id:'x',type:'potion_45d'}]},{chestItems:[{id:'x',type:'rapture_reset'}]},{dailyAnswers:{a:'x'.repeat(524288)}}])
    await assert.rejects(save({...s,...delta},v));
  await user('22222222-2222-2222-2222-222222222222');
  assert.equal((await rows('select * from chronicles')).length,0);
  await assert.rejects(save(s,v));
  await assert.rejects(save({...s,steps:0}));
  await user(owner);
  await db.exec('reset role;select asc_scan()');
  assert.deepEqual(await rows('select * from aeterna_security_alerts'),[]);
  await user(owner);
  const rune={id:'runa_Fortuna',instanceId:'r1',type:'Fortuna',rarity:1};
  await assert.rejects(save({...s,expeditionsTotal:1,runeInventory:[rune]},v));
  const active={id:'exp-1',day:1,rounds:[{},{},{}]};
  await assert.rejects(save({...s,expeditionCharges:4,expeditionChargeRegenAt:Date.now()+420000,expeditionActive:active},v));
  const a=await save({...s,expeditionCharges:4,expeditionChargeRegenAt:Date.now()+600000,expeditionActive:active},v);
  const next=await save({...s,expeditionsTotal:1,expeditionsToday:1,expeditionCharges:4,expeditionChargeRegenAt:Date.now()+600000,expeditionHistory:[active],runeInventory:[rune]},a.last_seen);
  await assert.rejects(save(s,v));
  await db.exec('reset role;select asc_scan()');
  assert.deepEqual(await rows('select * from aeterna_security_alerts'),[]);
  await user(owner);
  const forged={...s,steps:99999,realDay:30,expeditionsTotal:400,runeInventory:Array(15).fill(rune)};
  await assert.rejects(save(forged,next.last_seen));
  // Simular alteração fora da RPC para exercitar o scanner mesmo após o bloqueio da gravação.
  await db.exec('reset role');
  await db.query('update chronicles set real_day=30,steps=99999,dados_json=$1',[JSON.stringify(forged)]);
  await user(owner);
  await assert.rejects(db.exec('select asc_scan()'));
  await db.exec('reset role;select asc_scan();select asc_scan()');
  await user(owner);
  assert.deepEqual(await rows('select * from aeterna_security_alerts'),[]);
  await db.exec(`set mock.jwt='{"app_metadata":{"aeterna_admin":true}}'`);
  const alerts=await rows('select * from aeterna_security_alerts');
  assert.equal(alerts.length,4);
  assert.ok(alerts.every(a=>a.evidence && a.created_at && a.reason && a.chronicle_code===s.chronicleCode));
  assert.equal((await rows('select steps from chronicles'))[0].steps,99999);
  await db.exec(`reset role;
    update chronicles set raids_won=1,dados_json=jsonb_set(dados_json,'{chestItems}','[{"id":"future","type":"unknown"}]');
    select asc_scan();select asc_scan()`);
  const reasons=(await rows('select reason from aeterna_security_alerts')).map(x=>x.reason);
  assert.ok(reasons.includes('Vitórias sem conflito') && reasons.includes('Itens'));
  assert.equal(reasons.length,6);
});
