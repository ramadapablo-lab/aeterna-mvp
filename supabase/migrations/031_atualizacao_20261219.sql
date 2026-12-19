begin;
set local lock_timeout='5s';
-- Permitir alianças pacíficas durante a proteção de transição; não alterar saques.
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
  if cal.day not between 6 and 60 or cal.era is distinct from (select current_era from aeterna_private.world)
    or my_code is not distinct from other_code
    or not exists(select from public.chronicles where owner_id=auth.uid() and chronicle_code=my_code and not is_eternal and not is_divo)
    or not exists(select from public.chronicles where owner_id is not null and chronicle_code=other_code and not is_eternal and not is_divo)
    then raise insufficient_privilege; end if;
  if enabled then
    if exists(select from aeterna_private.partners where era=cal.era and actor=my_code and target=other_code) then return; end if;
    if (select count(*) from aeterna_private.partners where era=cal.era and actor=my_code)>=3
      then raise exception 'team full'; end if;
    insert into aeterna_private.partners values(cal.era,my_code,other_code) on conflict do nothing;
  else
    delete from aeterna_private.partners where era=cal.era and actor=my_code and target=other_code;
  end if;
end $function$
;
-- Novas tentativas; manter prazos das sessões já abertas.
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
    p.deadline:=ts+interval '30 seconds';
    size:=case when zone=2 then (array[12,15,18,24,30])[lvl] else (array[6,10,15,21,30])[lvl] end;
    select board,solution into p.board,p.clues from aeterna_private.challenge(zone,size,case when zone=2 then lvl+5 else (array[2,3,4,5,7])[lvl] end);
    p.pieces:=null; p.shift:=null;
    if zone=2 then
      p.deadline:=ts+make_interval(secs=>32+cardinality(p.clues));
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

-- Um turno econômico por Autônomo, sob o mesmo bloqueio da manutenção existente.
-- Reutiliza rotas, custos, estoque, capacidade, fabricação e equipamento dos humanos.
create function wealth.bot_economy(w bigint) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare a homes; r rules; target jsonb; x record; free_carts int; space int;
  n int; i int; k text; changed boolean:=false; recipe_sum int;
begin
 select h.* into a from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active
 where h.id=w and h.owner_id is null and h.era=(select current_era from aeterna_private.world);
 if not found then return; end if;
 select * into strict r from rules;
 if not coalesce(r.enabled and r.bots,false) then return;end if;
 perform flush(w);
 -- Construção em sequência, sem materiais gratuitos nem aceleração.
 if a.home<4 then
   target:=home_recipes()->(a.home+1)::text;
   select sum(value::int) into recipe_sum from jsonb_each_text(target);
   if a.depot<4 and (r.capacity[a.depot]<recipe_sum or room(w)<100)
      and free_qty(w,'wood')>=r.store_cost[a.depot+1] then
     perform put(w,'wood',-r.store_cost[a.depot+1]);
     a.depot:=a.depot+1;
     update homes set depot=a.depot where id=w;
     changed:=true;
     perform flush(w);
   end if;
   if r.capacity[a.depot]>=recipe_sum and not exists(
      select from jsonb_each_text(target) t where free_qty(w,t.key)<t.value::int) then
     for x in select * from jsonb_each_text(target) order by key loop
       perform put(w,x.key,-x.value::int);
     end loop;
     a.home:=a.home+1;
     update homes set home=a.home where id=w;
     changed:=true;
     perform flush(w);
   end if;
 end if;
 if a.home<4 then
   target:=home_recipes()->(a.home+1)::text;
   select sum(value::int) into recipe_sum from jsonb_each_text(target);
   if r.capacity[a.depot]<recipe_sum then
     target:=jsonb_build_object('wood',r.store_cost[a.depot+1]);
   end if;
 else
   -- Defesas passivas: até duas armadas, tal como para jogadores.
   for i in 1..2 loop
     if a.forts[i]<4 and free_qty(w,'rock')>=r.defense_cost[a.forts[i]+1] then
       perform put(w,'rock',-r.defense_cost[a.forts[i]+1]);
       a.forts[i]:=a.forts[i]+1;
       if not (i=any(a.armed)) and cardinality(a.armed)<2 then a.armed:=array_append(a.armed,i);end if;
       update homes set forts=a.forts,armed=a.armed where id=w;
       changed:=true;
     end if;
   end loop;
   -- Equipamento comum inicial: somente se a receita completa estiver no estoque.
   select c.id into k from catalog c where c.kind='gear' and c.people is null and c.tier=1
      and not exists(select from places p where p.h=w and p.slot=c.slot)
      and not exists(select from jsonb_each_text(c.recipe) t where free_qty(w,t.key)<t.value::int)
      order by case c.slot when 'defense' then 0 else 1 end,c.id limit 1;
   if found then
     perform produce(w,k,false);
     perform place(w,k,(select slot from catalog where id=k));
     changed:=true;
   end if;
   -- Estoque diversificado e pilhável, sem criar ordens de mercado automaticamente.
   select jsonb_object_agg(id,r.capacity[a.depot]/6) into target from catalog where minutes>0;
 end if;
 perform flush(w);
 if changed then update homes set revision=revision+1 where id=w; end if;
 select greatest(0,r.carts[a.depot]-coalesce(sum(carts),0)::int),
        greatest(0,room(w)-coalesce(sum(amount),0)::int
          -coalesce((select sum(waiting) from stock where h=w),0)::int)
 into free_carts,space from trips where h=w;
 -- Reservar espaço e descontar as rotas já em andamento para não encher o armazém em excesso.
 for x in select c.id,c.yield,
    greatest(0,t.value::int-free_qty(w,c.id)-coalesce((select sum(amount) from trips where h=w and item=c.id),0)::int) deficit
    from jsonb_each_text(target) t join catalog c on c.id=t.key
    where c.minutes>0 order by 3 desc,c.id
 loop
   exit when free_carts<=0 or space<=0;
   n:=least(free_carts,ceil(x.deficit::numeric/x.yield)::int,space/x.yield);
   if n>0 then
     perform send_cart(w,x.id,n,null);
     free_carts:=free_carts-n; space:=space-n*x.yield;
   end if;
 end loop;
end$$;
revoke all on function wealth.bot_economy(bigint) from public,anon,authenticated;

create or replace function wealth.upkeep() returns void language plpgsql set search_path=wealth,pg_temp as $$
declare e int; a record;
begin
 if (select mode from aeterna_private.vigil for share)<>'live' or not (select enabled from rules) then return;end if;
 select current_era into e from aeterna_private.world for share;
 if not pg_try_advisory_xact_lock(201955) then return;end if;
 perform resolve(clock_timestamp());
 delete from messages where at<now()-interval '7 days';
 delete from public.wealth_signal where at<now()-interval '1 day';
 delete from notices where at<now()-interval '7 days';
 delete from ravens where arrival<=now()-interval '24 hours';
 if (select bots from rules) then
   perform sync_homes(e);
   for a in select h.id from homes h join aeterna_private.autonomous_agents x on x.code=h.code and x.active
        where h.era=e and h.owner_id is null order by h.id loop
     begin
       perform bot_economy(a.id);
     exception when others then
       raise warning 'Economia autônoma, habitat %: %',a.id,sqlstate;
     end;
   end loop;
 end if;
exception when others then raise warning 'Riquezas: %',sqlstate;
end$$;
update wealth.rules set bots=true where singleton;
notify pgrst,'reload schema';
commit;
