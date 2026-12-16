-- Executar apenas pelo roteiro agents.py em cópia descartável já migrada.
begin;
set local search_path=aeterna_private,public;
set local timezone='UTC';
select setseed(.317);

select seed_agents();
do $$
declare
  t timestamptz;
  a autonomous_agents;
  n int;
begin
 assert (select count(*) from autonomous_agents)=20;
 assert (select count(*) from (select persona from autonomous_agents group by persona having count(*)=2) s)=10;
 assert (select count(*) from (select style from autonomous_agents group by style having count(*)=5) s)=4;
 assert (select count(*) from cron.job where jobname='aeterna-agents')=1;
 assert (select bool_and(steps=0 and gear->'runeInventory'='[]') from autonomous_agents);
 assert exists(select from autonomous_agents where name='Nocthar' and style='Arcanista' and persona='nyxel' and preferences='{Sabedoria,Vitalidade}');
 assert not has_function_privilege('authenticated','aeterna_private.agent_tick(timestamptz)','execute');
 assert not has_function_privilege('authenticated','aeterna_private.resolve_raid(uuid,text,text,boolean,uuid,timestamptz)','execute');
 assert not has_table_privilege('authenticated','aeterna_private.autonomous_agents','update');
 assert not has_table_privilege('anon','aeterna_private.autonomous_actions','select');
 assert not has_function_privilege('anon','public.agent_admin(jsonb)','execute');
 begin perform public.agent_admin('{"enabled":true}');raise exception 'admin';exception when insufficient_privilege then null;end;
 begin perform public.kingdom_profiles();raise exception 'leak';exception when insufficient_privilege then null;end;
 begin update autonomous_settings set batch=5;raise exception 'max';exception when check_violation then null;end;
 assert agent_tick()=0;
 assert (select last_run is null from autonomous_settings);
 update autonomous_settings set enabled=true,maintenance=true;
 assert agent_tick()=0;
 assert (select last_run is null from autonomous_settings);
 select origin+interval '10 hours'+((current_era-1)*62)*interval '1 day' into t from world;
 update autonomous_settings set maintenance=false,quota=2;
 for n in 0..9 loop perform agent_tick(t+n*interval '15 minutes'); end loop;
 assert (select processed=2 from autonomous_settings);
 assert agent_tick(t+interval '1 minute')=0;
 update autonomous_settings set enabled=false;
 assert agent_tick(t+interval '3 hours')=0;
 assert (select count(*) from autonomous_actions)=2;
end $$;
rollback;

begin;
set local search_path=aeterna_private,public;
-- Falha isolada em um agente. Os demais continuam e o agente volta à fila.
create function pg_temp.fail_first() returns trigger language plpgsql as $$
begin if new.agent=1 then raise exception 'failure'; end if; return new; end $$;
create trigger fail_first before insert on autonomous_actions for each row execute function pg_temp.fail_first();
update autonomous_settings set enabled=true;
select setseed(.31);
do $$
declare t timestamptz:=date_trunc('day',now())+interval '16 hours';
begin
 perform agent_tick(t);
 assert (select failures=1 and processed>0 from autonomous_settings);
 assert (select steps=0 from autonomous_agents where id=1);
 assert not exists(select from autonomous_actions where agent=1);
 assert agent_tick(t)=0;
end $$;
drop trigger fail_first on autonomous_actions;
select sum(agent_tick(date_trunc('day',now())+interval '16 hours'+i*interval '15 minutes')) from generate_series(1,18) i;
do $$begin assert exists(select from autonomous_actions where agent=1);end$$;
rollback;

-- Relógio de recarga, limite, descanso e duração da coleta.
begin;
do $$
declare a autonomous_agents; t timestamptz:='2030-01-01 16:00Z';
begin
 select * into a from autonomous_agents where id=1;
 a.day:=6; a.charges:=0; a.recharge:=t+interval '10 minutes';
 a.collecting:=t+interval '150 seconds'; a.farms:=1;
 assert not agent_turn(a,6,t+interval '149 seconds');
 assert agent_turn(a,6,t+interval '150 seconds');
 select * into a from autonomous_agents where id=1;
 assert a.steps=8 and a.charges=0;
 a.due:=t; a.collecting:=t; a.farms:=2;
 assert agent_turn(a,6,t+interval '15 minutes');
 select * into a from autonomous_agents where id=1;
 assert a.charges=1 and a.recharge=t+interval '20 minutes';
 a.due:=t; a.collecting:=t; a.farms:=3;
 assert agent_turn(a,6,t+interval '3 hours');
 assert (select charges=5 and recharge is null from autonomous_agents where id=1);
end $$;
rollback;

-- ERA COMPLETA
begin;
set local search_path=aeterna_private,public;
set local timezone='UTC';
select setseed(.317);
create temporary table pre as select to_jsonb(c) as row from chronicles c;
create temporary table timer as select clock_timestamp() started,origin from world;
-- O dia 62 simulado termina antes de now(), usado pelo roll_world real.
update world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-current_era*62)::timestamp at time zone 'UTC';
update autonomous_settings set enabled=true;
commit;
-- Um dia por transação. O cluster descartável deve ser reservado para este ensaio.
create function pg_temp.play_day(d int) returns void language plpgsql as $$
declare t timestamptz; k int;
begin
 select origin+interval '10 hours'+((current_era-1)*62+d)*interval '1 day' into t from world;
 for n in 0..95 loop
   k:=agent_tick(t+n*interval '15 minutes');
   assert k between 0 and 4;
   if d>=59 then assert k=0;end if;
 end loop;
end $$;
select format('select pg_temp.play_day(%s)',i) from generate_series(0,61) i order by i
\gexec
begin;
do $$
declare e int; a autonomous_agents;
begin
 select current_era into e from world;
 raise notice '62 dias em %',clock_timestamp()-(select started from timer);
 assert (select failures=0 from autonomous_settings);
 assert (select count(distinct steps)>10 and min(steps)>0 from autonomous_agents);
 assert not exists(select day from autonomous_actions group by day having count(*)>384);
 assert not exists(select slot from autonomous_actions group by slot having count(*)>4);
 assert not exists(select from autonomous_actions where day>59);
 assert not exists(select from autonomous_actions where activity='coleta' and points<>8);
 assert not exists(select from autonomous_actions where activity='campo' and points<>0);
 assert not exists(select from autonomous_actions where activity='missão' and
    (points<>case when day<=5 then 50 else 25 end or length(detail->>'relato')<12));
 assert not exists(select from autonomous_actions where activity='expedição' and jsonb_array_length(detail->'escolhas')<>
   case when day<=5 then 3 when day<=20 then 4 when day<=44 then 5 else 6 end);
 assert not exists(select from autonomous_actions group by agent,day having
   count(*) filter(where activity='missão')>1 or count(*) filter(where activity='expedição')>10 or
   count(*) filter(where activity='campo')>4);
 assert not exists(select from (select *,lag(slot) over(partition by agent order by slot) prior,
   lag(activity) over(partition by agent order by slot) earlier from autonomous_actions) h
   where activity='coleta' and (earlier is distinct from 'campo' or slot-prior<interval '150 seconds'));
 for a in select * from autonomous_agents loop
   assert a.steps=(select sum(points) from autonomous_actions where agent=a.id);
   assert jsonb_array_length(a.gear->'equippedRunes')=2;
   assert jsonb_array_length(a.gear->'runeInventory')=2;
   assert not exists(select from jsonb_array_elements_text(a.gear->'equippedRunes') selected_item
     where not exists(select from autonomous_actions h where h.agent=a.id and h.detail->'runa'->>'instanceId'=selected_item));
   assert not exists(select from jsonb_array_elements_text(a.gear->'equippedRunes') selected_item
     where not exists(select from jsonb_array_elements(a.gear->'runeInventory') r where r->>'instanceId'=selected_item));
 end loop;
 -- O relógio real já avançou além do calendário simulado, antes do cron de virada.
 assert (select count(*) from agent_profiles())=0;
 assert not exists((select row from pre) except (select to_jsonb(c) from chronicles c));
 raise notice 'ações %, passos % a %, runas %, bytes ações %, bytes agentes %',
   (select count(*) from autonomous_actions),(select min(steps) from autonomous_agents),(select max(steps) from autonomous_agents),
   (select count(*) from autonomous_actions where detail?'runa'),
   pg_total_relation_size('autonomous_actions'),pg_total_relation_size('autonomous_agents');
 -- A mudança é a mesma transação usada pelo cron do Reino.
 update world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-e*62)::timestamp at time zone 'UTC';
 assert agent_tick(now())=0;
 perform roll_world();perform roll_world();
 assert (select count(*) from agent_profiles())=20;
 assert (select count(*) from autonomous_archive where era=e)=20;
 assert (select bool_and(jsonb_array_length(journal)>0) from autonomous_archive where era=e);
 assert not exists(select from autonomous_actions);
 assert not exists(select from autonomous_agents where steps<>0 or defenses<>0 or gear->'runeInventory'<>'[]');
 assert not exists(select from finalists where code like 'AUT-%');
 assert (select count(*) from autonomous_agents)=20;
 assert (select day from calendar_at(now()))=1;
 perform agent_tick(now());
 assert exists(select from autonomous_actions where day=1);
 raise notice 'arquivo % bytes',pg_total_relation_size('autonomous_archive');
end $$;
rollback;
update autonomous_settings set enabled=false;
update world set origin=(select origin from timer);
