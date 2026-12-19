begin;
set local lock_timeout='5s';

-- Cada evento validado é sorteado no servidor uma única vez, inclusive sem prêmio.
create table wealth.rune_issuance(
 code text not null,event text not null,at timestamptz not null default clock_timestamp(),
 rune jsonb,primary key(code,event)
);
alter table wealth.rune_issuance enable row level security;
revoke all on wealth.rune_issuance from public,anon,authenticated;

create function wealth.issue_rune(code_name text,event_name text,chance numeric,ts bigint) returns jsonb
language plpgsql set search_path=wealth,pg_temp as $$
declare r jsonb;v double precision;rarity int;typ text; inserted int;
begin
 if chance is null or chance<0 or chance>1 or code_name is null or event_name is null then raise exception 'Evento de runa inválido';end if;
 if random()<chance then
   v:=random()*100;
   rarity:=case when v<50 then 0 when v<77 then 1 when v<92 then 2 when v<98 then 3 when v<99.8 then 4 else 5 end;
   typ:=(array['Fúria','Guardião','Fortuna','Sabedoria','Vitalidade','Abissal','Divindade'])[1+floor(random()*7)::int];
   r:=jsonb_build_object('id','runa_'||typ,'name','Runa de '||typ,'type',typ,'rarity',rarity,
      'instanceId','r-srv-'||gen_random_uuid()::text,'obtainedAt',ts);
 end if;
 insert into rune_issuance(code,event,rune) values(code_name,event_name,r) on conflict do nothing;
 get diagnostics inserted=row_count;
 -- Repetir a mesma operação não entrega de novo.
 if inserted=0 then return null;end if;
 return r;
end$$;

create function wealth.authoritative_runes(prior jsonb,draft jsonb,day_no int,fresh boolean,server_ms bigint,previous_ms bigint)
returns jsonb language plpgsql set search_path=wealth,pg_temp as $$
declare
 inv jsonb:=coalesce(prior->'runeInventory','[]');eq jsonb;give jsonb:='[]';r jsonb;
 olde jsonb:=prior->'expeditionActive';newe jsonb:=draft->'expeditionActive';
 oldf jsonb:=prior->'farmActive';newf jsonb:=draft->'farmActive';
 old_id text:=olde->>'id';new_id text:=newe->>'id';code_name text:=draft->>'chronicleCode';
 old_start bigint:=(oldf->>'startedAt')::bigint;new_start bigint:=(newf->>'startedAt')::bigint;
 old_round int;new_round int;rounds int;farm_count int;new_count int;
 delta int:=coalesce((draft->>'expeditionsTotal')::int,0)-coalesce((prior->>'expeditionsTotal')::int,0);
 luck numeric:=coalesce(aeterna_private.rune_bonus(prior,'Fortuna'),0)*.005;
begin
 if jsonb_typeof(inv) is distinct from 'array' then raise exception 'Inventário histórico precisa de revisão';end if;
 if day_no<=60 then
   if new_id is not null then
     if jsonb_typeof(newe->'rounds') is distinct from 'array' or jsonb_typeof(newe->'answers') is distinct from 'array' then raise exception 'Expedição inválida';end if;
     new_round:=(newe->>'round')::int;rounds:=jsonb_array_length(newe->'rounds');
     if new_round is null or new_round not between 0 and rounds or jsonb_array_length(newe->'answers')<>new_round then raise exception 'Progresso de expedição inválido';end if;
     if old_id is null then
       if new_round<>0 or rounds<>(case when day_no<=5 then 3 when day_no<=20 then 4 when day_no<=44 then 5 else 6 end) then raise exception 'Início de expedição inválido';end if;
     else
       old_round:=coalesce((olde->>'round')::int,0);
       if new_id<>old_id or newe->'rounds' is distinct from olde->'rounds' or new_round not between old_round and old_round+1 then raise exception 'Etapa de expedição inválida';end if;
     end if;
   end if;
   if delta=1 then
     if old_id is null or new_id is not null or jsonb_typeof(olde->'rounds') is distinct from 'array'
       or coalesce((olde->>'round')::int,-1)<jsonb_array_length(olde->'rounds')-1 then raise exception 'Expedição não concluída';end if;
     r:=issue_rune(code_name,'exp:'||old_id,.15+luck,server_ms);
     if r is not null and jsonb_array_length(inv)<1024 then inv:=inv||jsonb_build_array(r);give:=give||jsonb_build_array(r);
     else r:=null;end if;
     draft:=jsonb_set(draft,'{expeditionHistory,0,rune}',coalesce(to_jsonb(r->>'name'),'null'::jsonb),true);
   end if;
   farm_count:=case when fresh then (old_start is not null)::int else coalesce((prior->>'farmSessionsToday')::int,0) end;
   new_count:=coalesce((draft->>'farmSessionsToday')::int,0);
   if new_start is not null and old_start is null then
     if new_count<>farm_count+1 or new_count>4 or new_start>server_ms+3000
       or new_start<coalesce(previous_ms,new_start)-30000
       or (newf->>'endsAt')::bigint-new_start is distinct from 150000 then raise exception 'Início de coleta inválido';end if;
   elsif new_count<>farm_count then raise exception 'Contador de coleta inválido';
   elsif new_start is not null and newf is distinct from oldf then raise exception 'Relógio de coleta inválido';
   elsif old_start is not null and new_start is null then
     if (oldf->>'endsAt')::bigint>server_ms+1000 or (oldf->>'endsAt') is null then raise exception 'Coleta ainda em andamento';end if;
     r:=issue_rune(code_name,'farm:'||old_start,.08+luck,server_ms);
     if r is not null and jsonb_array_length(inv)<1024 then inv:=inv||jsonb_build_array(r);give:=give||jsonb_build_array(r);end if;
   end if;
 end if;
 -- Ignora qualquer inventário modificado no cliente. Equipar é a única escolha
 -- permitida e somente IDs do inventário canônico podem ser equipadas.
 if jsonb_typeof(draft->'equippedRunes') is distinct from 'array' then raise exception 'Equipamento inválido';end if;
 select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into eq from (
  select value,min(ord) ord from jsonb_array_elements_text(draft->'equippedRunes') with ordinality x(value,ord)
  where exists(select from jsonb_array_elements(inv) i where i->>'instanceId'=x.value)
  group by value order by min(ord) limit 2
 ) q;
 draft:=draft||jsonb_build_object('runeInventory',inv,'equippedRunes',eq);
 return jsonb_build_object('snapshot',draft,'awarded',give);
end$$;
revoke all on function wealth.issue_rune(text,text,numeric,bigint),wealth.authoritative_runes(jsonb,jsonb,int,boolean,bigint,bigint) from public,anon,authenticated;

create or replace function public.recharge_activity(req jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 c public.chronicles; a wealth.homes; cal record; j jsonb;
 k text:=req->>'item'; amount int; n int; regen int; gained int;
 due bigint; ms bigint; version timestamptz;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 if k is null or k not in ('recharge_1','recharge_2','recharge_5') then raise exception 'Recarga inválida';end if;
 if not exists(select from wealth.rules where enabled and shop) then raise exception 'Recargas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 select * into cal from aeterna_private.calendar_at(clock_timestamp());
 if cal.era is distinct from (select current_era from aeterna_private.world) or cal.day not between 1 and 60 then raise exception 'Recargas indisponíveis nesta fase';end if;
 select * into c from public.chronicles where owner_id=auth.uid() for update;
 if not found or c.last_seen is distinct from (req->>'expected')::timestamptz then raise sqlstate 'PT409' using message='STALE_STATE';end if;
 j:=c.dados_json;
 if j->>'part1Version' is distinct from '7' or j->>'dailyResetKey' is distinct from ((clock_timestamp() at time zone 'UTC'-interval '10 hours')::date)::text then raise exception 'Sincronize sua crônica primeiro';end if;
 if coalesce((j->>'expeditionsToday')::int,0)>=10 then raise exception 'Limite diário de expedições atingido. Nenhum item consumido';end if;
 select * into a from wealth.homes where owner_id=auth.uid() and code=c.chronicle_code and era=cal.era for update;
 if not found or a.id is distinct from (req->>'home')::bigint or a.revision is distinct from (req->>'rev')::bigint then raise exception 'Estado desatualizado';end if;
 select value into strict amount from wealth.catalog where id=k and kind='use';
 n:=(j->>'expeditionCharges')::int; due:=coalesce((j->>'expeditionChargeRegenAt')::bigint,0);
 if n is null or n not between 0 and 5 or (n<5 and due<=0) then raise exception 'Sincronize suas cargas primeiro';end if;
 select 600000-30000*least(5,coalesce(sum(least(3,1+(r->>'rarity')::int)),0)) into regen
 from jsonb_array_elements(j->'runeInventory') r
 where j->'equippedRunes' ? (r->>'instanceId') and r->>'rarity' ~ '^[0-5]$' and r->>'type' in ('Vitalidade','Divindade');
 ms:=floor(extract(epoch from clock_timestamp())*1000);
 if n<5 and due<=ms then
   gained:=1+((ms-due)/regen)::int;
   n:=least(5,n+gained);due:=due+gained*regen;
 end if;
 if n+amount>5 then raise exception 'Não há espaço para todas as cargas. Nenhum item consumido';end if;
 perform wealth.put(a.id,k,-1);
 n:=n+amount;
 if n=5 then due:=0;end if;
 update wealth.homes set revision=revision+1 where id=a.id;
 update public.chronicles set dados_json=j||jsonb_build_object('expeditionCharges',n,'expeditionChargeRegenAt',due),
 last_seen=greatest(clock_timestamp(),c.last_seen+interval '1 millisecond')
 where owner_id=auth.uid() returning last_seen into version;
 return jsonb_build_object('last_seen',version,'charges',n,'due',due);
end$$;
revoke all on function public.recharge_activity(jsonb) from public,anon;
grant execute on function public.recharge_activity(jsonb) to authenticated;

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
  runes_result jsonb;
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
  select 600000-30000*least(5,coalesce(sum(least(3,1+(r->>'rarity')::int)),0)) into regen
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
  if snapshot->>'part1Version' is distinct from '7' or n is null or n<0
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
  runes_result:=wealth.authoritative_runes(j,snapshot,d,fresh,server_ms,case when expected is not null then floor(extract(epoch from expected)*1000)::bigint end);
  snapshot:=runes_result->'snapshot';
  -- Reutiliza validação de inventário, propriedade, versão, PIN e bônus de pioneiro.
  base:=case when expected is null then snapshot||'{"realDay":1,"raptureDay":0}'::jsonb else snapshot end;
  result:=aeterna_private.save_chronicle(base,expected);
  update public.chronicles set real_day=d,
    years=least(72,9+d),
    dados_json=dados_json||jsonb_build_object('realDay',d,'raptureDay',trial)
    where owner_id=auth.uid() and (real_day<>d or years<>least(72,9+d));
  return result||jsonb_build_object('expeditionRune',case when delta=1 then snapshot->'expeditionHistory'->0->'rune' end,'expeditionId',case when delta=1 then previous_id end,'runeInventory',snapshot->'runeInventory','equippedRunes',snapshot->'equippedRunes','awardedRunes',runes_result->'awarded','aureos',coalesce((select gold from wealth.homes where owner_id=auth.uid() and era=e),0));
exception when serialization_failure then raise sqlstate 'PT409' using message='STALE_STATE';
end $function$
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
          or (j->>'expeditionCharges')::int>case when j->>'part1Version' in ('4','5','6','7') then 5 else 10 end or (j->>'farmSessionsToday')::int>4 then 'Expedições ou coletas' end,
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

commit;
