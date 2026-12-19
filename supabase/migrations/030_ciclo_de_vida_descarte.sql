begin;
set local lock_timeout='5s';
-- Era 1 ainda em curso; nunca deslocar origem nem reiniciar progresso.
do $$ begin if (select current_era from aeterna_private.world)<>1 or (select day from aeterna_private.calendar_at(now()))>=60 then raise exception 'Calendário já avançou: requer revisão de transição';end if;end $$;
CREATE OR REPLACE FUNCTION aeterna_private.calendar_at(t timestamp with time zone)
 RETURNS TABLE(era integer, day integer)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select n/63+1,n%63+1 from (
    select greatest(0,(t at time zone 'UTC'-interval '10 hours')::date-(origin at time zone 'UTC')::date) n
    from aeterna_private.world
  ) s
$function$
;
CREATE OR REPLACE FUNCTION aeterna_private.roll_world()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  e int;
  target int;
  base timestamptz;
begin
 if (select mode from aeterna_private.vigil for share)='maintenance' then return; end if;
  select era into target from aeterna_private.calendar_at(now());
  if (select current_era from aeterna_private.world)>=target then return; end if;
  select current_era,origin into e,base from aeterna_private.world for update;
  while e<target loop
    insert into aeterna_private.era_end values(e,base+interval '10 hours'+(63*e)*interval '24 hours');
    insert into aeterna_private.finalists
      select e,owner_id,chronicle_code,rank() over(order by coalesce((dados_json->>'expeditionsTotal')::int,0) desc, raids_won desc),
        aeterna_private.qualified(dados_json),to_jsonb(c)||jsonb_build_object('years',73)
      from public.chronicles c where owner_id is not null;
    -- A cópia integral, inclusive a propriedade, permanece no histórico. Libera o índice asc_one_owner.
    update public.chronicles c set owner_id=null,is_eternal=true,is_divo=f.divo,years=73
      from aeterna_private.finalists f where f.era=e and f.code=c.chronicle_code and c.owner_id=f.owner_id;
    e:=e+1;
  end loop;
  update aeterna_private.world set current_era=e;
end $function$
;
CREATE OR REPLACE FUNCTION aeterna_private.save_chronicle(snapshot jsonb, expected timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  age:=least(72,9+d);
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
end $function$
;
CREATE OR REPLACE FUNCTION public.save_world(snapshot jsonb, expected timestamp with time zone, world_era integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 perform aeterna_private.gate('save',snapshot);
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  select era,day into e,d from aeterna_private.calendar_at(now());
  trial:=greatest(0,d-60);
  if e is distinct from world_era or (snapshot->>'realDay')::int is distinct from d
     or (snapshot->>'raptureDay')::int is distinct from trial
     or (snapshot->>'dailyResetKey')::date is distinct from today then raise serialization_failure; end if;
  if expected is not null then
    select * into c from public.chronicles where owner_id=auth.uid() for update;
    if not found or c.last_seen is distinct from expected then raise serialization_failure; end if;
    j:=c.dados_json;
  end if;
  -- Preserve existing titles and birthdays, including legacy sessions.
  if d<26 and expected is not null and not(coalesce(snapshot->'unlockedTitles','[]') <@ coalesce(j->'unlockedTitles','[]')) then
    snapshot:=jsonb_set(snapshot,'{unlockedTitles}',coalesce(j->'unlockedTitles','[]'));
    snapshot:=jsonb_set(snapshot,'{activeTitle}',coalesce(j->'activeTitle','""'));
  end if;
  if expected is not null then
    snapshot:=jsonb_set(snapshot,'{celebratedBirthdays}',coalesce((select jsonb_agg(v order by v) from (select distinct value::int v from jsonb_array_elements_text(coalesce(j->'celebratedBirthdays','[]')||coalesce(snapshot->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' and value::int between 11 and 9+d) s),'[]'));
  end if;
  fresh:=coalesce(j->>'dailyResetKey','')<>today::text;
  prior_count:=coalesce((j->>'expeditionsTotal')::int,0);
  day_count:=case when fresh then 0 else coalesce((j->>'expeditionsToday')::int,0) end;
  delta:=(snapshot->>'expeditionsTotal')::int-prior_count;
  n:=(snapshot->>'expeditionCharges')::int;
  active_id:=snapshot->'expeditionActive'->>'id';
  previous_id:=j->'expeditionActive'->>'id';
  starting:=active_id is not null and previous_id is null;
  prev_charges:=case when fresh then 5-(previous_id is not null)::int
    else least(5,coalesce((j->>'expeditionCharges')::int,0)) end;
  due:=case when fresh or prev_charges=5 then 0 else coalesce((j->>'expeditionChargeRegenAt')::bigint,0) end;
  select 300000-30000*least(5,coalesce(sum(least(3,1+(r->>'rarity')::int)),0)) into regen
    from jsonb_array_elements(j->'runeInventory') r
    where j->'equippedRunes' ? (r->>'instanceId') and r->>'rarity' ~ '^[0-5]$'
      and r->>'type' in ('Vitalidade','Divindade');

  if due>0 and j->>'part1Version'='4' then
    due:=due-(case when aeterna_private.rune_bonus(j,'Vitalidade')>=6 then 270000 else 300000 end);
  end if;
  next_due:=coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0);
  if not fresh and due>0 and due<=server_ms+3000 then
    gained:=1+((server_ms+3000-due)/regen)::int;
    prev_charges:=least(5,prev_charges+gained);
  end if;
  if coalesce((j->>'part1Version')::int,2)<3 then due:=least(due,server_ms+regen); end if;
  if n<5 then
    if (due=0 or prev_charges=5) and next_due<server_ms+regen-30000 then raise exception 'early recharge'; end if;
    if due>0 and next_due<due then raise exception 'timer moved backwards'; end if;
    if n+starting::int>(j->>'expeditionCharges')::int
      and next_due<due+regen*(n+starting::int-(j->>'expeditionCharges')::int)
      and prev_charges<5 then raise exception 'reused recharge'; end if;
  end if;
  if snapshot->>'part1Version' is distinct from '5' or n is null or n<0
    or n>prev_charges-starting::int
    or (starting and (day_count>=10 or coalesce(j->'expeditionHistory','[]') @> jsonb_build_array(jsonb_build_object('id',active_id))))
    or (previous_id is not null and trial=0 and delta=0 and previous_id is distinct from active_id)
    or (active_id is not null and jsonb_typeof(snapshot->'expeditionActive'->'rounds') is distinct from 'array' and starting)
    or (n<5 and coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0)<=0)
    or (n=5 and coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0)<>0)
    then raise exception 'charge transition'; end if;
  if delta is null or delta not between 0 and 1 or n is null or n not between 0 and 5
    or (snapshot->>'expeditionsToday')::int is distinct from day_count+delta or day_count+delta>10
    or (delta=1 and (trial>0 or j->'expeditionActive'->>'id' is null
       or snapshot->'expeditionHistory'->0->>'id' is distinct from j->'expeditionActive'->>'id'
       or snapshot->'expeditionActive'->>'id' is not null))
    or (trial>0 and (snapshot->'expeditionActive'->>'id' is not null or snapshot->'alliance'->'members' is not null))
    then raise exception 'expedition limits'; end if;
  if expected is null and (n<>5 or active_id is not null or jsonb_array_length(snapshot->'completedRare')>0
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
    years=least(72,9+d),
    dados_json=dados_json||jsonb_build_object('realDay',d,'raptureDay',trial)
    where owner_id=auth.uid() and (real_day<>d or years<>least(72,9+d));
  return result||jsonb_build_object('aureos',coalesce((select gold from wealth.homes where owner_id=auth.uid() and era=e),0));
exception when serialization_failure then raise sqlstate 'PT409' using message='STALE_STATE';
end $function$
;
CREATE OR REPLACE FUNCTION aeterna_private.realm_phase(c chronicles)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
 select case when c.is_eternal then 'eterno' when c.real_day>=61 then 'arrebatamento'
 when c.real_day>=6 then 'juventude' end
$function$
;
CREATE OR REPLACE FUNCTION public.conflict_book()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.chronicles; cal record;
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  select * into a from public.chronicles where owner_id=auth.uid();
  select * into cal from aeterna_private.calendar_at(now());
  return (with mine as (select *,actor=a.chronicle_code as sent from aeterna_private.conflicts
      where actor=a.chronicle_code or target=a.chronicle_code)
    select jsonb_build_object(
      'last_defense',(select jsonb_build_object('before',previous_target_version,'after',resolved,'steps',a.steps,'defenses',a.defenses_won)
          from mine where not sent and resolved=a.last_seen limit 1),
      'ready',exists(select from aeterna_private.partners p join aeterna_private.partners q
        on p.actor=q.target and p.target=q.actor and p.era=q.era
        join public.chronicles c on c.chronicle_code=p.target
        join aeterna_private.unlocked u on c.owner_id=u.owner_id
        where p.actor=a.chronicle_code and p.era=cal.era and u.game_seen_at>now()-interval '5 minutes'),
      'sent',count(*) filter(where sent),'wins',a.raids_won,'received',count(*) filter(where not sent),
      'gain',coalesce(sum(greatest(0,case when sent then amount else -amount end)),0),
      'loss',coalesce(sum(greatest(0,case when sent then -amount else amount end)),0),
      'legacy',exists(select from aeterna_private.presence_rules where code=a.chronicle_code and legacy_until>now()),
      'attacked',array_agg(case when sent then target else actor end) filter(where day=cal.day),
      'shield',max(protected_until) filter(where not sent),'safe',aeterna_private.safe_until(a),
      'solo',count(*) filter(where sent and day=cal.day and not team),
      'team',count(*) filter(where sent and day=cal.day and team),
      'offers',(select array_agg(target) from aeterna_private.partners where actor=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'invites',(select array_agg(actor) from aeterna_private.partners where target=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'recent',(select jsonb_agg(x) from (select actor,target,amount,won,resolved,team from mine order by resolved desc limit 20)x))
    from mine);
end $function$
;
CREATE OR REPLACE FUNCTION public.pulse(request jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.chronicles;
  p aeterna_private.pulses;
  cal record;
  ts timestamptz;
  action text:=request->>'action';
  lvl int:=(request->>'level')::int;
  zone int:=(request->>'region')::int;
  goals int[]:='{3,5,5,7}';
  size int;
  amount int:=0;
  answer jsonb;
  events jsonb;
begin
 perform aeterna_private.gate(case when action in ('status','finish') then action else 'start' end);
  if public.pin_ready() is not true or auth.uid() is null then raise insufficient_privilege; end if;
  perform 1 from aeterna_private.world for share;
  select * into strict c from public.chronicles where owner_id=auth.uid() for update;
  ts:=clock_timestamp();
  select * into cal from aeterna_private.calendar_at(ts);
  if cal.era is distinct from (request->>'era')::int
    or cal.era<>(select current_era from aeterna_private.world)
    or c.chronicle_code is distinct from request->>'code' then raise serialization_failure; end if;
  insert into aeterna_private.pulses(era,owner_id,code) values(cal.era,auth.uid(),c.chronicle_code)
    on conflict do nothing;
  select * into strict p from aeterna_private.pulses where era=cal.era and owner_id=auth.uid() for update;
  if p.code<>c.chronicle_code then raise serialization_failure; end if;
  if p.token is not null and (ts>=p.deadline or cal.day>=61) then
    p.token:=null; p.outcome:='expired'; p.available:=p.deadline+interval '150 seconds';
  end if;
  if action='start' then
    if cal.day>=61 or zone is null or zone not between 1 and 6
      or cal.day<(array[1,6,12,21,35,45])[zone]
      or lvl is null or lvl not between 1 and 5 or (lvl>1 and p.wins[lvl-1]<goals[lvl-1])
      or p.token is not null or ts<p.available then raise exception 'unavailable'; end if;
    p.region:=zone; p.difficulty:=lvl; p.token:=gen_random_uuid();
    p.outcome:=null; p.unlocked:=null;
    p.deadline:=ts+make_interval(secs=>(array[90,75,60,45,30])[lvl]);
    size:=(array[6,10,15,21,30])[lvl];
    select board,solution into p.board,p.clues from aeterna_private.challenge(zone,size,(array[2,3,4,5,7])[lvl]);
    p.pieces:=null; p.shift:=null;
    if zone=2 then
      p.board:=p.board||jsonb_build_object('hideAt',floor(extract(epoch from ts)*1000)+1000*(2+cardinality(p.clues)));
    end if;
  elsif action='finish' then
    if p.token is null or p.token is distinct from (request->>'token')::uuid
       or c.last_seen is distinct from (request->>'expected')::timestamptz then raise serialization_failure; end if;
    if p.board is not null then
      if p.region=2 and extract(epoch from ts)*1000<(p.board->>'hideAt')::bigint then raise exception 'memorize'; end if;
      answer:=to_jsonb(p.clues);
    else
      -- Tentativas já abertas na versão 013 podem terminar.
      select jsonb_agg(1+((v-1+p.shift+cardinality(p.pieces))%cardinality(p.pieces)) order by pos)
      into answer from unnest(p.clues) with ordinality t(v,pos);
    end if;
    p.token:=null;
    if answer=request->'answer' then
      lvl:=p.difficulty;
      p.wins[lvl]:=p.wins[lvl]+1;
      if p.wins[lvl]=goals[lvl] then p.unlocked:=lvl+1; end if;
      p.outcome:='won'; p.available:=ts+make_interval(mins=>3+2*lvl); amount:=2;
      update public.chronicles set steps=steps+amount,last_seen=ts,
        dados_json=jsonb_set(dados_json,'{steps}',to_jsonb(steps+amount))
        where owner_id=auth.uid() returning * into c;
    else
      p.outcome:='lost'; p.available:=ts+interval '150 seconds';
    end if;
  elsif action is distinct from 'status' then raise exception 'invalid action';
  end if;
  if action<>'status' or p.outcome='expired' then
    update aeterna_private.pulses set board=p.board,wins=p.wins,region=p.region,difficulty=p.difficulty,
      token=p.token,deadline=p.deadline,available=p.available,pieces=p.pieces,clues=p.clues,
      shift=p.shift,outcome=p.outcome,unlocked=p.unlocked where era=cal.era and owner_id=auth.uid()
      and pulses is distinct from p;
  end if;
  if action='status' then
    select jsonb_agg(x) into events from (select * from public.recent_realm_events() limit 5) x;
  end if;
  if p.board is not null then
    if p.token is not null and p.region=2 and extract(epoch from ts)*1000<(p.board->>'hideAt')::bigint then
      p.board:=p.board||jsonb_build_object('flash',(select jsonb_agg(p.board->'cards'->(v-1) order by i) from unnest(p.clues) with ordinality t(v,i)));
    end if;
    p.clues:=null;
    if p.token is null then p.board:=null; end if;
  end if;
  return (to_jsonb(p)-'owner_id')||jsonb_build_object('ms',floor(extract(epoch from ts)*1000),'events',events,'day',cal.day,
    'qualified',cal.day=63 and aeterna_private.qualified(c.dados_json),'amount',amount,'aureos',coalesce((select gold from wealth.homes where owner_id=auth.uid() and era=cal.era),0),'last_seen',c.last_seen);
exception when serialization_failure then raise sqlstate 'PT409' using message='STALE_STATE';
end $function$
;
CREATE OR REPLACE FUNCTION aeterna_private.agent_turn(a aeterna_private.autonomous_agents, d integer, t timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 w int[]:=a.weights;
 gain int:=0; kind text; info jsonb; notice text;
 period interval; gained int; rounds int; score int; pick int; scene record; allow_rare boolean; prompt_no int;
 drop_rate float:=0; roll float; rarity int; item text; rune jsonb;
 hour_local int:=extract(hour from t at time zone 'America/Sao_Paulo');
 first_today boolean:=a.day<>d;
 farm_weight int:=w[4]+w[5]; explore_weight int:=w[1]+w[2]; mission_weight int:=w[3]+w[2];
begin
 if d not between 1 and 60 or a.due>t or not a.active then return false; end if;
 if first_today then
   a.day:=d; a.rare_used:=false; a.trips:=0; a.echoes:=0; a.mission:=false;
   a.farms:=(a.collecting is not null)::int; a.charges:=5; a.recharge:=null;
 end if;
 period:=make_interval(secs=>600-30*aeterna_private.rune_bonus(a.gear,'Vitalidade'));
 if a.recharge<=t then
   gained:=1+floor(extract(epoch from t-a.recharge)/extract(epoch from period))::int;
   a.charges:=least(5,a.charges+gained);
   a.recharge:=case when a.charges<5 then a.recharge+period*gained end;
 end if;
 if a.collecting is not null then
   if a.collecting>t then return false; end if;
   kind:='coleta'; gain:=10; drop_rate:=.08; a.collecting:=null;
 else
   if (hour_local+24-(a.id*7%24))%24<5 or random()<w[4]*.0007 then
     update aeterna_private.autonomous_agents set due=t+make_interval(mins=>45+w[4]),activity='descanso',last_at=t where id=a.id;
     return false;
   end if;
   if a.farms>=4 then farm_weight:=0; end if;
   if a.trips>=10 or a.charges=0 then explore_weight:=0; end if;
   if a.mission then mission_weight:=0; end if;
   roll:=random()*(farm_weight+explore_weight+mission_weight);
   if roll<farm_weight then
     kind:='campo'; a.farms:=a.farms+1; a.collecting:=t+interval '150 seconds';
   elsif roll<farm_weight+explore_weight then
     kind:='expedição'; a.trips:=a.trips+1; a.charges:=a.charges-1;
     a.recharge:=coalesce(a.recharge,t+period);
     rounds:=case when d<=5 then 3 when d<=20 then 4 when d<=44 then 5 else 6 end;
     score:=0; info:='[]';
     for i in 1..rounds loop
       -- A decisão precede a leitura da qualidade. Nenhum acesso ao Pulso.
       pick:=1+floor(random()*3)::int;
       allow_rare:=not a.rare_used and random()<.06;
       select * into scene from (values
(0,'df-exp-001',1,'',false,'201'),
(1,'df-exp-002',6,'',false,'021'),
(2,'df-exp-003',1,'',false,'021'),
(3,'df-exp-004',6,'',false,'120'),
(4,'df-exp-005',6,'',false,'021'),
(5,'df-exp-006',1,'',false,'021'),
(6,'df-exp-007',21,'',false,'210'),
(7,'df-exp-008',1,'',false,'021'),
(8,'df-exp-009',1,'',false,'021'),
(9,'df-exp-010',6,'',false,'210'),
(10,'df-exp-011',1,'',false,'021'),
(11,'df-exp-012',1,'',false,'021'),
(12,'df-exp-b1',21,'',false,'210'),
(13,'df-exp-b2',6,'',false,'201'),
(14,'df-exp-b3',21,'',false,'201'),
(15,'df-exp-b4',1,'',false,'210'),
(16,'df-exp-b5',1,'',false,'201'),
(17,'df-exp-b6',6,'',false,'210'),
(18,'df-exp-b7',21,'',false,'210'),
(19,'df-exp-b8',1,'',false,'201'),
(20,'df-exp-b9',21,'',false,'021'),
(21,'df-exp-b10',21,'',false,'210'),
(22,'df-exp-b11',1,'',false,'201'),
(23,'df-exp-b12',6,'',false,'201'),
(24,'df-exp-style-1',1,'Bastião',false,'201'),
(25,'df-exp-style-2',6,'Bastião',false,'201'),
(26,'df-exp-style-3',21,'Bastião',false,'210'),
(27,'df-exp-style-4',1,'Sombra',false,'201'),
(28,'df-exp-style-5',6,'Sombra',false,'201'),
(29,'df-exp-style-6',21,'Sombra',false,'210'),
(30,'df-exp-style-7',1,'Sentinela',false,'201'),
(31,'df-exp-style-8',6,'Sentinela',false,'201'),
(32,'df-exp-style-9',21,'Sentinela',false,'210'),
(33,'df-exp-style-10',1,'Arcanista',false,'201'),
(34,'df-exp-style-11',6,'Arcanista',false,'201'),
(35,'df-exp-style-12',21,'Arcanista',false,'210'),
(36,'df-exp-c1',1,'',false,'210'),
(37,'df-exp-c2',6,'',false,'210'),
(38,'df-exp-c3',21,'',false,'210'),
(39,'df-exp-c4',1,'',false,'210'),
(40,'df-exp-c5',6,'',false,'210'),
(41,'df-exp-c6',21,'',false,'210'),
(42,'df-exp-pao',1,'',false,'210'),
(43,'df-exp-marimba',1,'',false,'210'),
(44,'df-exp-bolhas',1,'',false,'210'),
(45,'df-exp-salina',1,'',false,'210'),
(46,'df-exp-roda',1,'Bastião',false,'210'),
(47,'df-exp-pipa',1,'Sombra',false,'210'),
(48,'df-exp-bruma',1,'Sentinela',false,'210'),
(49,'df-exp-geada',1,'Arcanista',false,'210'),
(50,'df-exp-tenda',1,'',false,'210'),
(51,'df-exp-sombra',1,'',false,'210'),
(52,'df-exp-sopa',1,'',false,'210'),
(53,'df-exp-balsa',1,'',false,'210'),
(54,'df-exp-vulcao',1,'',true,'210'),
(55,'df-exp-perfume',1,'',false,'210'),
(56,'df-exp-eco',1,'',false,'210'),
(57,'df-exp-argila',1,'',false,'210'),
(58,'df-exp-treno',1,'',false,'210'),
(59,'df-exp-correio',1,'',false,'210'),
(60,'df-exp-fonte',1,'',false,'210'),
(61,'df-exp-pintura',1,'',false,'210'),
(62,'df-exp-frete',6,'',false,'210'),
(63,'df-exp-autor',6,'',false,'210'),
(64,'df-exp-rumor',6,'',false,'210'),
(65,'df-exp-papel',6,'',false,'210'),
(66,'df-exp-vaia',6,'',false,'210'),
(67,'df-exp-vinho',6,'',false,'210'),
(68,'df-exp-pista',6,'Bastião',false,'210'),
(69,'df-exp-fita',6,'Sombra',false,'210'),
(70,'df-exp-vinco',6,'Sentinela',false,'210'),
(71,'df-exp-cinza',6,'Arcanista',false,'210'),
(72,'df-exp-dueto',6,'',false,'210'),
(73,'df-exp-chuva',6,'',false,'210'),
(74,'df-exp-horta',6,'',false,'210'),
(75,'df-exp-jornal',6,'',false,'210'),
(76,'df-exp-estacao',6,'',false,'210'),
(77,'df-exp-pouso',6,'',false,'210'),
(78,'df-exp-neve',6,'',false,'210'),
(79,'df-exp-mergulho',6,'',true,'210'),
(80,'df-exp-urna',21,'',false,'210'),
(81,'df-exp-salario',21,'',false,'210'),
(82,'df-exp-exilio',21,'',false,'210'),
(83,'df-exp-busto',21,'',false,'210'),
(84,'df-exp-alfandega',21,'Sombra',false,'210'),
(85,'df-exp-arena',21,'Bastião',false,'210'),
(86,'df-exp-vigilia',21,'Sentinela',false,'210'),
(87,'df-exp-moncao',21,'Arcanista',false,'210'),
(88,'df-exp-biblioteca',21,'',false,'210'),
(89,'df-exp-dique',21,'',false,'210'),
(90,'df-exp-resina',21,'',false,'210'),
(91,'df-exp-coroa',21,'',false,'210'),
(92,'df-exp-refugio',21,'',false,'210'),
(93,'df-exp-abismo',21,'',false,'210'),
(94,'df-exp-patente',21,'',false,'210'),
(95,'df-exp-relogio',21,'',false,'210'),
(96,'df-exp-embaixada',21,'',false,'210'),
(97,'df-exp-sociedade',21,'',false,'210'),
(98,'df-exp-fome',21,'',false,'210'),
(99,'df-exp-celeste',21,'',true,'210')
       ) v(idx,id,opening,style,rare,qualities)
       where opening<=d and style in ('',a.style) and (not rare or not a.rare_used)
       order by get_bit(a.used,idx), (rare and not allow_rare),random() limit 1;
       if get_bit(a.used,scene.idx)=1 then a.used:=0::bit(100); end if;
       a.used:=set_bit(a.used,scene.idx,1);
       a.rare_used:=a.rare_used or scene.rare;
       score:=score+substr(scene.qualities,pick,1)::int;
       info:=info||jsonb_build_array(jsonb_build_array(scene.id,pick));
     end loop;
     gain:=(case when score<.8*rounds then 20 when score<1.6*rounds then 30 else 50 end)
       +case when aeterna_private.rune_bonus(a.gear,'Sabedoria')>0 then 10 else 0 end;
     if a.echoes<2 and random()<.18 then a.echoes:=a.echoes+1; gain:=gain+10; end if;
     info:=jsonb_build_object('escolhas',info,'pontos',score); drop_rate:=.15;
     if a.trips=10 then notice:='completou dez expedições no dia'; end if;
   elsif mission_weight>0 then
     kind:='missão';
     -- Relato da missão escrita diária, uma por estilo, com vocabulário fechado.
     prompt_no:=case when d<=5 then d when d<=20 then 6+(d-6)%5 else 11+(d-21)%5 end;
     info:=jsonb_build_object('ciclo',1+(d-1)%2,'estilo',a.style,'pergunta',prompt_no,'relato',
       (case a.style
       when 'Bastião' then array[
        'Apoiei a estante com calços.','Sustentei o centro da ponte.','Deslizei a caixa sobre roletes.','Examinei cada dobradiça.','Equilibrei os dois lados.',
        'Mantive a base firme.','Combinei turnos de oficina.','Isolei a área da fissura.','Mantive livre a passagem.','Pedi termos claros para a garantia.',
        'Dividi a tribuna em setores.','Consultei os dois lados da fronteira.','Observei o acesso mais exposto.','Separei horários de chegada.','Propus uma escolha aberta.']
       when 'Sombra' then array[
        'Ocultei a surpresa entre as fitas.','Contornei a faixa de pó.','Girei com a fita bem alta.','Segui a corrente de ar.','Segui o movimento das fitas.',
        'Preferi o caminho discreto.','Devolvi o envelope lacrado.','Ofereci uma troca de registros.','Comparei relatos independentes.','Alternei os tempos da dança.',
        'Guardei o segredo do acordo.','Entrei com meu próprio nome.','Escolhi um único contrato.','Mostrei os registros originais.','Limitei a duração do pacto.']
       when 'Sentinela' then array[
        'Procurei a tinta ainda fresca.','Observei a cor da nuvem.','Aguardei a próxima passagem.','Busquei marcas no musgo.','Alinhei as lentes pela estrela.',
        'Observei a linha de chegada de lado.','Registrei os dois sinais.','Dividi o vale em setores.','Esperei o alvo ficar visível.','Pedi evidências ao fiscal.',
        'Conferi os horários no livro.','Mostrei minhas anotações.','Pedi confirmação à outra torre.','Apresentei as duas versões.','Organizei sinais entre bairros.']
       else array[
        'Reuni as letras por ressonância.','Iluminei os sulcos com magia.','Dissipei o excesso de energia.','Testei um prisma por vez.','Conjurei um foco de luz.',
        'Projetei as ondas no fundo.','Dissipei a névoa sobre as boias.','Partilhei apenas um trecho.','Interrompi a fonte do feitiço.','Verifiquei o selo do prisma.',
        'Negociei um prazo menor.','Pedi acesso para os demais.','Exigi um registro completo.','Recusei emprestar minha voz.','Conferi os registros da pesquisa.']
       end)[prompt_no]);
     if length(info->>'relato')<12 then raise exception 'relato inválido'; end if;
     a.mission:=true; gain:=50;
     if a.id%5=d%5 then notice:='concluiu a missão escrita'; end if;
   else
     update aeterna_private.autonomous_agents set due=t+interval '1 hour',activity='descanso',last_at=t where id=a.id;
     return false;
   end if;
 end if;
 if drop_rate>0 and random()<drop_rate+.005*aeterna_private.rune_bonus(a.gear,'Fortuna') then
   roll:=random()*100;
   rarity:=case when roll<50 then 0 when roll<77 then 1 when roll<92 then 2 when roll<98 then 3 when roll<99.8 then 4 else 5 end;
   item:=(array['Fúria','Guardião','Fortuna','Sabedoria','Vitalidade','Abissal','Divindade'])[1+floor(random()*7)::int];
   rune:=jsonb_build_object('type',item,'rarity',rarity,'instanceId',gen_random_uuid());
   a.gear:=jsonb_set(a.gear,'{runeInventory}',(a.gear->'runeInventory')||jsonb_build_array(rune));
   -- O inventário completo é o registro de drops no diário da Era. Como as
   -- preferências são fixas, basta comparar as duas melhores com a nova.
   select jsonb_build_object('runeInventory',jsonb_agg(r),'equippedRunes',jsonb_agg(r->'instanceId')) into a.gear from (
     select r from jsonb_array_elements(a.gear->'runeInventory') r
     order by (25*(1<<(r->>'rarity')::int)+case when r->>'type'=any(a.preferences) then 55
       when r->>'type'='Guardião' then (w[4]+w[1])/4 else 0 end) desc,r->>'instanceId' limit 2
   ) best;
   info:=coalesce(info,'{}')||jsonb_build_object('runa',rune);
   if rarity>=2 then notice:='encontrou uma runa de '||item; end if;
 end if;
 if first_today and d in (6,21,45) then notice:='alcançou '||case d when 6 then 'a Juventude' when 21 then 'a Maioridade' else 'o Limiar' end; end if;
 insert into aeterna_private.autonomous_actions values(a.id,date_bin('15 minutes',t,'2000-01-01'),d,kind,gain,info,notice);
 update aeterna_private.autonomous_agents set steps=a.steps+gain,day=d,charges=a.charges,recharge=a.recharge,
   used=a.used,rare_used=a.rare_used,trips=a.trips,echoes=a.echoes,farms=a.farms,collecting=a.collecting,gear=a.gear,mission=a.mission,
   activity=kind,last_at=t,due=coalesce(a.collecting,t+make_interval(mins=>15+(100-w[5])/2+floor(random()*w[4])::int))
   where id=a.id;
 return true;
end $function$
;
CREATE OR REPLACE FUNCTION aeterna_private.agent_profiles()
 RETURNS SETOF jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select jsonb_build_object('code',a.code,'agent',true,'name',a.name,'creatureId',a.persona,
   'style',a.style,'personality',a.personality,'defenses',a.defenses,'epithet',a.epithet,'steps',a.steps,
   'activity',case when cal.day>=61 then 'repouso' else a.activity end,'last',a.last_at,
   'years',least(72,9+cal.day),
   'protection',(select max(protected_until) from aeterna_private.conflicts where target=a.code and era=cal.era),
   'power',500+20*cal.day+coalesce(g.power,0),'runes',g.runes,
   'history',(select jsonb_agg(h) from (select day,activity,points from aeterna_private.autonomous_actions
       where agent=a.id order by slot desc limit 3) h))
 from aeterna_private.autonomous_agents a cross join aeterna_private.calendar_at(now()) cal
 cross join lateral (select sum(25*(1<<(r->>'rarity')::int)) power,
     jsonb_agg(jsonb_build_object('type',r->>'type','rarity',r->'rarity')) runes
     from jsonb_array_elements(a.gear->'runeInventory') r where a.gear->'equippedRunes' ? (r->>'instanceId')) g
 where a.active and cal.era=(select current_era from aeterna_private.world)
$function$
;
CREATE OR REPLACE FUNCTION aeterna_private.agent_tick(t timestamp with time zone DEFAULT now())
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 s aeterna_private.autonomous_settings;
 a aeterna_private.autonomous_agents;
 cal record; qty int:=0;
 cycle_date date:=(t at time zone 'UTC'-interval '10 hours')::date;
 bucket timestamptz:=date_bin('15 minutes',t,'2000-01-01');
begin
 if (select mode from aeterna_private.vigil for share) is distinct from 'live' then return 0; end if;
 if not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0; end if;
 if not pg_try_advisory_xact_lock(7283115) then return 0; end if;
 perform 1 from aeterna_private.world for share;
 select * into s from aeterna_private.autonomous_settings for update;
 if not s.enabled or s.maintenance or s.last_slot>=bucket then return 0; end if;
 select * into cal from aeterna_private.calendar_at(t);
 -- A virada e a recuperação continuam sob responsabilidade do cron da 008/011.
 if cal.era<>(select current_era from aeterna_private.world) then return 0; end if;
 if s.cycle is distinct from cycle_date then s.processed:=0; end if;
 if cal.day<=60 and s.processed<s.quota then
   for a in select * from aeterna_private.autonomous_agents where active and due<=t
     order by due,id limit least(s.batch,s.quota-s.processed) for update skip locked loop
     begin
       if aeterna_private.agent_turn(a,cal.day,t) then qty:=qty+1; end if;
     exception when others then
       s.failures:=s.failures+1; s.last_error:=sqlstate; s.failed_at:=t;
       update aeterna_private.autonomous_agents set due=t+interval '30 minutes' where id=a.id;
     end;
   end loop;
 end if;
 update aeterna_private.autonomous_settings set last_slot=bucket,last_run=t,cycle=cycle_date,
  processed=s.processed+qty,failures=s.failures,last_error=s.last_error,failed_at=s.failed_at;
 return qty;
end $function$
;
CREATE OR REPLACE FUNCTION public.realm_partner(my_code text, other_code text, enabled boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cal record;
begin
 perform aeterna_private.gate('partner');
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  select * into cal from aeterna_private.calendar_at(now());
  perform pg_advisory_xact_lock(7283103);
  if cal.day not between 6 and 60 or exists(select from aeterna_private.presence_rules where code in (my_code,other_code) and legacy_until>now()) or not exists(select from public.chronicles where owner_id=auth.uid() and chronicle_code=my_code)
    or not exists(select from public.chronicles where owner_id is not null and chronicle_code=other_code)
    then raise insufficient_privilege; end if;
  if enabled then
    if (select count(*) from aeterna_private.partners where era=cal.era and actor=my_code)>=3
      then raise exception 'team full'; end if;
    insert into aeterna_private.partners values(cal.era,my_code,other_code) on conflict do nothing;
  else
    delete from aeterna_private.partners where era=cal.era and actor=my_code and target=other_code;
  end if;
end $function$
;
CREATE OR REPLACE FUNCTION aeterna_private.resolve_raid(human uuid, my_code text, other_code text, team_mode boolean, request_id uuid, expected timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  bot aeterna_private.autonomous_agents;
  a public.chronicles;
  b public.chronicles;
  cal record;
  team_ok boolean;
  covered boolean;
  win boolean;
  reward int;
  chance numeric;
  ts timestamptz;
  result jsonb;
begin
  if human is null or my_code=other_code then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  -- Mesma ordem de bloqueio, inclusive em ataques cruzados.
  perform 1 from public.chronicles where chronicle_code in (my_code,other_code) order by chronicle_code for update;
  select * into a from public.chronicles where owner_id=human and chronicle_code=my_code;
  select * into b from public.chronicles where owner_id is not null and chronicle_code=other_code;
  if a.owner_id is null then raise insufficient_privilege; end if;
  if other_code like 'AUT-%' then
    select * into strict bot from aeterna_private.autonomous_agents where code=other_code and active for update;
    b.chronicle_code:=bot.code; b.steps:=bot.steps; b.dados_json:=bot.gear;
  elsif b.owner_id is null or a.owner_id=b.owner_id then raise insufficient_privilege; end if;
  if a.last_seen is distinct from expected then raise serialization_failure; end if;
  ts:=clock_timestamp();
  select * into cal from aeterna_private.calendar_at(ts);
  if cal.era<>(select current_era from aeterna_private.world) or cal.day not between 6 and 60
     or a.real_day<>cal.day or aeterna_private.safe_until(b)>ts
     or exists(select from aeterna_private.presence_rules where code=my_code and legacy_until>ts)
      or coalesce((b.dados_json->>'raptureDay')::int,0)>0
     or coalesce((a.dados_json->>'raptureDay')::int,0)>0
     then raise exception 'protected'; end if;
  if (a.dados_json->'alliance'->>'name' = b.dados_json->'alliance'->>'name')
    or a.dados_json->'alliance'->'members' ? other_code or b.dados_json->'alliance'->'members' ? my_code
    then raise exception 'ally'; end if;
  if exists(select from aeterna_private.partners p join aeterna_private.partners q
      on p.actor=q.target and p.target=q.actor and p.era=q.era
      where p.actor=my_code and p.target=other_code and p.era=cal.era)
    then raise exception 'ally'; end if;
  select exists(select from aeterna_private.partners p join aeterna_private.partners q
    on p.actor=q.target and p.target=q.actor and p.era=q.era
    where p.actor=other_code and p.era=cal.era) into covered;
  select exists(select from aeterna_private.partners p join aeterna_private.partners q
    on p.actor=q.target and p.target=q.actor and p.era=q.era
    join public.chronicles partner on partner.chronicle_code=p.target
    join aeterna_private.unlocked u on u.owner_id=partner.owner_id
    where p.actor=my_code and p.era=cal.era and u.game_seen_at>ts-interval '5 minutes') into team_ok;
  if team_mode and not team_ok then raise exception 'team required'; end if;
  if (select count(*) from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=my_code and team=team_mode)
    >=(case when team_mode then 4 else 3 end) then raise exception 'daily quota'; end if;
  if exists(select from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=other_code and target=my_code)
    then raise exception 'reciprocal'; end if;
  chance:=.65+.02*(case when team_mode then 0 else aeterna_private.rune_bonus(a.dados_json,'Fúria') end)
    +case when team_mode then .05 else 0 end;
  win:=random()<chance;
  reward:=0;
  insert into aeterna_private.conflicts values(request_id,cal.era,cal.day,my_code,other_code,team_mode,win,b.last_seen,reward,ts,
    ts+interval '30 minutes');
  if covered then
    insert into aeterna_private.presence_rules(code,safe_until) values(other_code,ts+interval '90 minutes')
    on conflict(code) do update set safe_until=greatest(aeterna_private.presence_rules.safe_until,excluded.safe_until);
  end if;
  update public.chronicles set steps=steps+reward,raids_won=raids_won+win::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps+reward,'raidsWon',raids_won+win::int,
      case when team_mode then 'teamRaidsToday' else 'soloRaidsToday' end,
      (select count(*) from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=my_code and team=team_mode))
    where chronicle_code=my_code returning jsonb_build_object('last_seen',last_seen,'amount',reward,'won',win,'snapshot',dados_json) into result;
  if bot.id is not null then
    update aeterna_private.autonomous_agents set steps=steps-reward,defenses=defenses+(not win)::int
      where id=bot.id;
  else
  update public.chronicles set steps=steps-reward,defenses_won=defenses_won+(not win)::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps-reward,'defensesWon',defenses_won+(not win)::int)
    where chronicle_code=other_code;
  end if;
  return result;
end $function$
;
CREATE OR REPLACE FUNCTION public.legacy_play(request jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid:=auth.uid(); act text:=request->>'action'; g int:=(request->>'game')::int;
 l int:=(request->>'level')::int; ts timestamptz; today date; cal record;
 c public.chronicles; p aeterna_private.legacies; amount int:=0; prize int; paid_today int;
 won boolean:=false; result jsonb:='{}';
begin
 if act is null or act not in ('start','finish') or g is null or g not between 1 and 3
   or u is null or octet_length(request::text)>10000 then raise exception 'invalid request';end if;
 perform aeterna_private.gate(act);
 perform 1 from aeterna_private.world for share;
 -- Serializa também vitórias simultâneas em jogos diferentes e créditos do Pulso.
 select * into strict c from public.chronicles where owner_id=u for update;
 ts:=clock_timestamp();today:=(ts at time zone 'UTC'-interval '10 hours')::date;
 select * into cal from aeterna_private.calendar_at(ts);
 if c.chronicle_code is distinct from request->>'code' or cal.era is distinct from (request->>'era')::int
    or cal.era<>(select current_era from aeterna_private.world)
    or c.last_seen is distinct from (request->>'expected')::timestamptz then
   raise sqlstate 'PT409' using message='STALE_STATE';
 end if;
 insert into aeterna_private.legacies(owner_id,game,era,code,cycle) values(u,g,cal.era,c.chronicle_code,today)
   on conflict do nothing;
 select * into strict p from aeterna_private.legacies where owner_id=u and game=g for update;
 if p.era<>cal.era or p.code<>c.chronicle_code then
   p.era:=cal.era;p.code:=c.chronicle_code;p.floor_level:=0;p.token:=null;p.available:=null;p.wins:=0;p.paid:=0;
 end if;
 if p.cycle<>today then p.cycle:=today;p.wins:=0;p.paid:=0;end if;
 select coalesce(sum(paid),0) into paid_today from aeterna_private.legacies
   where owner_id=u and cycle=today and era=cal.era;
 if act='start' then
   if l is null or l not between 1 and 5 or cal.day>=61 or p.wins>=10
     or paid_today+(array[5,8,12,16,20])[l]>200 or ts<p.available
     or (p.token is not null and ts<p.deadline+interval '150 seconds') then raise exception 'unavailable';end if;
   if exists(select from aeterna_private.legacies where owner_id=u and era=cal.era and token is not null and deadline>ts)
      then raise exception 'in progress';end if;
   p.level:=l;p.token:=gen_random_uuid();p.started:=ts;
   p.deadline:=ts+make_interval(secs=>case when g=3 then 135-15*l else (case when g=1 then 50 else 65 end)-5*l end);
   p.board:=aeterna_private.legacy_board(g,l);
   result:=jsonb_build_object('board',p.board,'token',p.token,'deadline',p.deadline);
 else
   if p.token is null or p.token is distinct from (request->>'token')::uuid then
     raise sqlstate 'PT409' using message='CLOSED';
   end if;
   prize:=(array[5,8,12,16,20])[p.level];
   if ts<p.deadline and cal.day<61 and p.wins<10 and paid_today+prize<=200 then
     won:=aeterna_private.legacy_win(g,p.level,p.board,request->'moves',floor(extract(epoch from ts-p.started)*1000)::int);
   end if;
   if won then
     amount:=prize;p.wins:=p.wins+1;p.paid:=p.paid+amount;
     p.available:=ts+make_interval(mins=>case when g=1 then 3 else 5 end);
     update public.chronicles set steps=steps+amount,last_seen=ts,
       dados_json=jsonb_set(dados_json,'{steps}',to_jsonb(steps+amount)) where owner_id=u returning * into c;
   else p.available:=least(ts,p.deadline)+interval '150 seconds';end if;
   p.token:=null;p.board:=null;
 end if;
 update aeterna_private.legacies set era=p.era,code=p.code,cycle=p.cycle,wins=p.wins,paid=p.paid,
  level=p.level,started=p.started,deadline=p.deadline,available=p.available,board=p.board,token=p.token,
  floor_level=p.floor_level where owner_id=u and game=g;
 return result||jsonb_build_object('amount',amount,'last_seen',c.last_seen,
   'activities',aeterna_private.activity_state(u,cal.era,ts));
end $function$
;
CREATE OR REPLACE FUNCTION wealth.score(a wealth.homes, b wealth.homes, offense boolean)
 RETURNS numeric
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare gear jsonb; bonus numeric;counter numeric;def numeric;r rules;years int;
begin
 select * into r from rules;
 if a.owner_id is null then select x.gear,x.day into gear,years from aeterna_private.autonomous_agents x where x.code=a.code and active;
 else select c.dados_json,least(18,floor((round(c.real_day*6570.0/59)+coalesce((c.dados_json->>'bonusGameDays')::int,0))/365)::int) into gear,years from public.chronicles c where c.owner_id=a.owner_id;end if;
 if gear is null then raise exception 'Ausente';end if;
 select coalesce(sum(value),0) into bonus from places join catalog on item=id where h=a.id and kind='gear'
   and places.slot is not null and effect in (case when offense then 'attack' else 'defense' end,case when offense then 'speed' else 'focus' end);
 select coalesce(max(value),0) into counter from places join catalog on item=id where h=b.id and kind='counter' and effect=a.style;
 select coalesce(sum(a.forts[i]*r.fort),0) into def from unnest(a.armed) i where i<>4;
 return least(years,18)+bonus+case when offense then 0 else def end+
  aeterna_private.rune_bonus(gear,case when offense then 'Fúria' else 'Guardião' end)*3+
  (case when r.weakness->>b.style=a.style then r.skill else r.skill/2 end)*(1-counter/100.0);
end$function$
;
CREATE OR REPLACE FUNCTION wealth.map_profile(z wealth.homes, a wealth.homes, d integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select jsonb_build_object('id',z.id,'code',z.code,'name',coalesce(c.player_name,bot.name,z.nickname),'people',coalesce(c.creature_id,bot.persona,z.people),
 'style',coalesce(c.style,bot.style,z.style),'power',coalesce((select power from public.world_profiles() where code=z.code),(select (j->>'power')::int from aeterna_private.agent_profiles() j where j->>'code'=z.code),0),
 'phase',case when c.is_divo then 'Divo' when c.is_eternal then 'Etéreo' when d<=5 then 'Infância' when d<=60 then 'Juventude' else 'Arrebatamento' end,
 'titles',coalesce(c.dados_json->'unlockedTitles','[]'::jsonb),'alliance',exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=z.code and p.era=z.era),
 'relation',case when z.id=a.id then 'self' when d<=5 then 'protected' when exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=z.code and p.era=z.era) then 'ally' when exists(select from aeterna_private.conflicts f where f.era=z.era and ((f.actor=a.code and f.target=z.code) or (f.actor=z.code and f.target=a.code))) then 'rival' else 'neutral' end)
 from (select 1) seed left join public.chronicles c on c.owner_id=z.owner_id and c.chronicle_code=z.code
 left join aeterna_private.autonomous_agents bot on bot.code=z.code and bot.active
$function$
;
CREATE OR REPLACE FUNCTION public.riches(req jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare
 a homes;b homes;r rules;cal record;t timestamptz;act text:=req->>'op';k text:=req->>'item';
 n int:=coalesce((req->>'qty')::int,1);i bigint:=(req->>'id')::bigint;
 reply jsonb;view_name text:=req->>'view';admin_ok boolean:=false;price int;
begin
 perform aeterna_private.gate('wealth');
 select * into strict r from rules;
 if r.enabled is not true then raise exception 'Riquezas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 t:=clock_timestamp();
 select * into cal from aeterna_private.calendar_at(t);
 if cal.era<>(select current_era from aeterna_private.world) then raise exception 'Troca de Era';end if;
 if not exists(select from homes where era=cal.era and owner_id=auth.uid()) or view_name='map' then perform sync_homes(cal.era);end if;
 select z.* into strict a from homes z join public.chronicles c on z.owner_id=c.owner_id and z.code=c.chronicle_code where z.owner_id=auth.uid() and z.era=cal.era for update of z;
 perform resolve(t);
 if act is distinct from 'read' then
   if (req->>'home')::bigint is distinct from a.id or (req->>'rev')::bigint is distinct from a.revision then raise exception 'Estado desatualizado';end if;
   update homes set revision=revision+1 where id=a.id;
 end if;
 if act='read' then null;
 elsif act='collect' then perform send_cart(a.id,k,n,req->>'boost');
 elsif act='depot' and a.depot<4 then
   perform put(a.id,'wood',-r.store_cost[a.depot+1]);update homes set depot=depot+1 where id=a.id;
 elsif act='home' and a.home<4 then
   declare cost record; begin
 if r.capacity[a.depot] < (select sum(value::int) from jsonb_each_text(home_recipes()->(a.home+1)::text)) then raise exception 'Amplie o Armazém primeiro'; end if;
 for cost in select key,value from jsonb_each_text(home_recipes()->(a.home+1)::text) order by key loop perform put(a.id,cost.key,-cost.value::int); end loop;
 update homes set home=home+1 where id=a.id; end;
 elsif act in ('craft','recycle') then perform produce(a.id,k,act='recycle');
 elsif act='discard' then
   if n is null or n<1 or not exists(select from catalog where id=k and kind in ('material','decor','aspect','use')) or (k='seal' and a.seal) then raise exception 'Item não pode ser descartado';end if;
   if free_qty(a.id,k)<n then raise exception 'Retire os itens equipados e confira a quantidade livre antes de descartar';end if;
   perform put(a.id,k,-n);
 elsif act='place' then perform place(a.id,k,req->>'slot');
 elsif act='move' then
   if i not between 1 and r.slots[a.home] or n not between 1 and r.slots[a.home] or i is null then raise exception 'Espaço inválido';end if;
   update places set slot='swap' where h=a.id and slot='d'||i;
   update places set slot='d'||i where h=a.id and slot='d'||n;
   update places set slot='d'||n where h=a.id and slot='swap';
 elsif act='fort' and n between 1 and 4 and a.forts[n]<4 then
   perform put(a.id,'rock',-r.defense_cost[a.forts[n]+1]);update homes set forts[n]=forts[n]+1 where id=a.id;
 elsif act='arm' and n between 1 and 4 and a.forts[n]>0 then
   if n=any(a.armed) then update homes set armed=array_remove(armed,n) where id=a.id;
   elsif cardinality(a.armed)<2 then update homes set armed=array_append(armed,n) where id=a.id;
   else raise exception 'Duas defesas já equipadas';end if;
 elsif act='shop' and r.shop then
   if k in ('small','large','aegis') and not r.war then raise exception 'Proteções aguardam liberação das invasões';end if;
   select c.price into strict price from catalog c where id=k and c.price>0 and k<>'seal';
   if n not between 1 and 100 or (n<>1 and not exists(select from catalog where id=k and kind='material')) then raise exception 'Quantidade inválida';end if;
   if a.gold<price*n then raise exception 'Áureos insuficientes';end if;
   perform put(a.id,k,n*(select lot from catalog where id=k));
   update homes set gold=gold-price*n where id=a.id;
 elsif act='use' and k='caravan' then
   if a.caravan_until>t then raise exception 'Caravana já está ativa';end if;
   perform put(a.id,k,-1);update homes set caravan_until=t+interval '24 hours' where id=a.id;
 elsif act='use' and (r.war or (k='cloak' and r.scouting)) then perform activate(a,k,t);
 elsif act='sell' and r.market then perform sell(a.id,k,n,(req->>'price')::int);
 elsif act='cancel' then update orders set qty=0 where id=i and h=a.id;
 elsif act='buy' and r.market then perform buy(a.id,i,n);
 elsif ((act='scout' and r.scouting) or (act='invade' and r.war)) and cal.day between 6 and 60 then
   select * into strict b from homes where id=i and era=a.era and id<>a.id for update;
   if exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era
     where p.actor=a.code and p.target=b.code and p.era=a.era) then raise exception 'Aliado';end if;
   if act='scout' then perform scout(a,b,t);else reply:=invade(a,b,t);end if;
 elsif act in ('say','report','mute','hide','ban') and r.chat and cal.day>5 then perform speak(a,act,i,req->>'body',t);
 elsif act='unmute' and r.chat then delete from muted where h=a.id and other=i;
 else raise exception 'Operação bloqueada';end if;
 perform flush(a.id);
 select * into a from homes where id=a.id;
 admin_ok:=coalesce(public.asc_admin(),false);
 return jsonb_build_object('me',to_jsonb(a)-'owner_id','day',cal.day,'room',room(a.id),'visual',habitat_visual(a.id,t),'result',reply,
 'rules',case when req->>'init'='yes' then (to_jsonb(r)-'words')||jsonb_build_object('home_recipes',home_recipes(),'aureos_packs',jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5),jsonb_build_object('name','Algibeira de Áureos','gold',750,'brl',15),jsonb_build_object('name','Baú de Áureos','gold',1500,'brl',30),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',55),jsonb_build_object('name','Tesouro de Amaravati','gold',5000,'brl',100))) end,
 'catalog',case when req->>'init'='yes' then (select jsonb_object_agg(c.id,to_jsonb(c)) from catalog c) end,
 'stock',(select jsonb_object_agg(item,jsonb_build_array(qty,waiting,free_qty(h,item))) from stock where h=a.id),
 'places',(select jsonb_object_agg(slot,item) from places where h=a.id),
 'trips',(select jsonb_agg(x) from trips x where h=a.id),
 'notices',(select jsonb_agg(u) from (select at,body from notices where h=a.id order by id desc limit 6) u),
 'people',case when view_name='map' then (select jsonb_agg(wealth.map_profile(z,a,cal.day)) from homes z where z.era=a.era and (exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code) or exists(select from aeterna_private.autonomous_agents bot where bot.code=z.code and bot.active))) end,
 'birds',case when view_name='map' then (select jsonb_agg(u) from (select id,target,bird,arrival,ready,report from ravens where h=a.id and arrival>t-interval '24 hours' order by id desc) u) end,
 'orders',case when view_name='market' and r.market then (select jsonb_agg(o order by o.id) from orders o join homes z on o.h=z.id where z.era=a.era and o.expires>t and o.qty>0) end,
 'admin',admin_ok,'muted',(select jsonb_agg(other) from muted where h=a.id),
 'messages',case when view_name='chat' and r.chat and cal.day>5 then (select jsonb_agg(u order by u.id) from
   (select m.id,z.nickname,m.body,m.at,case when admin_ok then (select count(*) from reports where msg=m.id) end flags
   from messages m join homes z on m.h=z.id where z.era=a.era and m.at>=t-interval '7 days' and not m.hidden
   and not exists(select from muted where h=a.id and other=m.h) order by m.id desc limit 50) u) end);
end$function$
;
CREATE OR REPLACE FUNCTION wealth.chronicle_rewards()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare j jsonb:=coalesce(new.dados_json,'{}'); o jsonb; d int; daykey text; k text; n int; p int; cap int; item jsonb; olditem jsonb; active jsonb;
begin
 if new.owner_id is null then return new;end if;
 select day into d from aeterna_private.calendar_at(now());
 daykey:=d::text||':';
 if tg_op='INSERT' then
   if new.steps=120 then perform earn(new.chronicle_code,'pioneer',12);end if;
   return new;
 end if;
 if old.owner_id is distinct from new.owner_id or new.chronicle_code is distinct from old.chronicle_code then return new;end if;
 o:=coalesce(old.dados_json,'{}');
 if d<=60 then
   if coalesce((j->>'expeditionsTotal')::int,0)=coalesce((o->>'expeditionsTotal')::int,0)+1
     and o#>>'{expeditionActive,id}' is not null and j#>>'{expeditionHistory,0,id}'=o#>>'{expeditionActive,id}' then
     p:=case j#>>'{expeditionHistory,0,outcome}' when 'ceiling' then 50 when 'standard' then 30 else 20 end;
     if aeterna_private.rune_bonus(o,'Sabedoria')>0 then p:=p+10;end if;
     if coalesce((j#>>'{p22,echoCount}')::int,0) between 1 and 2 and j#>>'{p22,echoKey}'=j->>'dailyResetKey'
        and (j#>>'{p22,echoKey}' is distinct from o#>>'{p22,echoKey}' or coalesce((j#>>'{p22,echoCount}')::int,0)=coalesce((o#>>'{p22,echoCount}')::int,0)+1) then p:=p+10;end if;
     perform earn(new.chronicle_code,'exp:'||(j->>'expeditionsTotal'),p::numeric/10);
   end if;
   if o#>>'{farmActive,startedAt}' is not null and j#>>'{farmActive,startedAt}' is null
     and (o#>>'{farmActive,endsAt}')::bigint<=extract(epoch from clock_timestamp())*1000
     and coalesce((o->>'farmSessionsToday')::int,0) between 1 and 4 then
     perform earn(new.chronicle_code,daykey||'farm:'||(o->>'farmSessionsToday'),1);
   end if;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedDaily','[]')) where value ~ '^c[0-2]_(b|s|se|a)[12]$' loop
     if left(k,2)='c'||(((d-1)%2)+1)::text and (not (coalesce(o->'completedDaily','[]') ? k) or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
       if right(k,1)='2' and substring(k from 4 for length(k)-4)=(case new.style when 'Bastião' then 'b' when 'Sombra' then 's' when 'Sentinela' then 'se' else 'a' end) then
         perform earn(new.chronicle_code,daykey||'daily:'||k,5);
       end if;
     end if;
   end loop;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedRare','[]')) where value ~ '^r[1-6]$' loop
     n:=right(k,1)::int;
     if d>=(array[10,18,28,40,48,56])[n] and not(coalesce(o->'completedRare','[]') ? k) then perform earn(new.chronicle_code,'rare:'||k,(array[10,15,20,25,30,35])[n]);end if;
   end loop;
   if d between 45 and 60 and jsonb_array_length(coalesce(j->'apprentices','[]'))>jsonb_array_length(coalesce(o->'apprentices','[]')) then
     perform earn(new.chronicle_code,'apprentice:'||least(2,jsonb_array_length(j->'apprentices')),1.5);
   end if;
   if j->>'familyBonusToday'='true' and (o->>'familyBonusToday' is distinct from 'true' or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
     perform earn(new.chronicle_code,daykey||'family',3);
   end if;
 end if;
 for n in select distinct value::int from jsonb_array_elements_text(coalesce(j->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' loop
   if n between 11 and least(new.years,72) and not(coalesce(o->'celebratedBirthdays','[]') @> jsonb_build_array(n)) then perform earn(new.chronicle_code,'birthday:'||n,5);end if;
 end loop;
 if d=63 and j->>'eraBonusClaimed'='true' and o->>'eraBonusClaimed' is distinct from 'true' then perform earn(new.chronicle_code,'era_blessing',50);end if;
 for item in select value from jsonb_array_elements(coalesce(j->'chestItems','[]')) where value->>'type'='steps_100' and value->>'used'='true' loop
   select value into olditem from jsonb_array_elements(coalesce(o->'chestItems','[]')) where value->>'id'=item->>'id' limit 1;
   if olditem is not null and olditem->>'used' is distinct from 'true' then perform earn(new.chronicle_code,'gift:'||(item->>'id'),10);end if;
 end loop;
 if d between 61 and 63 then
   n:=d-60;
   if j->'raptureCompletedDays' @> jsonb_build_array(n) and not(coalesce(o->'raptureCompletedDays','[]') @> jsonb_build_array(n)) and o#>>'{raptureTrial,start}' is not null then
     p:=case j->'raptureResults'->n::text->>'tier' when '2' then 300 when '1' then 200 else 150 end;
     if j->'raptureResults'->n::text->>'vowOK'='false' then p:=150;
     elsif p=300 and o#>>'{raptureTrial,vow}' in ('silence','precision') and j->'raptureResults'->n::text->>'vowOK'='true' then p:=345;end if;
     perform earn(new.chronicle_code,'trial:'||n,p::numeric/10);
   end if;
   active:=o#>'{p21,session}';k:=active->>'k';
   if k in ('fenda','espectro','ancestral','oraculo') and j#>>'{p21,session,k}' is null and j#>>'{p21,key}'=o#>>'{p21,key}' then
     n:=coalesce((o->'p21'->'counts'->>k)::int,0);
     if n between 1 and (case when k in ('fenda','espectro') then 3 else 1 end) then
       p:=least(case k when 'ancestral' then 50 when 'oraculo' then 30 else 60 end,greatest(0,new.steps-old.steps));
       perform earn(new.chronicle_code,daykey||'eternal:'||k||':'||n,p::numeric/10);
     end if;
   end if;
 end if;
 return new;
end$function$
;
CREATE OR REPLACE FUNCTION public.asc_scan()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r record;
  j jsonb;
  reasons text[];
  reason_text text;
  exp_count int;
  rune_count int;
  item_count int;
  max_steps int;
begin
 if (select mode from aeterna_private.vigil for share)='maintenance' then return; end if;
  for r in select b.*,c.dados_json::jsonb as snapshot,c.real_day as d,c.years,
    c.steps as current_steps,c.raids_won+c.defenses_won as wins,c.chronicle_code
    from public.chronicles c left join public.asc_baseline b on b.code=c.chronicle_code
    where c.owner_id is not null loop
    begin
      j:=r.snapshot;
      exp_count:=coalesce((j->>'expeditionsTotal')::int,0);
      rune_count:=coalesce(jsonb_array_length(j->'runeInventory'),0);
      item_count:=coalesce(jsonb_array_length(j->'chestItems'),0);
      -- 10 expedições (38/19 + 3), 4 coletas, 2 ecos, missões,
      -- família, aniversários acumulados, rara, bênção e presentes gratuitos.
      max_steps:=24+
   coalesce((select sum(paid) from aeterna_private.legacies where code=r.chronicle_code and cycle=r.cycle),0)+case when r.d<=60 then
        10*70+4*10+105+30+
        (select coalesce(sum(case v when 'r1' then 320 when 'r2' then 320 when 'r3' then 400 when 'r4' then 400 else 500 end),0)
          from jsonb_array_elements_text(j->'completedRare') v)
        else 853+3*60+3*60+50+30+10 end
        +(select coalesce(sum(greatest(0,case when x.actor=r.chronicle_code then x.amount else -x.amount end)),0)
          from aeterna_private.conflicts x where (x.actor=r.chronicle_code or x.target=r.chronicle_code)
          and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle)
         +62*50+500+100*(select count(*) from jsonb_array_elements(j->'chestItems') i where i->>'type'='steps_100' and i->>'used'='true')
        +case when r.d=1 then 120 else 0 end;
      reasons:=array_remove(array[
        case when r.current_steps::bigint-r.steps>max_steps or r.current_steps<0 then 'Passos acima do limite' end,
        case when exp_count>least(60,r.d)*10 or exp_count-r.expeditions>10 or (j->>'expeditionsToday')::int>10
          or (j->>'expeditionCharges')::int>case when j->>'part1Version' in ('4','5') then 5 else 10 end or (j->>'farmSessionsToday')::int>4 then 'Expedições ou coletas' end,
        case when r.wins>r.victories+(select count(*) from aeterna_private.conflicts x where (x.actor=r.chronicle_code and x.won or x.target=r.chronicle_code and not x.won) and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle) or ((select day from aeterna_private.calendar_at(now()))<=5 and r.wins>0) or (j->>'soloRaidsToday')::int>3
          or (j->>'teamRaidsToday')::int>4 then 'Vitórias sem conflito' end,
        case when r.d>(select day from aeterna_private.calendar_at(now())) or r.years>73 or (j->>'raptureDay')::int>greatest(0,r.d-60)
          then 'Idade ou fase' end,
        case when rune_count-r.runes>case when r.d<=60 then 14 else 3 end
          or rune_count>exp_count+4*least(r.d,60)+3*greatest(0,r.d-60)
          or jsonb_array_length(j->'equippedRunes')>2
          or exists(select 1 from jsonb_array_elements(j->'runeInventory') x where coalesce(x->>'rarity','') !~ '^[0-5]$')
          then 'Runas' end,
        case when item_count>r.items or exists(select 1 from jsonb_array_elements(j->'chestItems') x
          where coalesce(x->>'type','') not in ('gala_skin','steps_100','potion_45d','shield_1d','shield_3d','rapture_reset'))
          then 'Itens' end,
        case when jsonb_array_length(j->'alliance'->'members')>4 then 'Aliança acima de quatro membros' end
      ],null);
    exception when data_exception then reasons:=array['Dados inconsistentes'];
    end;
    foreach reason_text in array reasons loop
      insert into public.aeterna_security_alerts(kind,subject,asc_key,created_at,chronicle_code,reason,evidence)
        values('asc_progress',concat_ws('/',r.chronicle_code,coalesce(r.cycle::text,'legacy'),reason_text),concat_ws('/',r.chronicle_code,coalesce(r.cycle::text,'legacy'),reason_text),now(),r.chronicle_code,reason_text,
        jsonb_build_object('dia',r.d,'anos',r.years,'passos',r.current_steps,'limite_diario',max_steps,
          'expedicoes',exp_count,'vitorias',r.wins,'runas',rune_count,'itens',item_count,'base',to_jsonb(r)-'snapshot'))
        on conflict(asc_key) do nothing;
    end loop;
  end loop;
end $function$
;
CREATE OR REPLACE FUNCTION wealth.scout(a wealth.homes, b wealth.homes, t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare snap jsonb; d int;
begin
 if exists(select from ravens where h=a.id and ready>t) then raise exception 'Corvo em recarga';end if;
 select day into d from aeterna_private.calendar_at(t);
 select map_profile(b,a,d)||jsonb_build_object('at',t,'visual',habitat_visual(b.id,t),'home',b.home,'armazem',b.depot,'places',coalesce((select jsonb_object_agg(slot,item) from places where h=b.id),'{}'),
 'resources',coalesce((select jsonb_object_agg(item,qty) from stock where h=b.id),'{}'),
 'forts',to_jsonb(b.forts),'armed',to_jsonb(b.armed),'escudo',protection(b.id),'egide',case when b.charges>0 then b.aegis end,
 'years',least(72,9+d),'level',greatest(1,coalesce(least(18,floor((round(d*6570.0/59)+coalesce((c.dados_json->>'bonusGameDays')::int,0))/365)::int),0)+coalesce((c.dados_json->>'expeditionsTotal')::int,0)/25,coalesce((select max(floor_level) from aeterna_private.legacies where code=b.code and era=b.era),0)),
 'runes',coalesce(c.dados_json->'equippedRunes',j->'runes'),'attributes',coalesce(c.dados_json->'attributes','{}'))
 into snap from (select 1) seed left join public.chronicles c on c.owner_id=b.owner_id and c.chronicle_code=b.code
 left join lateral (select x j from aeterna_private.agent_profiles() x where x->>'code'=b.code) bot on true;
 if b.cloak>t then snap:='{"oculto":true}'::jsonb;end if;
 insert into ravens(h,target,bird,arrival,ready,snapshot) values(a.id,b.id,1,t+interval '10 seconds',t+interval '10 minutes',snap);
 if b.owner_id is not null then
   insert into public.wealth_signal(recipient,at,scout_name) values(b.owner_id,t,coalesce((select player_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code),a.nickname));
 end if;
end$function$
;
-- Converter apenas marcos já celebrados (1 -> 11 etc.); evitar qualquer crédito duplicado.
alter table public.chronicles disable trigger aureos_chronicle;
update public.chronicles c set years=least(72,9+real_day),dados_json=jsonb_set(dados_json,'{celebratedBirthdays}',
 coalesce((select jsonb_agg(v order by v) from (select distinct value::int+10 v from jsonb_array_elements_text(coalesce(c.dados_json->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' and value::int between 1 and 18) b),'[]'))
 where owner_id is not null;
alter table public.chronicles enable trigger aureos_chronicle;
notify pgrst,'reload schema';
commit;
