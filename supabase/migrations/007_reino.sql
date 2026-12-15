begin;
create table aeterna_private.realm_events (
  code text references public.chronicles(chronicle_code) on delete cascade on update cascade,
  milestone text not null,
  occurred_at timestamptz not null default now(),
  primary key(code,milestone)
);
create index realm_recent on aeterna_private.realm_events(occurred_at desc);
revoke all on aeterna_private.realm_events from public,anon,authenticated;

create function aeterna_private.realm_phase(c public.chronicles) returns text
language sql immutable set search_path='' as $$
  select case
    when c.is_eternal or (c.real_day>=63 and c.dados_json->>'raptureDay'='8') then 'eterno'
    when c.real_day>55 then 'arrebatamento'
    when c.real_day<=10 then null
    when c.real_day<=25 and c.years<12 then 'juventude'
    when c.real_day<=40 and c.years<17 then 'maioridade'
    else 'limiar' end
$$;
revoke all on function aeterna_private.realm_phase(public.chronicles) from public,anon,authenticated;

create function aeterna_private.record_realm_event() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  j jsonb := new.dados_json;
  phase text;
  eternal boolean := new.is_eternal or (new.real_day>=63 and j->>'raptureDay'='8');
begin
  if new.owner_id is null then return new; end if;
  if tg_op='INSERT' or old.owner_id is null then
    insert into aeterna_private.realm_events values(new.chronicle_code,'entrada',now())
    on conflict do nothing;
    return new;
  end if;
  phase := aeterna_private.realm_phase(new);
  if phase is not null and phase is distinct from aeterna_private.realm_phase(old) then
    insert into aeterna_private.realm_events values(new.chronicle_code,phase,now()) on conflict do nothing;
  end if;
  if new.is_divo or (eternal and new.steps>=19500 and new.raids_won>=40 and new.rares_completed>=4
      and j->'expeditionsTotal'>='280'::jsonb and jsonb_typeof(j->'expeditionsTotal')='number'
      and j->'unlockedTitles'->0 is not null) then
    insert into aeterna_private.realm_events values(new.chronicle_code,'divo',now()) on conflict do nothing;
  end if;
  if new.rares_completed>coalesce(old.rares_completed,0) then
    insert into aeterna_private.realm_events values(new.chronicle_code,'rara-'||new.rares_completed,now()) on conflict do nothing;
  end if;
  return new;
end $$;
revoke all on function aeterna_private.record_realm_event() from public,anon,authenticated;
create trigger realm_progress after insert or update on public.chronicles
for each row execute function aeterna_private.record_realm_event();

insert into aeterna_private.realm_events
select chronicle_code,'entrada',created_at from public.chronicles
where owner_id is not null and created_at is not null on conflict do nothing;

create function public.recent_realm_events() returns table(player_name text,milestone text,occurred_at timestamptz)
language sql stable security definer set search_path='' as $$
  select p.player_name::text,e.milestone,e.occurred_at
  from aeterna_private.realm_events e join public.aeterna_public_profiles p on p.chronicle_code=e.code
  where (select public.pin_ready())
  order by e.occurred_at desc,e.milestone,e.code limit 15
$$;
revoke all on function public.recent_realm_events() from public,anon;
grant execute on function public.recent_realm_events() to authenticated;
commit;
