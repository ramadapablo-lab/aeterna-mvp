begin;
create table aeterna_private.pulses(
  era int, owner_id uuid, code text not null, primary key(era,owner_id),
  wins int[] not null default '{0,0,0,0,0}', region int, difficulty int,
  token uuid, deadline timestamptz, available timestamptz, pieces int[], clues int[], shift int,
  outcome text, unlocked int
);
alter table aeterna_private.pulses enable row level security;
revoke all on aeterna_private.pulses from public,anon,authenticated;

-- Uma linha por conta e Era. A ordem de bloqueio acompanha save_world.
create function public.pulse(request jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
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
  if p.token is not null and (ts>=p.deadline or cal.day>=60) then
    p.token:=null; p.outcome:='expired'; p.available:=p.deadline+interval '1 minute';
  end if;
  if action='start' then
    if cal.day>=60 or zone is null or zone not between 1 and 6
      or cal.day<(array[1,6,12,21,35,45])[zone]
      or lvl is null or lvl not between 1 and 5 or (lvl>1 and p.wins[lvl-1]<goals[lvl-1])
      or p.token is not null or ts<p.available then raise exception 'unavailable'; end if;
    p.region:=zone; p.difficulty:=lvl; p.token:=gen_random_uuid();
    p.outcome:=null; p.unlocked:=null;
    p.deadline:=ts+make_interval(secs=>(array[90,75,60,45,30])[lvl]);
    size:=(array[6,10,15,21,30])[lvl];
    select array_agg(i order by random()) into p.pieces from generate_series(1,size) i;
    p.shift:=(case when zone%2=0 then -1 else 1 end)*(1+floor(random()*least(6,size-1))::int);
    select array_agg(i order by random()) into p.clues from generate_series(1,size) i;
    p.clues:=p.clues[1:(array[2,3,4,5,7])[lvl]];
  elsif action='finish' then
    if p.token is null or p.token is distinct from (request->>'token')::uuid
       or c.last_seen is distinct from (request->>'expected')::timestamptz then raise serialization_failure; end if;
    select jsonb_agg(1+((v-1+p.shift+cardinality(p.pieces))%cardinality(p.pieces)) order by pos)
      into answer from unnest(p.clues) with ordinality t(v,pos);
    p.token:=null;
    if answer=request->'answer' then
      lvl:=p.difficulty;
      p.wins[lvl]:=p.wins[lvl]+1;
      if p.wins[lvl]=goals[lvl] then p.unlocked:=lvl+1; end if;
      p.outcome:='won'; p.available:=ts+interval '2 hours'; amount:=2;
      update public.chronicles set steps=steps+amount,last_seen=ts,
        dados_json=jsonb_set(dados_json,'{steps}',to_jsonb(steps+amount))
        where owner_id=auth.uid() returning * into c;
    else
      p.outcome:='lost'; p.available:=ts+interval '1 minute';
    end if;
  elsif action is distinct from 'status' then raise exception 'invalid action';
  end if;
  if action<>'status' or p.outcome='expired' then
    update aeterna_private.pulses set wins=p.wins,region=p.region,difficulty=p.difficulty,
      token=p.token,deadline=p.deadline,available=p.available,pieces=p.pieces,clues=p.clues,
      shift=p.shift,outcome=p.outcome,unlocked=p.unlocked where era=cal.era and owner_id=auth.uid()
      and pulses is distinct from p;
  end if;
  if action='status' then
    select jsonb_agg(x) into events from (select * from public.recent_realm_events() limit 5) x;
  end if;
  return (to_jsonb(p)-'owner_id')||jsonb_build_object('ms',floor(extract(epoch from ts)*1000),'events',events,'day',cal.day,
    'qualified',cal.day=62 and aeterna_private.qualified(c.dados_json),'amount',amount,'last_seen',c.last_seen);
end $$;
revoke all on function public.pulse(jsonb) from public,anon;
grant execute on function public.pulse(jsonb) to authenticated;
commit;
