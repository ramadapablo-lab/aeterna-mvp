-- Exclusivamente para um cluster descartável com pg_cron.
\set ON_ERROR_STOP on
create role anon; create role authenticated; create role service_role;
create schema auth;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,created_at timestamptz default now(),deleted_at timestamptz,banned_until timestamptz);
create table auth.sessions(id uuid primary key,user_id uuid,created_at timestamptz default now());
create function auth.uid() returns uuid language sql as $$select nullif(current_setting('mock.uid',true),'')::uuid$$;
create function auth.jwt() returns jsonb language sql as $$select jsonb_build_object('session_id',auth.uid())$$;
grant usage on schema auth to authenticated;
create table chronicles(owner_id uuid,chronicle_code text,player_name text,creature_id text,style text,
 real_day int,years int,steps int,raids_won int,defenses_won int,rares_completed int,last_seen timestamptz,dados_json jsonb,
 created_at timestamptz default now(),is_eternal boolean default false,is_divo boolean default false);
create table mp_payments(payment_id text);
create table reino_logs(actor_code text,actor_name text,target_code text,target_name text,action_type text,steps_delta int,message text);
create view aeterna_public_profiles as select chronicle_code,player_name from chronicles where owner_id is not null;
\ir ../supabase/migrations/001_gratuito.sql
\ir ../supabase/migrations/002_sentinela.sql
\ir ../supabase/migrations/003_agenda.sql
\ir ../supabase/migrations/004_pin.sql
\ir ../supabase/migrations/005_pin_gate.sql
\ir ../supabase/migrations/006_player_presence.sql
\ir ../supabase/migrations/007_reino.sql
\ir ../supabase/migrations/008_mundo.sql
\ir ../supabase/migrations/009_conflitos.sql
\ir ../supabase/migrations/010_equilibrio.sql
\ir ../supabase/migrations/011_cron.sql
insert into auth.users(id,email_confirmed_at) select ('aaaaaaaa-1111-1111-1111-11111111111'||i)::uuid,now() from generate_series(1,3)i;
insert into auth.sessions select id,id from auth.users;
insert into aeterna_private.pins(owner_id,verifier) select id,'dummy' from auth.users;
insert into aeterna_private.unlocked select id,id,now() from auth.users;
insert into chronicles(owner_id,chronicle_code,real_day,steps,raids_won,defenses_won,last_seen,dados_json)
 select id,'AET-AAA'||right(id::text,1),6,500,0,0,now()-interval '1 hour','{}' from auth.users;
update aeterna_private.world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-5)::timestamp at time zone 'UTC';
\ir ../supabase/migrations/012_cargas.sql
\ir ../supabase/migrations/013_pulso.sql
\ir ../supabase/migrations/014_desafios.sql
