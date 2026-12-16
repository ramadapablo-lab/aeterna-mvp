begin;
create table aeterna_private.conflicts(
  id uuid primary key,era int not null,day int not null,
  actor text not null,target text not null,team boolean not null,won boolean not null,
  previous_target_version timestamptz, amount int not null check(amount between -45 and 160),
  resolved timestamptz not null,protected_until timestamptz not null,
  unique(era,day,actor,target),check(actor<>target)
);
create index on aeterna_private.conflicts(target,resolved desc);
create index on aeterna_private.conflicts(actor,resolved desc);
create table aeterna_private.partners(
  era int,actor text,target text,primary key(era,actor,target),check(actor<>target)
);
revoke all on aeterna_private.partners,aeterna_private.conflicts from public,anon,authenticated;

create function aeterna_private.rune_bonus(j jsonb,kind text) returns int
language sql immutable set search_path='' as $$
  select least(6,coalesce(sum(case when r->>'rarity' ~ '^[0-5]$' then least(3,1+(r->>'rarity')::int) else 0 end),0))::int
  from jsonb_array_elements(j->'runeInventory') r where j->'equippedRunes' ? (r->>'instanceId')
    and (r->>'type' in (kind,'Divindade') or (kind='Guardião' and r->>'id'='runa_muralha')
       or (kind='Fúria' and r->>'id'='runa_contragolpe'))
$$;
create function aeterna_private.safe_until(c public.chronicles) returns timestamptz
language sql stable set search_path='' as $$
  select greatest(
    (select safe_until from aeterna_private.presence_rules where code=c.chronicle_code),
    (select max(protected_until) from aeterna_private.conflicts where target=c.chronicle_code),
    to_timestamp((c.dados_json->>'shieldExpiresAt')::numeric/1000),
    c.last_seen+coalesce((c.dados_json->>'autoProtHours')::int,0)*interval '1 hour',
    case when coalesce((c.dados_json->>'shieldExpiresAt')::numeric,0)=0 then
      c.last_seen+(c.dados_json->>'shieldDays')::int*interval '24 hours' end)
$$;
-- Consentimento recíproco para a operação em equipe. Cada jogador escolhe até três parceiros.
create function public.realm_partner(my_code text,other_code text,enabled boolean) returns void
language plpgsql security definer set search_path='' as $$
declare cal record;
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  select * into cal from aeterna_private.calendar_at(now());
  perform pg_advisory_xact_lock(7283103);
  if cal.day not between 6 and 59 or exists(select from aeterna_private.presence_rules where code in (my_code,other_code) and legacy_until>now()) or not exists(select from public.chronicles where owner_id=auth.uid() and chronicle_code=my_code)
    or not exists(select from public.chronicles where owner_id is not null and chronicle_code=other_code)
    then raise insufficient_privilege; end if;
  if enabled then
    if (select count(*) from aeterna_private.partners where era=cal.era and actor=my_code)>=3
      then raise exception 'team full'; end if;
    insert into aeterna_private.partners values(cal.era,my_code,other_code) on conflict do nothing;
  else
    delete from aeterna_private.partners where era=cal.era and actor=my_code and target=other_code;
  end if;
end $$;

create function public.realm_raid(my_code text,other_code text,team_mode boolean,request_id uuid,expected timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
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
  if public.pin_ready() is not true or my_code=other_code then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  -- Mesma ordem de bloqueio, inclusive em ataques cruzados.
  perform 1 from public.chronicles where chronicle_code in (my_code,other_code) order by chronicle_code for update;
  select * into a from public.chronicles where owner_id=auth.uid() and chronicle_code=my_code;
  select * into b from public.chronicles where owner_id is not null and chronicle_code=other_code;
  if a.owner_id is null or b.owner_id is null or a.owner_id=b.owner_id then raise insufficient_privilege; end if;
  if a.last_seen is distinct from expected then raise serialization_failure; end if;
  ts:=clock_timestamp();
  select * into cal from aeterna_private.calendar_at(ts);
  if cal.era<>(select current_era from aeterna_private.world) or cal.day not between 6 and 59
     or a.real_day<>cal.day or aeterna_private.safe_until(b)>ts
     or exists(select from aeterna_private.presence_rules where code=my_code and legacy_until>ts)
     or b.steps<80 or coalesce((b.dados_json->>'raptureDay')::int,0)>0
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
  reward:=case when win then least(b.steps,greatest(80,80+floor(random()*81)::int-
      case when team_mode then 5*aeterna_private.rune_bonus(b.dados_json,'Guardião') else 0 end))
      else -least(a.steps,case when team_mode then 30 else 45 end) end;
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
  update public.chronicles set steps=steps-reward,defenses_won=defenses_won+(not win)::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps-reward,'defensesWon',defenses_won+(not win)::int)
    where chronicle_code=other_code;
  return result;
end $$;

create function public.conflict_book() returns jsonb language plpgsql stable security definer set search_path='' as $$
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
      'offers',(select array_agg(target) from aeterna_private.partners where actor=a.chronicle_code and era=cal.era and cal.day between 6 and 59),
      'invites',(select array_agg(actor) from aeterna_private.partners where target=a.chronicle_code and era=cal.era and cal.day between 6 and 59),
      'recent',(select jsonb_agg(x) from (select actor,target,amount,won,resolved,team from mine order by resolved desc limit 20)x))
    from mine);
end $$;

create function public.share_traits(my_code text,visible boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
  if public.pin_ready() is not true or not exists(select from public.chronicles where owner_id=auth.uid() and chronicle_code=my_code)
    then raise insufficient_privilege; end if;
  insert into aeterna_private.presence_rules(code,public_traits) values(my_code,visible)
    on conflict(code) do update set public_traits=excluded.public_traits;
end $$;
create function public.world_profiles() returns table(code text,traits jsonb,protection timestamptz,power int)
language sql stable security definer set search_path='' as $$
  select c.chronicle_code,
    case when r.public_traits then (select jsonb_object_agg(k,v) from jsonb_each(case when jsonb_typeof(c.dados_json->'p22'->'traits')='object' then c.dados_json->'p22'->'traits' else '{}' end) e(k,v)
       where k=any(string_to_array('coragem compaixão ambição prudência lealdade astúcia mentiroso traidor manipulador impiedoso vingativo oportunista ganancioso corrupto intimidador egoísta',' '))
         and jsonb_typeof(v)='number' and v>'0'::jsonb) end,
    aeterna_private.safe_until(c),
    500+20*(select day from aeterna_private.calendar_at(now()))+
      60*coalesce(jsonb_array_length(c.dados_json->'unlockedTitles'),0)+
      coalesce((select sum(25*(1<<((r->>'rarity')::int)))::int
        from jsonb_array_elements(c.dados_json->'runeInventory') r
        where c.dados_json->'equippedRunes' ? (r->>'instanceId') and r->>'rarity' ~ '^[0-5]$'),0)
  from public.chronicles c left join aeterna_private.presence_rules r on r.code=c.chronicle_code
  where c.owner_id is not null and (select public.pin_ready())
$$;
revoke all on function aeterna_private.safe_until(public.chronicles),aeterna_private.rune_bonus(jsonb,text),
 public.realm_raid(text,text,boolean,uuid,timestamptz),public.realm_partner(text,text,boolean),
 public.conflict_book(),public.share_traits(text,boolean),public.world_profiles() from public,anon,authenticated;
grant execute on function public.realm_raid(text,text,boolean,uuid,timestamptz),public.realm_partner(text,text,boolean),
 public.conflict_book(),public.share_traits(text,boolean),public.world_profiles() to authenticated;
commit;
