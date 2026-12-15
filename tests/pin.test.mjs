import test from 'node:test';
import assert from 'node:assert/strict';
import {PGlite} from '@electric-sql/pglite';
import {readFileSync} from 'node:fs';
import handler from '../api/pin.js';

test('PIN com Auth simulado e RPC real em PostgreSQL isolado',async t=>{
  const db=new PGlite();
  t.after(()=>db.close());
  const uid='11111111-1111-1111-1111-111111111111';
  const email='test@example.invalid';
  const sid=n=>'22222222-2222-2222-2222-'+String(n).padStart(12,'0');
  const jwt=(n,method='otp')=>'mock.'+Buffer.from(JSON.stringify({sub:uid,session_id:sid(n),amr:[{method}]})).toString('base64url')+'.mock';
  await db.exec(`
    create role anon;create role authenticated;create role service_role;
    create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,deleted_at timestamptz,banned_until timestamptz);
    create table auth.sessions(id uuid primary key,user_id uuid,created_at timestamptz default now());
    insert into auth.users values('${uid}','${email}',now());
    create function auth.uid() returns uuid language sql as $$select '${uid}'::uuid$$;
    create function auth.jwt() returns jsonb language sql as $$select jsonb_build_object('session_id',current_setting('mock.sid'))$$;
    create table chronicles(steps int);insert into chronicles values(1234);
    grant select on chronicles to authenticated;
    alter table chronicles enable row level security;
    create policy owner_test on chronicles for select using(true);
    create table reino_logs(n int);create table aeterna_security_alerts(n int);
    create function public.save_chronicle(snapshot jsonb,expected timestamptz) returns jsonb language sql as $$select snapshot$$;
  `);
  await db.exec(readFileSync('supabase/migrations/004_pin.sql','utf8'));
  const session=n=>db.exec(`insert into auth.sessions values('${sid(n)}','${uid}');`);
  const player=n=>db.exec(`set role authenticated; set mock.sid='${sid(n)}'`);
  const rows=async query=>(await db.query(query)).rows;
  const save="select save_chronicle('{}',null)";
  await session(9);
  await db.exec(readFileSync('supabase/migrations/005_pin_gate.sql','utf8'));
  await player(9);
  assert.equal((await rows('select pin_ready() ready'))[0].ready,false);
  assert.deepEqual((await rows(save))[0].save_chronicle,{});
  await db.exec('reset role');
  await session(1);await player(1);
  assert.deepEqual(await rows('select * from chronicles'),[]);
  await assert.rejects(rows(save));
  await assert.rejects(rows("select pin_access('status','x')"));
  await db.exec('reset role');
  Object.assign(process.env,{SUPABASE_URL:'https://example.invalid',SUPABASE_SERVICE_ROLE_KEY:'secret',SUPABASE_ANON_KEY:'anon',PIN_PEPPER:'x'.repeat(32)});
  const issued=[];
  t.mock.method(global,'fetch',async(url,request)=>{
    const args=JSON.parse(request.body||'{}');
    const ok=data=>({ok:true,json:async()=>data});
    switch(url.pathname){
      case '/auth/v1/user':return ok({id:uid,email,email_confirmed_at:'today'});
      case '/rest/v1/rpc/pin_access':{
        assert.equal(request.headers.apikey,'secret');
        assert.ok(!('pin' in args));
        const {op,device,account,session_key,proof,nonce}=args;
        const result=await db.query('select public.pin_access($1,$2,$3,$4,$5,$6) as info',
          [op,device,account??null,session_key??null,proof??null,nonce??null]);
        return ok(result.rows[0].info);
      }
      case '/auth/v1/admin/generate_link':
        assert.equal(args.email,email);issued.push(email);
        return ok({hashed_token:'hash',id:uid});
      case '/auth/v1/verify':
        assert.equal(args.token_hash,'hash');
        await session(2);
        return ok({user:{id:uid},access_token:jwt(2),refresh_token:'mock'});
      default:throw Error('unexpected');
    }
  });
  async function call(op,pin,token,cookie,origin='https://example.invalid'){
    let setCookie;
    const req={method:'POST',headers:{host:'example.invalid',origin,'content-type':'application/json',authorization:token&&'Bearer '+token},
      cookies:{'__Host-aeterna-device':cookie},body:{op,pin}};
    const res={setHeader(k,v){if(k==='Set-Cookie')setCookie=v},status(code){return {json:body=>({...body,code,setCookie})}}};
    return handler(req,res);
  }
  const code='001234';
  assert.equal((await call('create',code,jwt(1),'','https://other.invalid')).code,403);
  assert.equal((await call('create','12345',jwt(1))).code,400);
  assert.equal((await call('create',code,jwt(1,'password'))).mode,'email');
  assert.equal((await call('status',null,jwt(1))).mode,'create');
  const created=await call('create',code,jwt(1));
  assert.equal(created.mode,'ready');
  assert.match(created.setCookie,/HttpOnly; Secure; SameSite=Strict/);
  const cookie=created.setCookie.split(';')[0].split('=')[1];
  assert.equal((await call('reset',code,jwt(1))).mode,'email');
  await player(9);await assert.rejects(rows(save));
  await player(1);
  assert.equal((await rows('select * from chronicles'))[0].steps,1234);
  assert.deepEqual((await rows(save))[0].save_chronicle,{});
  await db.exec('reset role');
  assert.equal((await call('check',code)).mode,'email');
  for(let i=0;i<5;i++)assert.equal((await call('check','654321',null,cookie)).mode,i===4?'blocked':'wrong');
  assert.equal((await call('check',code,null,cookie)).mode,'blocked');
  assert.equal(issued.length,0);
  await db.exec("update aeterna_private.pins set blocked_until=now()-interval '1 second'");
  const unlocked=await call('check',code,null,cookie);
  assert.equal(unlocked.session.access_token,jwt(2));
  assert.equal((await call('reset','222222',jwt(2))).mode,'email');
  await session(3);
  assert.equal((await call('status',null,jwt(3))).mode,'confirm');
  assert.equal((await call('confirm',code,jwt(3))).mode,'ready');
  await session(4);
  assert.equal((await call('reset','222222',jwt(4))).mode,'ready');
  assert.equal((await call('device',null,null,cookie)).mode,'email');
  await player(2);await assert.rejects(rows(save));
  await player(4);assert.equal((await rows('select * from chronicles'))[0].steps,1234);

  await db.exec(`reset role;
    alter table auth.users add created_at timestamptz default now();
    insert into auth.users(id,email_confirmed_at) values ('${sid(7)}',now()),('${sid(8)}',null);
    alter table chronicles add owner_id uuid default '${uid}',add player_name text,
      add chronicle_code text default 'AET-TEST',add creature_id text,add real_day int;
    create function asc_admin() returns boolean language sql as $$select current_setting('mock.admin')::boolean$$;
    set mock.admin='false'`);
  await db.exec(readFileSync('supabase/migrations/006_player_presence.sql','utf8'));
  const roster=async()=> (await rows('select admin_players() result'))[0].result.players;
  await player(4);
  await rows('select game_heartbeat()');
  await assert.rejects(roster(),{code:'42501'});
  await db.exec("set mock.admin='true'");
  await player(2);
  await assert.rejects(roster(),{code:'42501'});
  await player(4);
  const people=await roster();
  assert.equal(people.length,2);
  assert.equal(people[0].online,true);
  assert.equal(people[0].steps,1234);
  assert.equal(people[1].chronicle_code,null);
  await db.exec("reset role; update aeterna_private.unlocked set game_seen_at=now()-interval '91 seconds'");
  await player(4);
  assert.equal((await roster()).some(p=>p.online),false);
});
