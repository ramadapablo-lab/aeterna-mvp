// PostgreSQL WASM local descartável. Auth simulado e catálogo cron sem worker.
import {PGlite} from '@electric-sql/pglite';
import {readFileSync,readdirSync} from 'node:fs';
export async function fullLab(t,before031,before066,through=999){
 const db=new PGlite();t.after(()=>db.close());
 const bootstrap=readFileSync('tests/cluster.sql','utf8').split('\\ir')[0].replace(/^\\set[^\n]*\n/m,'');
 await db.exec(bootstrap);
 await db.exec("create or replace function auth.jwt() returns jsonb language sql as $$ select jsonb_build_object('session_id',auth.uid())||coalesce(nullif(current_setting('mock.jwt',true),'')::jsonb,'{}') $$;");
 await db.exec("alter table chronicles add column id uuid default gen_random_uuid() primary key; alter table reino_logs add column id uuid default gen_random_uuid() primary key,add column created_at timestamptz default now();");
 await db.exec(`create schema cron;
 create table cron.job(jobid bigint generated always as identity primary key,jobname text unique,schedule text,command text,active boolean default true);
 create function cron.schedule(jobname text,schedule text,command text) returns bigint language sql as $$insert into cron.job(jobname,schedule,command) values($1,$2,$3) returning jobid$$;
 create function cron.alter_job(job_id bigint,schedule text default null,command text default null) returns void language sql as $$update cron.job set schedule=coalesce($2,cron.job.schedule),command=coalesce($3,cron.job.command) where jobid=$1$$;`);
 for(const file of readdirSync('supabase/migrations').filter(x=>x.endsWith('.sql')&&Number(x.slice(0,3))<=through).sort()){
   // Origem relativa controlada só para a guarda histórica de 030.
   if(file.startsWith('030_'))await db.exec("update aeterna_private.world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-6)::timestamp at time zone 'UTC'");
   if(file.startsWith('031_')&&before031)await before031(db);
   if(file.startsWith('066_')&&before066)await before066(db);
   try{await db.exec(readFileSync('supabase/migrations/'+file,'utf8'));}
   catch(e){throw new Error('Migração '+file+': '+e.message+' ('+(e.position||'')+')');}
 }
 return db;
}
