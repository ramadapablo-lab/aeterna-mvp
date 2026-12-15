begin;
-- Confirmar colunas obrigatórias do scanner preexistente em homologação.
create table if not exists public.aeterna_security_alerts (
  id bigint generated always as identity primary key,
  kind text not null,
  subject text not null,
  details jsonb not null default '{}'::jsonb,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  resolved_at timestamptz
);
alter table public.aeterna_security_alerts
  add column if not exists created_at timestamptz default now(),
  add column if not exists chronicle_code text,
  add column if not exists reason text,
  add column if not exists evidence jsonb,
  add column if not exists asc_key text;
create unique index asc_alert_once on public.aeterna_security_alerts(asc_key);
alter table public.aeterna_security_alerts enable row level security;
revoke all on public.aeterna_security_alerts from public, anon, authenticated;
grant select on public.aeterna_security_alerts to authenticated;
create policy asc_alert_admin on public.aeterna_security_alerts as restrictive for select to authenticated using(public.asc_admin());
create policy asc_alert_read on public.aeterna_security_alerts for select to authenticated using(public.asc_admin());

-- Base diária fixa. Fracionar os ganhos em vários saves não reinicia os limites.
create table public.asc_baseline(
  code text primary key, cycle date not null, first_day int not null,
  steps int, expeditions int, runes int, items int, victories int
);
revoke all on public.asc_baseline from public,anon,authenticated;
alter table public.asc_baseline enable row level security;

create function public.asc_capture() returns trigger language plpgsql security definer set search_path='' as $$
declare
  j jsonb:=coalesce(old.dados_json::jsonb,'{}');
  cycle_day date:=(now() at time zone 'UTC'-interval '10 hours')::date;
  previous_day date:=(old.last_seen at time zone 'UTC'-interval '10 hours')::date;
begin
  insert into public.asc_baseline values(
    new.chronicle_code,cycle_day,
    least(63,coalesce(old.real_day,1)+greatest(0,cycle_day-previous_day)),
    coalesce(old.steps,0),coalesce((j->>'expeditionsTotal')::int,0),
    coalesce(jsonb_array_length(j->'runeInventory'),0),coalesce(jsonb_array_length(j->'chestItems'),1),
    coalesce(old.raids_won,0)+coalesce(old.defenses_won,0))
  on conflict(code) do update set cycle=excluded.cycle, first_day=excluded.first_day,
    steps=excluded.steps,expeditions=excluded.expeditions,runes=excluded.runes,
    items=excluded.items,victories=excluded.victories
  where public.asc_baseline.cycle<excluded.cycle;
  return new;
end $$;
create trigger asc_before_save before insert or update of dados_json on public.chronicles
  for each row execute function public.asc_capture();

create function public.asc_scan() returns void language plpgsql security definer set search_path='' as $$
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
      -- 7 expedições (48/24 + 3), 4 coletas, 2 ecos, missões,
      -- família, aniversários acumulados, rara, bênção e presentes gratuitos.
      max_steps:=case when r.d<=55 then
        7*(case when r.d<=10 then 51 else 27 end)+4*8+2*8+105+15+500
        else 449+3*60+3*60+50+30+10 end
        +18*25+50+100*(select count(*) from jsonb_array_elements(j->'chestItems') i where i->>'type'='steps_100' and i->>'used'='true')
        +case when r.d=1 then 120 else 0 end;
      reasons:=array_remove(array[
        case when r.current_steps::bigint-r.steps>max_steps or r.current_steps<0 then 'Passos acima do limite' end,
        case when exp_count>least(55,r.d)*7 or exp_count-r.expeditions>7 or (j->>'expeditionsToday')::int>7
          or (j->>'expeditionCharges')::int>3 or (j->>'farmSessionsToday')::int>4 then 'Expedições ou coletas' end,
        case when r.wins>r.victories or (r.d<=10 and r.wins>0) or (j->>'soloRaidsToday')::int>3
          or (j->>'teamRaidsToday')::int>4 then 'Vitórias durante suspensão' end,
        case when r.d>r.first_day or r.years>18 or (j->>'raptureDay')::int>greatest(0,r.d-55)
          then 'Idade ou fase' end,
        case when rune_count-r.runes>case when r.d<=55 then 11 else 3 end
          or rune_count>exp_count+4*least(r.d,55)+3*greatest(0,r.d-55)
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
commit;
