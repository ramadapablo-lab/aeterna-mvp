begin;
create or replace function public.asc_scan() returns void language plpgsql security definer set search_path='' as $$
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
      max_steps:=24+case when r.d<=59 then
        10*(case when r.d<=5 then 41 else 22 end)+4*8+2*8+105+15+
        (select coalesce(sum(case v when 'r1' then 320 when 'r2' then 320 when 'r3' then 400 when 'r4' then 400 else 500 end),0)
          from jsonb_array_elements_text(j->'completedRare') v)
        else 853+3*60+3*60+50+30+10 end
        +(select coalesce(sum(greatest(0,case when x.actor=r.chronicle_code then x.amount else -x.amount end)),0)
          from aeterna_private.conflicts x where (x.actor=r.chronicle_code or x.target=r.chronicle_code)
          and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle)
        +18*25+50+100*(select count(*) from jsonb_array_elements(j->'chestItems') i where i->>'type'='steps_100' and i->>'used'='true')
        +case when r.d=1 then 120 else 0 end;
      reasons:=array_remove(array[
        case when r.current_steps::bigint-r.steps>max_steps or r.current_steps<0 then 'Passos acima do limite' end,
        case when exp_count>least(59,r.d)*10 or exp_count-r.expeditions>10 or (j->>'expeditionsToday')::int>10
          or (j->>'expeditionCharges')::int>case when j->>'part1Version'='4' then 5 else 10 end or (j->>'farmSessionsToday')::int>4 then 'Expedições ou coletas' end,
        case when r.wins>r.victories+(select count(*) from aeterna_private.conflicts x where (x.actor=r.chronicle_code and x.won or x.target=r.chronicle_code and not x.won) and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle) or ((select day from aeterna_private.calendar_at(now()))<=5 and r.wins>0) or (j->>'soloRaidsToday')::int>3
          or (j->>'teamRaidsToday')::int>4 then 'Vitórias sem conflito' end,
        case when r.d>(select day from aeterna_private.calendar_at(now())) or r.years>18 or (j->>'raptureDay')::int>greatest(0,r.d-59)
          then 'Idade ou fase' end,
        case when rune_count-r.runes>case when r.d<=59 then 14 else 3 end
          or rune_count>exp_count+4*least(r.d,59)+3*greatest(0,r.d-59)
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
end $$;
create or replace function public.save_world(snapshot jsonb,expected timestamptz,world_era int)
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
  prev_charges:=case when fresh then 5-(previous_id is not null)::int
    else least(5,coalesce((j->>'expeditionCharges')::int,0)) end;
  due:=case when fresh or prev_charges=5 then 0 else coalesce((j->>'expeditionChargeRegenAt')::bigint,0) end;
  select 600000-30000*least(6,coalesce(sum(least(3,1+(r->>'rarity')::int)),0)) into regen
    from jsonb_array_elements(j->'runeInventory') r
    where j->'equippedRunes' ? (r->>'instanceId') and r->>'rarity' ~ '^[0-5]$'
      and r->>'type' in ('Vitalidade','Divindade');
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
  if snapshot->>'part1Version' is distinct from '4' or n is null or n<0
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
    years=least(18,floor((round(d*6570.0/59)+coalesce((snapshot->>'bonusGameDays')::int,0))/365)::int),
    dados_json=dados_json||jsonb_build_object('realDay',d,'raptureDay',trial)
    where owner_id=auth.uid() and (real_day<>d or years<>least(18,floor((round(d*6570.0/59)+coalesce((snapshot->>'bonusGameDays')::int,0))/365)::int));
  return result;
end $$;
commit;
