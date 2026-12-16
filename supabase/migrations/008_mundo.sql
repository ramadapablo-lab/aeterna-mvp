begin;
-- 13/12 à meia-noite UTC abre o primeiro dia. A primeira troca é em 14/12 às 10 UTC.
create table aeterna_private.world (
  singleton boolean primary key default true check(singleton),
  origin timestamptz not null default '2026-12-13 00:00:00+00',
  current_era integer not null default 1
);
insert into aeterna_private.world default values;
create table aeterna_private.era_end(era integer primary key,closed_at timestamptz not null);
create table aeterna_private.finalists(
  era integer references aeterna_private.era_end, owner_id uuid not null,
  code text unique, position bigint, divo boolean not null, record jsonb not null,
  primary key(era,owner_id)
);
create table aeterna_private.presence_rules(
  code text primary key references public.chronicles(chronicle_code) on update cascade,
  legacy_until timestamptz, safe_until timestamptz, public_traits boolean not null default false
);
-- Preservar o restante dos dez dias originais de proteção para jogadores antigos.
insert into aeterna_private.presence_rules(code,safe_until)
select chronicle_code,((created_at at time zone 'UTC'-interval '10 hours')::date+10+time '10:00') at time zone 'UTC'
from public.chronicles where owner_id is not null and real_day<=10;
update aeterna_private.presence_rules set legacy_until=safe_until;
create function aeterna_private.calendar_at(t timestamptz)
returns table(era integer,day integer) language sql stable set search_path='' as $$
  select n/62+1,n%62+1 from (
    select greatest(0,(t at time zone 'UTC'-interval '10 hours')::date-(origin at time zone 'UTC')::date) n
    from aeterna_private.world
  ) s
$$;
create function aeterna_private.qualified(j jsonb) returns boolean language sql immutable set search_path='' as $$
  select coalesce((j->>'steps')::bigint>=19500 and (j->>'expeditionsTotal')::int>=280
    and (j->>'raidsWon')::int>=40 and jsonb_array_length(j->'completedRare')>=4
    and jsonb_array_length(j->'unlockedTitles')>=1 and j->'raptureCompletedDays' @> '[1,2,3]'::jsonb,false)
$$;
create function aeterna_private.roll_world() returns void language plpgsql security definer set search_path='' as $$
declare
  e int;
  target int;
  base timestamptz;
begin
  select era into target from aeterna_private.calendar_at(now());
  if (select current_era from aeterna_private.world)>=target then return; end if;
  select current_era,origin into e,base from aeterna_private.world for update;
  while e<target loop
    insert into aeterna_private.era_end values(e,base+interval '10 hours'+(62*e)*interval '24 hours');
    insert into aeterna_private.finalists
      select e,owner_id,chronicle_code,rank() over(order by steps desc),
        aeterna_private.qualified(dados_json),to_jsonb(c)
      from public.chronicles c where owner_id is not null;
    -- A cópia integral, inclusive a propriedade, permanece no histórico. Libera o índice asc_one_owner.
    update public.chronicles c set owner_id=null,is_eternal=true,is_divo=f.divo
      from aeterna_private.finalists f where f.era=e and f.code=c.chronicle_code and c.owner_id=f.owner_id;
    e:=e+1;
  end loop;
  update aeterna_private.world set current_era=e;
end $$;
create function public.world_clock() returns jsonb language plpgsql security definer set search_path='' as $$
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  return (select jsonb_build_object('era',era,'day',day,'ms',floor(extract(epoch from now())*1000))
    from aeterna_private.calendar_at(now()));
end $$;
create function public.world_history() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('era',era,'position',position,'divo',divo,
    'name',record->'player_name','steps',record->'steps','creature',record->'creature_id',
    'style',record->'style','titles',record->'dados_json'->'unlockedTitles',
    'mine',owner_id=auth.uid()) order by era desc,position),'[]') from aeterna_private.finalists);
end $$;

-- Não permitir gravações de clientes da versão anterior depois da troca.
revoke execute on function public.save_chronicle(jsonb,timestamptz) from authenticated,anon,public;
create function public.save_world(snapshot jsonb,expected timestamptz,world_era int)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  today date:=(now() at time zone 'UTC'-interval '10 hours')::date;
  d int;
  e int;
  c public.chronicles;
  j jsonb:='{}';
  result jsonb;
  delta int;
  trial int;
  n int;
  prior_count int;
  day_count int;
  starting boolean;
  prev_charges int;
  due bigint;
  regen int;
  next_due bigint;
  gained int:=0;
  server_ms bigint:=floor(extract(epoch from clock_timestamp())*1000);
  active_id text;
  previous_id text;
  fresh boolean;
  base jsonb;
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  select era,day into e,d from aeterna_private.calendar_at(now());
  trial:=greatest(0,d-59);
  if e is distinct from world_era or (snapshot->>'realDay')::int is distinct from d
     or (snapshot->>'raptureDay')::int is distinct from trial
     or (snapshot->>'dailyResetKey')::date is distinct from today then raise serialization_failure; end if;
  if expected is not null then
    select * into c from public.chronicles where owner_id=auth.uid() for update;
    if not found or c.last_seen is distinct from expected then raise serialization_failure; end if;
    j:=c.dados_json;
  end if;
  fresh:=coalesce(j->>'dailyResetKey','')<>today::text;
  prior_count:=coalesce((j->>'expeditionsTotal')::int,0);
  day_count:=case when fresh then 0 else coalesce((j->>'expeditionsToday')::int,0) end;
  delta:=(snapshot->>'expeditionsTotal')::int-prior_count;
  n:=(snapshot->>'expeditionCharges')::int;
  active_id:=snapshot->'expeditionActive'->>'id';
  previous_id:=j->'expeditionActive'->>'id';
  starting:=active_id is not null and previous_id is null;
  prev_charges:=case when fresh then 10-(previous_id is not null)::int
    when coalesce((j->>'part1Version')::int,2)<3 then least(10,coalesce((j->>'expeditionCharges')::int,3)+7)
    else (j->>'expeditionCharges')::int end;
  due:=coalesce((j->>'expeditionChargeRegenAt')::bigint,0);
  -- Aceitar a primeira conversão sem perder cargas de uma sessão v2 em andamento.
  select 420000-30000*least(6,coalesce(sum(least(3,1+(r->>'rarity')::int)),0)) into regen
    from jsonb_array_elements(j->'runeInventory') r
    where j->'equippedRunes' ? (r->>'instanceId') and r->>'rarity' ~ '^[0-5]$'
      and r->>'type' in ('Vitalidade','Divindade');
  next_due:=coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0);
  if not fresh and due>0 and due<=server_ms+3000 then
    gained:=1+((server_ms+3000-due)/regen)::int;
    prev_charges:=least(10,prev_charges+gained);
  end if;
  if not fresh and j->>'part1Version'='3' and n<10 then
    if due=0 and next_due<server_ms+regen-30000 then raise exception 'early recharge'; end if;
    if due>0 and next_due<due then raise exception 'timer moved backwards'; end if;
    if n+starting::int>(j->>'expeditionCharges')::int
      and next_due<due+regen*(n+starting::int-(j->>'expeditionCharges')::int)
      and prev_charges<10 then raise exception 'reused recharge'; end if;
  end if;
  if snapshot->>'part1Version' is distinct from '3'
    or n>prev_charges-starting::int
    or (starting and (day_count>=10 or coalesce(j->'expeditionHistory','[]') @> jsonb_build_array(jsonb_build_object('id',active_id))))
    or (previous_id is not null and trial=0 and delta=0 and previous_id is distinct from active_id)
    or (active_id is not null and jsonb_typeof(snapshot->'expeditionActive'->'rounds') is distinct from 'array' and starting)
    or (n<10 and coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0)<=0)
    or (n=10 and coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0)<>0)
    then raise exception 'charge transition'; end if;
  if delta is null or delta not between 0 and 1 or n is null or n not between 0 and 10
    or (snapshot->>'expeditionsToday')::int is distinct from day_count+delta or day_count+delta>10
    or (delta=1 and (trial>0 or j->'expeditionActive'->>'id' is null
       or snapshot->'expeditionHistory'->0->>'id' is distinct from j->'expeditionActive'->>'id'
       or snapshot->'expeditionActive'->>'id' is not null))
    or (trial>0 and (snapshot->'expeditionActive'->>'id' is not null or snapshot->'alliance'->'members' is not null))
    then raise exception 'expedition limits'; end if;
  if expected is null and (n<>10 or active_id is not null or jsonb_array_length(snapshot->'completedRare')>0
     or jsonb_array_length(snapshot->'unlockedTitles')>0 or jsonb_array_length(snapshot->'runeInventory')>0)
     then raise exception 'invalid initial inventory'; end if;
  if (snapshot->>'raidsWon')::int is distinct from coalesce(c.raids_won,0)
     or (snapshot->>'defensesWon')::int is distinct from coalesce(c.defenses_won,0)
     or (snapshot->>'farmSessionsToday')::int>4 then raise exception 'protected counters'; end if;
  if not (snapshot->'completedRare' @> coalesce(j->'completedRare','[]'))
     or (select count(distinct v) from jsonb_array_elements_text(snapshot->'completedRare') v)<>jsonb_array_length(snapshot->'completedRare')
     or exists(select from jsonb_array_elements_text(snapshot->'completedRare') v
       where not coalesce(j->'completedRare','[]') ? v and (trial>0 or d<case v
       when 'r1' then 10 when 'r2' then 18 when 'r3' then 28 when 'r4' then 40 when 'r5' then 48 when 'r6' then 56 else 99 end))
    then raise exception 'rare schedule'; end if;
  if not (snapshot ? 'raptureCompletedDays') then raise exception 'missing trials'; end if;
  if coalesce(snapshot->'raptureCompletedDays','[]')<>coalesce(j->'raptureCompletedDays','[]') then
    if trial=0 or coalesce(j->'raptureCompletedDays','[]') @> jsonb_build_array(trial)
       or snapshot->'raptureCompletedDays' is distinct from coalesce(j->'raptureCompletedDays','[]')||jsonb_build_array(trial)
       or (j->>'raptureDay')::int is distinct from trial or j->'raptureTrial'->>'end' is null
       or (j->'raptureTrial'->>'end')::bigint>server_ms+1000
       or coalesce(jsonb_array_length(j->'raptureTrial'->'answers'),0)=0
       then raise exception 'trial unavailable'; end if;
  end if;
  if snapshot->'raptureTrial'->>'start' is not null then
    if trial=0 or snapshot->>'raptureScheduleAt' is null
       or snapshot->'raptureCompletedDays' @> jsonb_build_array(trial)
       or not coalesce((snapshot->>'raptureHourLocked')::boolean,false)
       or (snapshot->'raptureTrial'->>'start')::bigint not between (snapshot->>'raptureScheduleAt')::bigint and (snapshot->>'raptureScheduleAt')::bigint+300000
       or (snapshot->'raptureTrial'->>'start')::bigint>server_ms+1000
       or (snapshot->'raptureTrial'->>'end')::bigint-(snapshot->'raptureTrial'->>'start')::bigint
         is distinct from 420000+(trial-1)*30000
       or (j->'raptureTrial'->>'start' is null and (snapshot->'raptureTrial'->>'start')::bigint<extract(epoch from now())*1000-30000)
       or (not fresh and j->'raptureTrial'->>'start' is not null and j->'raptureTrial'->>'start'<>snapshot->'raptureTrial'->>'start')
       then raise exception 'trial clock'; end if;
  end if;
  if snapshot->'raptureCompletedDays' is distinct from j->'raptureCompletedDays' and trial>0
    and snapshot->'raptureCompletedDays' @> jsonb_build_array(trial) and
    coalesce((snapshot->'raptureResults'->trial::text->>'pts')::int,0) not between 1 and
      (case trial when 1 then 703 when 2 then 748 else 853 end)
    then raise exception 'invalid trial award'; end if;
  -- Reutiliza validação de inventário, propriedade, versão, PIN e bônus de pioneiro.
  base:=case when expected is null then snapshot||'{"realDay":1,"raptureDay":0}'::jsonb else snapshot end;
  result:=aeterna_private.save_chronicle(base,expected);
  update public.chronicles set real_day=d,
    years=least(18,floor((round(d*6570.0/59)+coalesce((snapshot->>'bonusGameDays')::int,0))/365)::int),
    dados_json=dados_json||jsonb_build_object('realDay',d,'raptureDay',trial)
    where owner_id=auth.uid() and (real_day<>d or years<>least(18,floor((round(d*6570.0/59)+coalesce((snapshot->>'bonusGameDays')::int,0))/365)::int));
  return result;
end $$;
revoke all on aeterna_private.world,aeterna_private.era_end,aeterna_private.finalists,aeterna_private.presence_rules from public,anon,authenticated;
revoke all on function aeterna_private.roll_world(),aeterna_private.qualified(jsonb),aeterna_private.calendar_at(timestamptz),
 public.save_world(jsonb,timestamptz,int),public.world_history(),public.world_clock() from public,anon,authenticated;
grant execute on function public.save_world(jsonb,timestamptz,int),public.world_history(),public.world_clock() to authenticated;
commit;
