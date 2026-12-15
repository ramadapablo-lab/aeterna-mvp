import test from 'node:test';
import assert from 'node:assert/strict';
import {PGlite} from '@electric-sql/pglite';
import {readFileSync} from 'node:fs';

test('Reino privado, transições, conquistas e entradas sem duplicação',async t=>{
  const db=new PGlite();
  t.after(()=>db.close());
  await db.exec(`
    create role anon; create role authenticated; create schema aeterna_private;
    create function pin_ready() returns boolean language sql as $$select current_setting('mock.pin')::boolean$$;
    create table chronicles(chronicle_code text unique,owner_id int,player_name text,
      created_at timestamptz default now(),real_day int default 1,years int default 0,
      steps int default 0,raids_won int default 0,rares_completed int default 0,
      is_eternal boolean default false,is_divo boolean default false,dados_json jsonb default '{}');
    create view aeterna_public_profiles as select chronicle_code,player_name from chronicles where owner_id is not null;
    insert into chronicles(chronicle_code,owner_id,player_name,real_day) values('A',1,'Teste',11),('B',null,'Privado',1);
  `);
  await db.exec(readFileSync('supabase/migrations/007_reino.sql','utf8'));
  const events=async()=> (await db.query('select * from recent_realm_events()')).rows;
  await db.exec("set role anon");
  await assert.rejects(events(),{code:'42501'});
  await db.exec("set role authenticated; set mock.pin='false'");
  assert.deepEqual(await events(),[]);
  await db.exec("set mock.pin='true'");
  assert.equal((await events()).length,1);
  await assert.rejects(db.exec("insert into aeterna_private.realm_events values('A','divo',now())"),{code:'42501'});
  await db.exec(`reset role;
    update chronicles set real_day=12 where chronicle_code='A';
    insert into chronicles(chronicle_code,owner_id,player_name) values('C',3,'Nova');
    update chronicles set real_day=11 where chronicle_code='C';
    update chronicles set real_day=26,rares_completed=1 where chronicle_code='C';
    update chronicles set real_day=41 where chronicle_code='C';
    update chronicles set real_day=56 where chronicle_code='C';
    update chronicles set real_day=63,dados_json='{"raptureDay":8}' where chronicle_code='C';
    update chronicles set is_divo=true where chronicle_code='C';
    update chronicles set steps=steps+1;
    set role authenticated;`);
  assert.deepEqual((await events()).map(e=>e.milestone).sort(),
    ['entrada','entrada','juventude','maioridade','limiar','arrebatamento','eterno','divo','rara-1'].sort());
  await db.exec("reset role; delete from chronicles where chronicle_code='C'");
  assert.equal((await events()).length,1);
});
