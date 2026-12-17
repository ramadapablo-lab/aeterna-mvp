-- Aplicar uma vez após 015. A primeira abertura é explícita.
begin;
create table aeterna_private.vigil (
 singleton boolean primary key default true check(singleton),
 mode text not null default 'maintenance' check(mode in ('live','prepare','maintenance')),
 minimum integer not null default 1 check(minimum>0),
 maximum integer not null default 1 check(maximum>=minimum),
 revision bigint not null default 1
);
alter table aeterna_private.vigil enable row level security;
revoke all on aeterna_private.vigil from public,anon,authenticated;
insert into aeterna_private.vigil default values;

-- O bloqueio compartilhado dura até o commit. Uma troca espera as operações admitidas.
create function aeterna_private.gate(activity text, draft jsonb default null)
returns void language plpgsql set search_path='' as $$
declare v aeterna_private.vigil; old jsonb; pair text[];
 protocol text:=current_setting('request.headers',true)::jsonb->>'x-client-info';
begin
 select * into strict v from aeterna_private.vigil for share;
 if public.pin_ready() is not true then raise insufficient_privilege; end if;
 -- Protocolo, nunca credencial. O servidor mantém PIN, propriedade e versão do registro.
 if protocol is null or protocol !~ '^aeterna/[1-9][0-9]{0,8}$' then raise exception 'UPDATE_REQUIRED'; end if;
 if split_part(protocol,'/',2)::int not between v.minimum and v.maximum then raise exception 'UPDATE_REQUIRED'; end if;
 if activity='admin' and public.asc_admin() then return; end if;
 if v.mode='maintenance' then raise exception 'MAINTENANCE'; end if;
 if v.mode='live' then return; end if;
 if activity in ('status','finish') then return; end if;
 if activity is distinct from 'save' then raise exception 'PREPARING'; end if;
 perform aeterna_private.roll_world();
 perform 1 from aeterna_private.world for share;
 select dados_json into old from public.chronicles where owner_id=auth.uid() for update;
 if not found then raise exception 'PREPARING'; end if;
 foreach pair slice 1 in array array[['expeditionActive','id'],['farmActive','startedAt'],
    ['raptureTrial','start'],['abyssActive','start']] loop
   if jsonb_typeof(draft->pair[1])='object' and
      (draft#>>pair is null or draft#>>pair is distinct from old#>>pair) then raise exception 'PREPARING'; end if;
 end loop;
 if (draft->>'steps')::bigint>coalesce((old->>'steps')::bigint,0)
    and old#>>'{expeditionActive,id}' is null and old#>>'{farmActive,startedAt}' is null
    and old#>>'{p21,session,k}' is null and old#>>'{raptureTrial,start}' is null and old#>>'{abyssActive,start}' is null
 then raise exception 'PREPARING'; end if;
 if (draft->'celebratedBirthdays' <@ coalesce(old->'celebratedBirthdays','[]')) is false
   or (draft->'apprentices' <@ coalesce(old->'apprentices','[]')) is false
   or (draft->>'eraBonusClaimed'='true' and old->>'eraBonusClaimed' is distinct from 'true')
   or (draft->>'familyBonusToday'='true' and old->>'familyBonusToday' is distinct from 'true')
   or (draft#>>'{p21,session,k}' is not null and
     (draft#>>'{p21,session,k}' is distinct from old#>>'{p21,session,k}' or
      draft#>'{p21,counts}' is distinct from old#>'{p21,counts}'))
   or (coalesce((draft->>'raptureScheduleAt')::bigint,0)>0 and draft->>'raptureScheduleAt' is distinct from old->>'raptureScheduleAt')
   or (draft->'completedDaily' <@ coalesce(old->'completedDaily','[]')) is false
   or (draft->'completedRare' <@ coalesce(old->'completedRare','[]')) is false
   or coalesce((draft->>'totalMissionsDone')::int,0)>coalesce((old->>'totalMissionsDone')::int,0)
     +greatest(0,(draft->>'expeditionsTotal')::int-coalesce((old->>'expeditionsTotal')::int,0))
   or (coalesce((draft->>'expeditionsTotal')::int,0)>coalesce((old->>'expeditionsTotal')::int,0) and old#>>'{expeditionActive,id}' is null)
   or (coalesce((draft->>'farmStepsToday')::int,0)>coalesce((old->>'farmStepsToday')::int,0) and old#>>'{farmActive,startedAt}' is null)
 then raise exception 'PREPARING'; end if;
end $$;

create function public.vigil_admin(target text, observed bigint) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v aeterna_private.vigil;
begin
 if (public.asc_admin() and public.pin_ready()) is not true then raise insufficient_privilege; end if;
 select * into strict v from aeterna_private.vigil for update;
 perform aeterna_private.gate('admin');
 if v.revision is distinct from observed then raise exception 'STALE_REVISION'; end if;
 update aeterna_private.vigil set mode=target,revision=revision+1 returning * into v;
 if target<>'maintenance' then perform aeterna_private.roll_world(); end if;
 return to_jsonb(v)-'singleton';
end $$;

-- Os chamados e avisos têm permissões por coluna e não passam pelas RPCs.
create function aeterna_private.vigil_logs() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 perform aeterna_private.gate('logs');
 return null;
end $$;
revoke all on function aeterna_private.vigil_logs() from public,anon,authenticated;
create trigger vigil_logs before insert or update or delete on public.reino_logs
 for each statement execute function aeterna_private.vigil_logs();

-- Manter assinaturas, permissões e regras das RPCs. Abortar em caso de divergência.
do $migration$
declare f regprocedure; src text; guard text;
begin
 for f,guard in select signature::regprocedure,code from (values
 ('public.save_world(jsonb,timestamptz,integer)', $g$perform aeterna_private.gate('save',snapshot);$g$),
 ('public.pulse(jsonb)', $g$perform aeterna_private.gate(case when action in ('status','finish') then action else 'start' end);$g$),
 ('public.realm_raid(text,text,boolean,uuid,timestamptz)', $g$perform aeterna_private.gate('raid');$g$),
 ('public.realm_partner(text,text,boolean)', $g$perform aeterna_private.gate('partner');$g$),
 ('public.agent_admin(jsonb)', $g$if config is not null then perform aeterna_private.gate('admin'); end if;$g$),
 ('public.share_traits(text,boolean)', $g$perform aeterna_private.gate('share');$g$),
 ('aeterna_private.agent_tick(timestamptz)', $g$if (select mode from aeterna_private.vigil for share) is distinct from 'live' then return 0; end if;$g$),
 ('aeterna_private.roll_world()', $g$if (select mode from aeterna_private.vigil for share)='maintenance' then return; end if;$g$),
 ('public.asc_scan()', $g$if (select mode from aeterna_private.vigil for share)='maintenance' then return; end if;$g$)
 ) t(signature,code) loop
  src:=pg_get_functiondef(f);
  if regexp_count(src,E'\nbegin\n')<>1 then raise exception 'Revisar %',f; end if;
  -- Estado antigo exige reconciliação. Evitar novas tentativas automáticas do PostgREST.
  if f in ('public.save_world(jsonb,timestamptz,integer)'::regprocedure,
           'public.realm_raid(text,text,boolean,uuid,timestamptz)'::regprocedure,
           'public.pulse(jsonb)'::regprocedure) then
    if regexp_count(src,E'\nend ')<>1 then raise exception 'Revisar final %',f; end if;
    src:=replace(src,E'\nend ',E'\nexception when serialization_failure then raise sqlstate ''PT409'' using message=''STALE_STATE'';\nend ');
  end if;
  execute replace(src,E'\nbegin\n',E'\nbegin\n '||guard||E'\n');
 end loop;
end $migration$;

-- O Sentinela de alianças é anterior às migrações versionadas. A função é
-- SQL, não PL/pgSQL. A subconsulta sem correlação mantém FOR SHARE até o
-- fim da transação, inclusive no caminho ON CONFLICT DO UPDATE.
do $alliances$
declare
 f regprocedure:=to_regprocedure('aeterna_internal.scan_alliances()');
 src text;
begin
 if f is null then
   if exists(select from cron.job where jobname='aeterna-sentinela-alliances'
             or command ilike '%scan_alliances%') then
     raise exception 'Agendamento sem a rotina scan_alliances';
   end if;
   return; -- Instalações sem o módulo legado.
 end if;
 if not exists(select from pg_proc where oid=f and prolang=(select oid from pg_language where lanname='sql')
               and prorettype='void'::regtype and provolatile='v'
               and md5(prosrc)='b4739b62ec2e1a108a90edff2307d557') then
   raise exception 'Revisar definição de scan_alliances antes da Vigília';
 end if;
 src:=pg_get_functiondef(f);
 if regexp_count(src,'where code is not null')<>1 then
   raise exception 'Filtro inesperado em scan_alliances';
 end if;
 execute replace(src,'where code is not null',$guard$where code is not null
   and exists (select 1 from aeterna_private.vigil
               where mode in ('live','prepare') for share)$guard$);
end $alliances$;

create or replace function public.game_heartbeat() returns void language plpgsql security definer set search_path='' as $$
begin
 perform aeterna_private.gate('status');
 update aeterna_private.unlocked set game_seen_at=now()
 where owner_id=auth.uid() and sid=(auth.jwt()->>'session_id')::uuid
   and (game_seen_at is null or game_seen_at<now()-interval '15 seconds');
end $$;

create or replace function public.world_clock() returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if public.pin_ready() is not true then raise insufficient_privilege; end if;
 perform aeterna_private.roll_world();
 return (select jsonb_build_object('era',era,'day',day,'ms',floor(extract(epoch from now())*1000),
   'vigil',to_jsonb(v)-'singleton') from aeterna_private.calendar_at(now()) cross join aeterna_private.vigil v);
end $$;

-- O cliente conserva somente a última projeção dos Autônomos. Humanos sempre atuais.
create function public.kingdom_profiles(known text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare agents jsonb; tag text;
begin
 if public.pin_ready() is not true then raise insufficient_privilege; end if;
 select coalesce(jsonb_agg(p order by p->>'code'),'[]') into agents from aeterna_private.agent_profiles() p;
 tag:=md5(agents::text);
 return jsonb_build_object('tag',tag,'agents',case when tag is distinct from known then agents end,
   'players',coalesce((select jsonb_agg(p) from public.world_profiles() p),'[]'));
end $$;
revoke all on function aeterna_private.gate(text,jsonb),public.vigil_admin(text,bigint),public.kingdom_profiles(text) from public,anon,authenticated;
grant execute on function public.vigil_admin(text,bigint),public.kingdom_profiles(text) to authenticated;
notify pgrst,'reload schema';
commit;
