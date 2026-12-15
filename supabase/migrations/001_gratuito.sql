begin;

-- A conta vem exclusivamente do JWT verificado pelo Supabase.
create unique index if not exists asc_one_owner on public.chronicles(owner_id) where owner_id is not null;
create unique index if not exists asc_one_code on public.chronicles(chronicle_code);
alter table public.chronicles enable row level security;
revoke all on public.chronicles, public.mp_payments from public, anon, authenticated;
grant select on public.chronicles to authenticated;
create policy asc_owner_guard on public.chronicles as restrictive for select to authenticated
  using (owner_id = auth.uid());
create policy asc_read_own on public.chronicles for select to authenticated
  using (owner_id = auth.uid());

create function public.asc_admin() returns boolean language sql stable
set search_path = '' as $$
  select coalesce(auth.jwt()->'app_metadata'->'aeterna_admin' = 'true'::jsonb,false)
$$;

-- Restringir também políticas permissivas anteriores.
alter table public.reino_logs enable row level security;
revoke all on public.reino_logs from public, anon, authenticated;
grant select,insert(actor_code,actor_name,target_code,target_name,action_type,steps_delta,message),
  update(target_name) on public.reino_logs to authenticated;
create policy asc_logs_base on public.reino_logs to authenticated using(true) with check(true);
create policy asc_logs_read on public.reino_logs as restrictive for select to authenticated using (
  public.asc_admin() or (action_type in ('support_reply','admin_broadcast') and
  (target_code='ALL' or target_code in (select chronicle_code from public.chronicles))));
create policy asc_logs_insert on public.reino_logs as restrictive for insert to authenticated with check (
  steps_delta=0 and length(message) between 1 and 4000 and
  ((public.asc_admin() and actor_code='ADMIN' and action_type in ('admin_broadcast','support_reply'))
   or (action_type='support_ticket' and target_code='ADMIN' and target_name='Aberto'
   and exists(select 1 from public.chronicles c where c.chronicle_code=actor_code and c.player_name=actor_name))));
create policy asc_logs_update on public.reino_logs as restrictive for update to authenticated
  using(public.asc_admin() and action_type='support_ticket') with check(target_name='Resolvido');

create function public.save_chronicle(snapshot jsonb, expected timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  code text := snapshot->>'chronicleCode';
  prior jsonb := '{}';
  previous_version timestamptz;
  version timestamptz;
  pioneer boolean := false;
  d int;
  age int;
  k text;
  v jsonb;
  today date := (now() at time zone 'UTC' - interval '10 hours')::date;
  numbers text[] := string_to_array('realDay hoursElapsed bonusGameDays steps totalMissionsDone raidsWon defensesWon soloRaidsToday teamRaidsToday shieldDays shieldExpiresAt autoProtHours potionsWeek potionsMonth potionsTotal nameHighlightUntil familyBonusDaysCount profilesPage profilesRotationOffset etereosPage divosPage raptureDay raptureRemarquesToday raptureScheduleAt expeditionCharges expeditionChargeRegenAt expeditionsToday expeditionsTotal farmSessionsToday farmStepsToday part1Version abyssToday abyssCritical abyssShield createdAt',' ');
  strings text[] := string_to_array('chronicleCode playerName creatureId style raptureHour raptureLegacyNote activeTitle dailyResetKey',' ');
  flags text[] := string_to_array('initialized ravenaSeen galaSkinEquipped eraBonusClaimed familyBonusToday raptureHourLocked raptureRescheduledToday raptureSoloPowerUsedToday',' ');
  lists text[] := string_to_array('completedDaily celebratedBirthdays completedRare chestItems broadcasts supportTickets familyLogs apprentices wallPosts kingdomEvents footprints raptureCompletedDays unlockedTitles expeditionHistory runeInventory equippedRunes',' ');
  objects text[] := string_to_array('dailyAnswers raptureNotes raptureResults p21 p22 p23',' ');
  optional text[] := string_to_array('alliance expeditionActive farmActive abyssActive raptureTrial',' ');
begin
  if uid is null then raise insufficient_privilege; end if;
  if snapshot is null or jsonb_typeof(snapshot)<>'object' or octet_length(snapshot::text)>524288
     or not snapshot ?& array['initialized','chronicleCode','playerName','style','creatureId','realDay','steps','completedRare','chestItems','raidsWon','defensesWon','raptureDay','createdAt']
     or snapshot->>'initialized'<>'true' or code !~ '^AET-[A-Z0-9]{4,16}$'
     or length(trim(snapshot->>'playerName')) not between 2 and 32
     or snapshot->>'playerName' ~ '[<>"]'
     or snapshot->>'style' not in ('Bastião','Sentinela','Arcanista','Sombra')
     or snapshot->>'creatureId' not in ('alvor','nyxel','ametis','solis','zefiro','florael','coralim','rosalia','aquaris','rubion')
  then raise exception 'invalid snapshot'; end if;
  for k,v in select * from jsonb_each(snapshot) loop
    if not (case
      when k=any(numbers) then jsonb_typeof(v)='number' and v::text ~ '^[0-9]{1,15}$'
      when k=any(strings) then jsonb_typeof(v)='string' and length(v::text)<=4096
      when k=any(flags) then jsonb_typeof(v)='boolean'
      when k=any(lists) then jsonb_typeof(v)='array' and jsonb_array_length(v)<=1024
      when k=any(objects) then jsonb_typeof(v)='object'
      when k=any(optional) then jsonb_typeof(v) in ('object','null')
      else false end) then raise exception 'invalid field %',k; end if;
  end loop;
  d := (snapshot->>'realDay')::int;
  if d not between 1 and 63 or (snapshot->>'raptureDay')::int not between 0 and 8
     or (snapshot->>'steps')::bigint>2147483647
     or (d<=10 and (snapshot->>'raptureDay')::int<>0)
  then raise exception 'invalid progress'; end if;

  if exists(select 1 from jsonb_array_elements(snapshot->'runeInventory') rune
       where jsonb_typeof(rune)<>'object' or not rune ? 'id' or jsonb_typeof(rune->'id')<>'string')
     or exists(select 1 from jsonb_array_elements(snapshot->'equippedRunes') id where jsonb_typeof(id)<>'string')
  then raise exception 'invalid rune inventory'; end if;
  if expected is null then
    if code='AET-MPMS' then raise exception 'reserved'; end if;
    snapshot:=jsonb_set(snapshot,'{createdAt}',to_jsonb(floor(extract(epoch from now())*1000)::bigint));
    perform pg_advisory_xact_lock(7283102);
    if d<>1 or (snapshot->>'steps')::int<>0 then raise exception 'invalid start'; end if;
    select count(*)<60 into pioneer from public.chronicles;
    if pioneer then snapshot:=jsonb_set(snapshot,'{steps}','120'); end if;
  else
    select dados_json::jsonb,last_seen into prior,previous_version from public.chronicles
      where owner_id=uid and chronicle_code=code for update;
    if not found or expected is distinct from previous_version then raise serialization_failure; end if;
    if (prior->>'createdAt')::bigint < extract(epoch from now()-interval '24 hours')*1000
       and (snapshot->'playerName',snapshot->'style',snapshot->'creatureId')
         is distinct from (prior->'playerName',prior->'style',prior->'creatureId')
    then raise exception 'edit window closed'; end if;
    if snapshot->'createdAt' is distinct from prior->'createdAt' then raise exception 'immutable origin'; end if;
  end if;
  -- Nunca aceitar aumentos de benefícios pagos ou vitórias durante a suspensão.
  foreach k in array array['bonusGameDays','shieldDays','shieldExpiresAt','potionsWeek','potionsMonth','potionsTotal','raptureRemarquesToday','raidsWon','defensesWon','teamRaidsToday','soloRaidsToday','autoProtHours'] loop
    if coalesce((snapshot->>k)::bigint,0)>coalesce((prior->>k)::bigint,0)
      then raise exception 'protected field %',k; end if;
  end loop;
  if coalesce(snapshot->'alliance','null') not in ('null'::jsonb,coalesce(prior->'alliance','null'))
     or (snapshot->>'raptureRescheduledToday'='true' and coalesce(prior->>'raptureRescheduledToday','false')<>'true')
     or (prior->>'raptureHourLocked'='true' and
        (previous_version at time zone 'UTC' - interval '10 hours')::date=today and
        (snapshot->'raptureHourLocked' is distinct from prior->'raptureHourLocked'
         or snapshot->'raptureHour' is distinct from prior->'raptureHour'
         or snapshot->'raptureScheduleAt' is distinct from prior->'raptureScheduleAt'))
  then raise exception 'protected state'; end if;
  -- Itens históricos ficam intactos, inclusive metadados de pagamentos de teste.
  for v in select value from jsonb_array_elements(snapshot->'chestItems') loop
    if jsonb_typeof(v)<>'object' or not v ?& array['id','type']
      or jsonb_typeof(v->'type')<>'string' or jsonb_typeof(v->'id')<>'string' then raise exception 'invalid item'; end if;
    if v->>'type' in ('gala_skin','steps_100') and not (v ?| array['purchasedAt','payment_id','paymentId'])
       and v->>'id' !~ '^mp_' and
       ((v->>'id'='init_gala' and v->>'type'='gala_skin') or public.asc_admin()
        or exists(select 1 from jsonb_array_elements(prior->'chestItems') i where i-'used'=v-'used' and (i->>'used'='false' or i=v)))
    then continue; end if;
    if not exists(select 1 from jsonb_array_elements(prior->'chestItems') i where i=v)
      then raise exception 'protected item'; end if;
  end loop;
  if exists(select 1 from jsonb_array_elements(prior->'chestItems') i where i->>'type' not in ('gala_skin','steps_100')
    and not (snapshot->'chestItems' @> jsonb_build_array(i)))
    or exists(select 1 from jsonb_array_elements(snapshot->'chestItems') i group by i->>'id' having count(*)>1)
  then raise exception 'invalid inventory'; end if;

  if expected is not null and (snapshot->>'realDay')::int < (prior->>'realDay')::int
    then raise exception 'progress regression'; end if;
  age:=least(18,floor((round(d*6570.0/55)+coalesce((snapshot->>'bonusGameDays')::int,(prior->>'bonusGameDays')::int,0))/365)::int);
  version:=greatest(clock_timestamp(),previous_version+interval '1 millisecond');
  if expected is null then
    insert into public.chronicles(owner_id,chronicle_code,player_name,creature_id,style,real_day,years,steps,raids_won,defenses_won,rares_completed,last_seen,dados_json)
      values(uid,code,snapshot->>'playerName',snapshot->>'creatureId',snapshot->>'style',d,age,(snapshot->>'steps')::int,0,0,jsonb_array_length(snapshot->'completedRare'),version,snapshot)
      returning last_seen into version;
  else
    update public.chronicles set player_name=snapshot->>'playerName',creature_id=snapshot->>'creatureId',
      style=snapshot->>'style',real_day=d,years=age,steps=(snapshot->>'steps')::int,
      rares_completed=jsonb_array_length(snapshot->'completedRare'),last_seen=version,dados_json=prior||snapshot
      where owner_id=uid and chronicle_code=code and last_seen=expected returning last_seen into version;
    if not found then raise serialization_failure; end if;
  end if;
  return jsonb_build_object('last_seen',version,'pioneer',pioneer,'createdAt',snapshot->'createdAt');
end $$;
revoke all on function public.save_chronicle(jsonb,timestamptz) from public,anon;
grant execute on function public.save_chronicle(jsonb,timestamptz) to authenticated;
commit;
