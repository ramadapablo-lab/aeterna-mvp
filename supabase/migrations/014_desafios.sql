begin;
-- O gabarito fica em clues, inacessível aos papéis da aplicação.
alter table aeterna_private.pulses add column board jsonb;

create function aeterna_private.challenge(z int, n int, k int)
returns table(board jsonb, solution int[]) language plpgsql volatile set search_path='' as $$
declare
  a int:=1+floor(random()*6)::int;
  b int:=a+1+floor(random()*4)::int;
  x int:=1+floor(random()*9)::int;
  i int;
  pool int[];
  target int[]:='{}';
  hints int[]:='{}';
  cards int[];
  meta jsonb:='{}';
begin
  case z
  when 1 then
    -- Dois incrementos alternados. Quatro saltos visíveis mostram o ciclo.
    if random()<0.5 then a:=b+1; end if;
    for i in 1..5+k loop
      if i<=5 then hints:=array_append(hints,x);
      else target:=array_append(target,x); end if;
      x:=x+case when i%2=1 then a else b end;
    end loop;
    select array_agg(v) into pool from generate_series(hints[5]+1,greatest(hints[5]+n,target[k]+5)) v;
  when 2 then
    -- O estímulo visual só é enviado durante a exibição inicial.
    select array_agg(v order by random()) into pool from generate_series(1,n) v;
    target:=pool[1:k];
  when 3 then
    -- Alfabeto de seis sinais. Cada par cifra um número de dois algarismos.
    select array_agg(v order by random()) into hints from generate_series(1,6) v;
    select array_agg(10*u+v order by random()) into pool from generate_series(1,6) u cross join generate_series(1,6) v;
    target:=pool[1:k];
    select jsonb_agg(10*array_position(hints,v/10)+array_position(hints,v%10) order by ord)
      into meta from unnest(target) with ordinality t(v,ord);
    meta:=jsonb_build_object('cipher',meta);
  when 4 then
    -- Única rota em k passos. Desvios retornam ou chegam a um beco.
    select array_agg(v order by random()) into pool from generate_series(1,12) v;
    for i in 1..k loop
      target:=array_append(target,100*pool[i]+pool[i+1]);
    end loop;
    hints:=array[pool[1],pool[k+1]];
    select array_agg(100*pool[u]+pool[v]) into pool
      from generate_series(1,k) u cross join generate_series(1,12) v
      where v<u or v>k+1;
  when 5 then
    -- Anel de oito pontos com período completo, sem simetrias de meia volta.
    loop
      x:=1+floor(random()*254)::int;
      exit when (x>>4)<>(x&15) and bit_count(x::bit(8)) between 3 and 5;
    end loop;
    a:=(array[1,3,5,7])[1+floor(random()*4)::int];
    hints:=array[x,a];
    for i in 1..k loop
      x:=((x<<a)|(x>>(8-a)))&255;
      target:=array_append(target,x);
    end loop;
    select array_agg(v) into pool from generate_series(1,254) v
      where bit_count(v::bit(8))=bit_count(x::bit(8)) and v<>hints[1];
  when 6 then
    -- O reflexo é publicado por colunas. As peças são faixas horizontais.
    select array_agg(v order by random()) into pool from generate_series(1,31) v;
    target:=pool[1:k];
    select array_agg(col order by j desc) into hints from (
      select j,sum(((target[r]>>j)&1)<<(r-1))::int col from
        generate_series(0,4) j cross join generate_series(1,k) r group by j
    ) t;
  end case;
  select array_agg(v order by random()) into cards from (
    select unnest(target) v union all
    (select v from unnest(pool) v where not (v=any(target)) order by random() limit n-k)
  ) t;
  select array_agg(array_position(cards,v) order by ord) into solution
    from unnest(target) with ordinality t(v,ord);
  board:=meta||jsonb_build_object('cards',cards,'hints',hints,'count',k);
  return next;
end $$;
revoke all on function aeterna_private.challenge(int,int,int) from public,anon,authenticated;
-- Uma linha por conta e Era. A ordem de bloqueio acompanha save_world.
create or replace function public.pulse(request jsonb) returns jsonb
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
    'qualified',cal.day=62 and aeterna_private.qualified(c.dados_json),'amount',amount,'last_seen',c.last_seen);
end $$;
revoke all on function public.pulse(jsonb) from public,anon;
grant execute on function public.pulse(jsonb) to authenticated;
commit;
