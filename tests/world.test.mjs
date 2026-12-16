import test from 'node:test';
import assert from 'node:assert/strict';
import {PGlite} from '@electric-sql/pglite';
import {readFileSync} from 'node:fs';

test('Calendário, consentimento, ataques, viradas e acervo sem login',async t=>{
 const db=new PGlite();
 t.after(()=>db.close());
 const exec=s=>db.exec(s);
 const rows=async s=>(await db.query(s)).rows;
 const val=async s=>Object.values((await rows('select '+s))[0])[0];
 const uid=i=>'aaaaaaaa-1111-1111-1111-11111111111'+i;
 const login=i=>exec("set role authenticated;set mock.uid='"+uid(i)+"'");
 const migrate=f=>exec(readFileSync('supabase/migrations/'+f+'.sql','utf8'));
 await exec(`create role authenticated;create role anon;create schema auth; create schema aeterna_private; create table aeterna_private.unlocked(owner_id uuid,game_seen_at timestamptz);
 create function auth.uid() returns uuid language sql as $$select current_setting('mock.uid')::uuid$$;
 create function auth.jwt() returns jsonb language sql as $$select '{}'::jsonb$$;
 create function pin_ready() returns boolean language sql as $$select current_setting('mock.pin')::boolean$$;
 set mock.pin='true';
 create table chronicles(owner_id uuid,chronicle_code text,player_name text,creature_id text,style text,
 real_day int,years int,steps int,raids_won int,defenses_won int,rares_completed int,last_seen timestamptz,dados_json jsonb,
 created_at timestamptz default now(),is_eternal boolean default false,is_divo boolean default false);
 create table mp_payments(payment_id text);
 create table reino_logs(actor_code text,actor_name text,target_code text,target_name text,action_type text,steps_delta int,message text);
 create view aeterna_public_profiles as select chronicle_code,player_name from chronicles where owner_id is not null;`);
 for(const f of ['001_gratuito','002_sentinela','007_reino'])await migrate(f);
 await exec(`alter function public.save_chronicle(jsonb,timestamptz) set schema aeterna_private;
 create function public.save_chronicle(jsonb,timestamptz) returns jsonb language sql as $$select '{}'::jsonb$$;
 insert into chronicles(owner_id,chronicle_code,real_day,steps,raids_won,defenses_won,last_seen,dados_json)
 values('${uid(1)}','AET-AAA1',2,500,0,0,now(),'{"p22":{"traits":{"coragem":2,"email":3}}}');`);
 for(const f of ['008_mundo','009_conflitos','010_equilibrio','012_cargas','013_pulso','014_desafios'])await migrate(f);
 for(const [n,e,d] of [[1,1,1],[62,1,62],[63,2,1],[125,3,1],[62001,1001,1]]){
   assert.deepEqual(await rows("select * from aeterna_private.calendar_at('2026-12-13 10:00Z'::timestamptz+interval '"+(n-1)+" days')"),[{era:e,day:d}]);
 }
 const shift=n=>exec("reset role; update aeterna_private.world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-"+(n-1)+")::timestamp at time zone 'UTC'");
 await shift(6);
 await exec(`insert into chronicles(owner_id,chronicle_code,real_day,steps,raids_won,defenses_won,last_seen,dados_json)
 select ('aaaaaaaa-1111-1111-1111-11111111111'||i)::uuid,'AET-AAA'||i,6,500,0,0,now()-interval '1 hour','{}' from generate_series(2,5)i;
 update chronicles set real_day=6;
 insert into aeterna_private.unlocked select owner_id,now() from chronicles;`);
 await login(1);
 const traits="traits from world_profiles() where code='AET-AAA1'";
 assert.equal(await val(traits),null);
 await exec("select share_traits('AET-AAA1',true)");
 assert.deepEqual(await val(traits),{coragem:2});
 await exec("select share_traits('AET-AAA1',false)");
 assert.equal(await val(traits),null);
 const raid=(i,b=3,team=false)=>"realm_raid('AET-AAA"+i+"','AET-AAA"+b+"',"+team+",gen_random_uuid(),(select last_seen from chronicles where chronicle_code='AET-AAA"+i+"'))";
 await assert.rejects(val(raid(1)),/protected/);
 await login(2);
 await assert.rejects(val(raid(2,1)),/protected/);
 await assert.rejects(val(raid(2,3,true)),/team required/);
 await exec("select realm_partner('AET-AAA2','AET-AAA4',true)");
 await login(4);
 await exec("select realm_partner('AET-AAA4','AET-AAA2',true)");
 await assert.rejects(val(raid(4,2)),/ally/);
 await login(2);
 await val(raid(2,3,true));
 assert.equal((await val('conflict_book()')).sent,1);
 await login(4);
 await assert.rejects(val(raid(4)),/protected/);
 await login(3);
 assert.equal((await val('conflict_book()')).received,1);
 await exec('reset role');
 assert.equal(await val("protected_until-resolved=interval '30 minutes' from aeterna_private.conflicts"),true);
 assert.equal(await val('sum(steps)::int from chronicles'),2500);
 await exec(`update chronicles set dados_json=dados_json||jsonb_build_object('shieldExpiresAt',floor(extract(epoch from now()+interval '2 hours')*1000)) where chronicle_code='AET-AAA5'`);
 await login(2);
 await assert.rejects(val(raid(2,5)),/protected/);
 await shift(60);await login(2);
 await assert.rejects(val(raid(2)),/protected/);
 await exec(`reset role;update chronicles set dados_json='{"steps":19500,"raidsWon":40,"expeditionsTotal":280,"completedRare":[1,2,3,4],"unlockedTitles":["a"],"raptureCompletedDays":[1,2]}' where chronicle_code='AET-AAA1'`);
 assert.equal(await val("aeterna_private.qualified(dados_json) from chronicles where chronicle_code='AET-AAA1'"),false);
 await exec(`update chronicles set dados_json=dados_json||'{"raptureCompletedDays":[1,2,3]}' where chronicle_code='AET-AAA1'`);
 await shift(62);await exec('select aeterna_private.roll_world()');
 assert.equal(await val('count(*)::int from aeterna_private.era_end'),0);
 await shift(63);await exec('select aeterna_private.roll_world();select aeterna_private.roll_world()');
 assert.equal(await val('count(*)::int from aeterna_private.finalists'),5);
 assert.equal(await val('count(*)::int from aeterna_private.finalists where divo'),1);
 assert.equal(await val('count(*)::int from chronicles where owner_id is not null'),0);
 await shift(187);await exec('select aeterna_private.roll_world();select aeterna_private.roll_world()');
 assert.equal(await val('count(*)::int from aeterna_private.era_end'),3);
 await login(1);
 assert.equal((await val('world_history()')).filter(x=>x.mine).length,1);
 await exec("set mock.pin='false'");
 await assert.rejects(val('conflict_book()'),{code:'42501'});
});
