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
      max_steps:=case when r.d<=59 then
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
          or (j->>'expeditionCharges')::int>10 or (j->>'farmSessionsToday')::int>4 then 'Expedições ou coletas' end,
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
revoke all on function public.asc_capture(),public.asc_scan() from public,anon,authenticated;


create or replace function aeterna_private.realm_phase(c public.chronicles) returns text
language sql immutable set search_path='' as $$
 select case when c.is_eternal then 'eterno' when c.real_day>=60 then 'arrebatamento'
 when c.real_day>=45 then 'limiar' when c.real_day>=21 then 'maioridade'
 when c.real_day>=6 then 'juventude' end
$$;

create or replace function aeterna_private.record_realm_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  phase text;
begin
  if new.owner_id is null then
    if old.owner_id is not null and new.is_eternal then
      insert into aeterna_private.realm_events values(new.chronicle_code,case when new.is_divo then 'divo' else 'eterno' end,now()) on conflict do nothing;
    end if;
    return new;
  end if;
  if tg_op='INSERT' or old.owner_id is null then
    insert into aeterna_private.realm_events values(new.chronicle_code,'entrada',now())
    on conflict do nothing;
    return new;
  end if;
  phase := aeterna_private.realm_phase(new);
  if phase is not null and phase is distinct from aeterna_private.realm_phase(old) then
    insert into aeterna_private.realm_events values(new.chronicle_code,phase,now()) on conflict do nothing;
  end if;
  if new.rares_completed>coalesce(old.rares_completed,0) then
    insert into aeterna_private.realm_events values(new.chronicle_code,'rara-'||new.rares_completed,now()) on conflict do nothing;
  end if;
  return new;
end $$;
create or replace function public.recent_realm_events() returns table(player_name text,milestone text,occurred_at timestamptz)
language sql stable security definer set search_path='' as $$
  select p.player_name::text,e.milestone,e.occurred_at
  from aeterna_private.realm_events e join public.chronicles p on p.chronicle_code=e.code
  where (select public.pin_ready()) and (p.owner_id is not null or exists(select from aeterna_private.finalists f where f.code=e.code))
  order by e.occurred_at desc,e.milestone,e.code limit 15
$$;
commit;
