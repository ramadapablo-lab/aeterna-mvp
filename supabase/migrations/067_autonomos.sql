-- 067: Autônomos. Candidato validado em restauração lógica isolada e teste concorrente.
begin;
set local lock_timeout='5s';
alter table aeterna_private.autonomous_agents add column born_at timestamptz;
update aeterna_private.autonomous_agents set born_at=(select origin from aeterna_private.world);
alter table aeterna_private.autonomous_agents alter column born_at set default now(), alter column born_at set not null;
create function aeterna_private.agent_life_day(agent_id int,t timestamptz) returns int
language sql stable set search_path='' as $$
 select least(64,greatest(1,1+floor(extract(epoch from (t-born_at))/86400)::int))
 from aeterna_private.autonomous_agents where id=agent_id
$$;
create or replace function wealth.home_life_day(h wealth.homes,t timestamptz) returns int
language sql stable set search_path='' as $$
 select case when h.owner_id is null then (select aeterna_private.agent_life_day(id,t) from aeterna_private.autonomous_agents where code=h.code)
 else aeterna_private.life_day(h.code,t) end
$$;
-- Exact union of overlapping gathering intervals, split at the established
-- daily reset (07:00 America/Sao_Paulo / 10:00 UTC). No carryover.
create table aeterna_private.autonomous_collection_usage(
 agent int not null references aeterna_private.autonomous_agents(id),
 cycle date not null,
 work tstzmultirange not null,
 blocked boolean not null default false,
 primary key(agent,cycle)
);
alter table aeterna_private.autonomous_collection_usage enable row level security;
revoke all on aeterna_private.autonomous_collection_usage from public,anon,authenticated;
create function aeterna_private.agent_collection_reserve(agent_id int, start_at timestamptz, end_at timestamptz)
returns boolean language plpgsql set search_path='' as $$
declare d date; first_day date; last_day date; boundary timestamptz;
 piece tstzrange; previous tstzmultirange; merged tstzmultirange; seconds numeric;
begin
 if start_at is null or end_at is null or end_at<=start_at or end_at-start_at>interval '8 hours' then return false; end if;
 -- Never wait for the lock while holding a home row: civil and economic workers
 -- can acquire locks in different order. The next tick can retry.
 if not pg_try_advisory_xact_lock(7283180,agent_id) then return false;end if;
 first_day:=(start_at at time zone 'UTC'-interval '10 hours')::date;
 last_day:=((end_at-interval '1 microsecond') at time zone 'UTC'-interval '10 hours')::date;
 d:=first_day;
 while d<=last_day loop
   boundary:=d::timestamp at time zone 'UTC'+interval '10 hours';
   piece:=tstzrange(greatest(start_at,boundary),least(end_at,boundary+interval '24 hours'),'[)');
   if exists(select from aeterna_private.autonomous_collection_usage where agent=agent_id and cycle=d and blocked) then return false;end if;
   select work into previous from aeterna_private.autonomous_collection_usage where agent=agent_id and cycle=d;
   merged:=coalesce(previous,'{}'::tstzmultirange)+tstzmultirange(piece);
   select coalesce(sum(extract(epoch from upper(r)-lower(r))),0) into seconds from unnest(merged) r;
   if seconds>28800 then return false;end if;
   d:=d+1;
 end loop;
 d:=first_day;
 while d<=last_day loop
   boundary:=d::timestamp at time zone 'UTC'+interval '10 hours';
   piece:=tstzrange(greatest(start_at,boundary),least(end_at,boundary+interval '24 hours'),'[)');
   insert into aeterna_private.autonomous_collection_usage(agent,cycle,work)
   values(agent_id,d,tstzmultirange(piece))
   on conflict(agent,cycle) do update set work=autonomous_collection_usage.work+excluded.work;
   d:=d+1;
 end loop;
 return true;
end$$;
-- During first deployment, preserve in-flight trips and prevent any unknown
-- prior gathering from exceeding the daily maximum: legacy characters wait
-- for the next reset. New characters have a fresh budget.
insert into aeterna_private.autonomous_collection_usage(agent,cycle,work,blocked)
select id,(now() at time zone 'UTC'-interval '10 hours')::date,
 tstzmultirange(tstzrange((((now() at time zone 'UTC'-interval '10 hours')::date)::timestamp at time zone 'UTC')+interval '10 hours',
 (((now() at time zone 'UTC'-interval '10 hours')::date)::timestamp at time zone 'UTC')+interval '18 hours','[)')),true
from aeterna_private.autonomous_agents;
insert into aeterna_private.autonomous_collection_usage(agent,cycle,work)
select a.id,(max(t.due) at time zone 'UTC'-interval '10 hours')::date,
 tstzmultirange(tstzrange((((max(t.due) at time zone 'UTC'-interval '10 hours')::date)::timestamp at time zone 'UTC')+interval '10 hours',max(t.due),'[)'))
from wealth.trips t join wealth.homes h on h.id=t.h join aeterna_private.autonomous_agents a on a.code=h.code
where (t.due at time zone 'UTC'-interval '10 hours')::date>(now() at time zone 'UTC'-interval '10 hours')::date
group by a.id on conflict(agent,cycle) do update set work=autonomous_collection_usage.work+excluded.work;
-- Charge at the actual cart insertion, including its actual due time, not estimates.
create function wealth.autonomous_trip_budget() returns trigger
language plpgsql set search_path=wealth,pg_temp as $$
declare agent_id int;
begin
 select a.id into agent_id from homes h join aeterna_private.autonomous_agents a on a.code=h.code and a.active where h.id=new.h and h.owner_id is null;
 if agent_id is null then return new;end if;
 if not aeterna_private.agent_collection_reserve(agent_id,clock_timestamp(),new.due) then
   raise sqlstate 'AET08' using message='Limite diário de coleta autônoma';
 end if;
 return new;
end$$;
create trigger autonomous_trip_budget before insert on wealth.trips for each row execute function wealth.autonomous_trip_budget();
-- Stable non-login identity for existing military recognition tables. Never used for authorization.
create function wealth.military_identity(h wealth.homes) returns uuid
language sql immutable set search_path='' as $$
 select coalesce(h.owner_id,md5('aeterna-military-autonomous:'||h.code)::uuid)
$$;
-- Use the same honor thresholds for both kinds of character. Only proven
-- activities count; unplayed rare trials are never credited.
create table aeterna_private.autonomous_honor_awards(
 agent int not null references aeterna_private.autonomous_agents(id), category int not null check(category between 1 and 7),
 awarded_at timestamptz not null, primary key(agent,category)
);
create table aeterna_private.autonomous_finalists(
 agent int primary key references aeterna_private.autonomous_agents(id), closed_at timestamptz not null, record jsonb not null
);
alter table aeterna_private.autonomous_honor_awards enable row level security;
alter table aeterna_private.autonomous_finalists enable row level security;
revoke all on aeterna_private.autonomous_honor_awards,aeterna_private.autonomous_finalists from public,anon,authenticated;
create function aeterna_private.agent_honor_metrics(agent_id int,t timestamptz) returns jsonb
language plpgsql stable set search_path='' as $$
declare a aeterna_private.autonomous_agents; h wealth.homes;
 missions int; days int; expeditions int; rares int; crafts int; rare_crafts int; wins int; opponents int;
begin
 select * into strict a from aeterna_private.autonomous_agents where id=agent_id;
 select * into h from wealth.homes where code=a.code and owner_id is null order by era desc limit 1;
 select count(*) filter(where activity='missão'),count(distinct day) filter(where activity='missão'),count(*) filter(where activity='expedição') into missions,days,expeditions
 from aeterna_private.autonomous_actions where agent=agent_id;
 select count(*) into rares from aeterna_private.rare_attempts where code=a.code and owner_id=wealth.military_identity(h) and outcome in ('complete','excellent','triumph');
 select count(*),count(*) filter(where tier>=3) into crafts,rare_crafts from aeterna_private.honor_crafts where code=a.code;
 select coalesce(sum(least(n,3)),0),count(*) into wins,opponents from (
 select other.code,count(distinct b.id) n from wealth.military_participants p join wealth.military_battles b on b.id=p.battle_id
 join wealth.military_participants other on other.battle_id=b.id and other.side<>p.side and other.principal
 where p.code=a.code and p.home_id=h.id and b.era=h.era and b.status='resolved' and b.result->>'outcome'=p.side and b.result->>'honorable'='true'
 group by other.code) w;
 return jsonb_build_object('age',least(72,9+aeterna_private.agent_life_day(agent_id,t)),'daily',missions,'days',days,'expeditions',expeditions,'rares',rares,
 'habitat',coalesce(h.home,1),'depot',coalesce(h.depot,1),'crafts',crafts,'rareCrafts',rare_crafts,'wins',wins,'opponents',opponents);
end$$;
create function aeterna_private.agent_titles(agent_id int) returns jsonb
language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(a.persona||'_honor_'||w.category order by w.category),'[]')
 from aeterna_private.autonomous_agents a join aeterna_private.autonomous_honor_awards w on w.agent=a.id where a.id=agent_id
$$;
create function aeterna_private.agent_refresh_honors(home_id bigint,t timestamptz) returns void
language plpgsql set search_path='' as $$
declare a aeterna_private.autonomous_agents; h wealth.homes; m jsonb;
begin
 select * into strict h from wealth.homes where id=home_id;
 select * into a from aeterna_private.autonomous_agents where code=h.code and active;
 if not found then return;end if;
 if exists(select from aeterna_private.autonomous_finalists where agent=a.id) then return;end if;
 m:=aeterna_private.agent_honor_metrics(a.id,t);
 insert into aeterna_private.autonomous_honor_awards(agent,category,awarded_at)
 select a.id,c.category,t from aeterna_private.honor_catalog c where c.people=a.persona and aeterna_private.honor_eligible(m,c.category) on conflict do nothing;
 if aeterna_private.agent_life_day(a.id,t)>=64 and not wealth.military_locked(a.code) then
   insert into aeterna_private.autonomous_finalists(agent,closed_at,record)
   select a.id,a.born_at+interval '1512 hours',jsonb_build_object('name',a.name,'code',a.code,'steps',a.steps,'titles',aeterna_private.agent_titles(a.id),
    'phase','Etéreo','divo',false,'metrics',m,'home',h.home,'depot',h.depot,'insignias',coalesce((select insignias from wealth.military_progress where owner_id=wealth.military_identity(h)),0))
   on conflict do nothing;
 end if;
end$$;
-- Exact guarded replacement of functions already installed by the historical migrations.
do $patch$
declare s text; v text;
begin
 s:=pg_get_functiondef('wealth.military_declare(bigint,bigint,text,boolean,timestamptz)'::regprocedure);
 v:=replace(s,'id=actor_id and era=cal.era and owner_id is not null','id=actor_id and era=cal.era');
 v:=replace(v,'if not exists(select from public.chronicles c where c.owner_id=a.owner_id and c.chronicle_code=a.code and not c.is_eternal and not c.is_divo)',
 'if (a.owner_id is not null and not exists(select from public.chronicles c where c.owner_id=a.owner_id and c.chronicle_code=a.code and not c.is_eternal and not c.is_divo)) or (a.owner_id is null and (grouped_attack or not exists(select from aeterna_private.autonomous_agents x where x.code=a.code and x.active)))');
 if v=s or strpos(v,'a.owner_id is null and (grouped_attack')=0 or strpos(v,'id=actor_id and era=cal.era and owner_id is not null')>0 then raise exception 'Declaração militar incompatível';end if;
 execute v;
 s:=pg_get_functiondef('wealth.duel_declare(bigint,bigint,uuid,timestamptz)'::regprocedure);
 v:=replace(s,'id=w and era=cal.era and owner_id is not null','id=w and era=cal.era');
 v:=replace(v,'if not found or military_locked(a.code) then','if (a.owner_id is not null and not found) or (a.owner_id is null and (target_group is not null or not exists(select from aeterna_private.autonomous_agents x where x.code=a.code and x.active))) or military_locked(a.code) then');
 v:=replace(v,'id=target_home and era=cal.era and owner_id is not null','id=target_home and era=cal.era');
 v:=replace(v,'or not exists(select from public.chronicles where owner_id=b.owner_id and chronicle_code=b.code and not is_eternal and not is_divo)',
 'or (b.owner_id is not null and not exists(select from public.chronicles where owner_id=b.owner_id and chronicle_code=b.code and not is_eternal and not is_divo)) or (b.owner_id is null and not exists(select from aeterna_private.autonomous_agents x where x.code=b.code and x.active))');
 if v=s or strpos(v,'a.owner_id is null and (target_group')=0 or strpos(v,'b.owner_id is null and not exists')=0 then raise exception 'Duelo incompatível';end if;
 execute v;
 s:=pg_get_functiondef('wealth.duel_join(uuid,bigint,timestamptz)'::regprocedure);
 v:=replace(s,'id=w and era=b.era and owner_id is not null','id=w and era=b.era');
 v:=replace(v,'if not found or military_locked(a.code) then','if (a.owner_id is not null and not found) or (a.owner_id is null and (b.mode<>''duel'' or not exists(select from aeterna_private.autonomous_agents x where x.code=a.code and x.active))) or military_locked(a.code) then');
 if v=s or strpos(v,'a.owner_id is null and (b.mode')=0 then raise exception 'Aceite incompatível';end if;
 execute v;
 s:=pg_get_functiondef('wealth.map_profile(wealth.homes,wealth.homes,integer)'::regprocedure);
 v:=replace(s,'and z.owner_id is not null and exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and not c.is_eternal and not c.is_divo)',
 'and ((z.owner_id is not null and exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and not c.is_eternal and not c.is_divo)) or (z.owner_id is null and exists(select from aeterna_private.autonomous_agents x where x.code=z.code and x.active)))');
 if v=s then raise exception 'Elegibilidade de duelo incompatível';end if;
 execute v;
 s:=pg_get_functiondef('wealth.military_recognize(uuid,timestamptz)'::regprocedure);
 v:=replace(s,'if exists(select from military_participants p join homes h on h.id=p.home_id where p.battle_id=bid and h.owner_id is null) then reason:=''autonomous'';'||chr(10)||' elsif win_side=''draw''',
 'if win_side=''draw''');
 v:=replace(v,'select h.owner_id into strict','select wealth.military_identity(h) into strict');
 v:=replace(v,'p.side,p.principal,h.owner_id,coalesce','p.side,p.principal,wealth.military_identity(h) owner_id,coalesce');
 if v=s or strpos(v,'reason:=''autonomous''')>0 or strpos(v,'wealth.military_identity(h) owner_id')=0 or strpos(v,'select h.owner_id into strict')>0 then raise exception 'Reconhecimento incompatível';end if;
 execute v;
 s:=pg_get_functiondef('aeterna_private.agent_tick(timestamptz)'::regprocedure);
 v:=replace(s,'where active and due<=t','where active and due<=t and aeterna_private.agent_life_day(id,t)<=60');
 v:=replace(v,'aeterna_private.agent_turn(a,cal.day,t)','aeterna_private.agent_turn(a,aeterna_private.agent_life_day(a.id,t),t)');
 if v=s or strpos(v,'agent_life_day(a.id,t)')=0 then raise exception 'Relógio incompatível';end if;
 execute v;
 s:=pg_get_functiondef('aeterna_private.agent_profiles()'::regprocedure);
 v:=replace(s,'cross join aeterna_private.agent_calendar_at(now()) cal','cross join lateral (select current_era era,aeterna_private.agent_life_day(a.id,now()) as day from aeterna_private.world) cal');
 v:=replace(v,'''years'',least(72,9+cal.day)','''years'',least(73,9+cal.day),''phase'',case when cal.day>=64 then ''Etéreo'' else aeterna_private.life_phase(cal.day) end');
 if v=s or strpos(v,'agent_life_day(a.id,now())')=0 then raise exception 'Perfil incompatível';end if;
 execute v;
 s:=pg_get_functiondef('wealth.map_profile_pre_duel(wealth.homes,wealth.homes,integer)'::regprocedure);
 v:=replace(s,'when c.is_eternal then ''Etéreo''','when c.is_eternal or (bot.id is not null and wealth.home_life_day(z,now())>=64) then ''Etéreo''');
 v:=replace(v,'''titles'',coalesce((select jsonb_agg(v) from jsonb_array_elements_text(coalesce(c.dados_json->''unlockedTitles'',''[]'')) v where v like c.creature_id||''_honor_%''),''[]''::jsonb)', '''titles'',case when bot.id is not null then aeterna_private.agent_titles(bot.id) else coalesce((select jsonb_agg(v) from jsonb_array_elements_text(coalesce(c.dados_json->''unlockedTitles'',''[]'')) v where v like c.creature_id||''_honor_%''),''[]''::jsonb) end');
 v:=replace(v,'then ''rival'' else ''neutral''','then ''rival'' when exists(select from military_battles b where b.status=''resolved'' and ((b.actor=a.id and b.target=z.id) or (b.actor=z.id and b.target=a.id))) then ''rival'' else ''neutral''');
 if v=s or strpos(v,'aeterna_private.agent_titles(bot.id)')=0 then raise exception 'Mapa incompatível';end if;
 execute v;
 s:=pg_get_functiondef('aeterna_private.agent_turn(aeterna_private.autonomous_agents,integer,timestamptz)'::regprocedure);
 -- No mandatory time window: voluntary rest remains probabilistic.
 v:=replace(s,'(hour_local+24-(a.id*7%24))%24<5 or random()<w[4]*.0007','random()<w[4]*.0007');
 if v=s then raise exception 'Horário de descanso incompatível';end if;
 -- Keep the full earned inventory. Only the equipped selection is limited to two.
 v:=replace(v,'select jsonb_build_object(''runeInventory'',jsonb_agg(r),''equippedRunes'',jsonb_agg(r->''instanceId'')) into a.gear',
 'select jsonb_set(a.gear,''{equippedRunes}'',jsonb_agg(r->''instanceId'')) into a.gear');
 if strpos(v,'jsonb_set(a.gear,''{equippedRunes}''')=0 then raise exception 'Inventário de runas incompatível';end if;
 v:=replace(v,'kind:=''campo''; a.farms:=a.farms+1;', 'if not aeterna_private.agent_collection_reserve(a.id,t,t+interval ''150 seconds'') then update aeterna_private.autonomous_agents set due=t+interval ''30 minutes'',activity=''descanso'' where id=a.id; return false;end if; kind:=''campo''; a.farms:=a.farms+1;');
 if v=s then raise exception 'Coleta civil incompatível';end if;
 execute v;
 s:=pg_get_functiondef('wealth.send_cart(bigint,text,integer,text)'::regprocedure);
 v:=replace(s,'wealth.rune_utility(c.dados_json,''Abissal'')','wealth.rune_utility(coalesce(c.dados_json,(select gear from aeterna_private.autonomous_agents where code=z.code and active)),''Abissal'')');
 if v=s then raise exception 'Bônus de coleta incompatível';end if;execute v;
 s:=pg_get_functiondef('wealth.queue_production(bigint,text,text,integer,timestamptz)'::regprocedure);
 v:=replace(s,'if action=''craft'' and a.owner_id is not null then','if action=''craft'' then');
 v:=replace(v,'(select wealth.rune_utility(dados_json,''Sabedoria'') from public.chronicles where owner_id=a.owner_id)','wealth.rune_utility(coalesce((select dados_json from public.chronicles where owner_id=a.owner_id),(select gear from aeterna_private.autonomous_agents where code=a.code and active)),''Sabedoria'')');
 if v=s or strpos(v,'select gear from aeterna_private.autonomous_agents')=0 then raise exception 'Bônus de fabricação incompatível';end if;execute v;
 s:=pg_get_functiondef('wealth.finish_production(timestamptz)'::regprocedure);
 v:=replace(s,'if a.owner_id is not null then','if a.owner_id is not null or exists(select from aeterna_private.autonomous_agents autobot where autobot.code=a.code and autobot.active) then');
 if v=s then raise exception 'Registro de fabricação incompatível';end if;execute v;
 s:=pg_get_functiondef('wealth.upkeep()'::regprocedure);
 v:=replace(s,'perform bot_economy(a.id);','perform bot_economy(a.id); perform aeterna_private.agent_refresh_honors(a.id,clock_timestamp());');
 if v=s then raise exception 'Rotina de títulos incompatível';end if;execute v;
 s:=pg_get_functiondef('wealth.bot_economy(bigint)'::regprocedure);
 v:=replace(s,'and b.active and wealth.bot_active_at(b.id,clock_timestamp())','and b.active and aeterna_private.agent_life_day(b.id,clock_timestamp())<=60');
 v:=replace(v,'if n>0 then perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;end if;',
 'if n>0 then begin perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;exception when sqlstate ''AET08'' then null;end;end if;');
 if v=s or strpos(v,'AET08')=0 or strpos(v,'wealth.bot_active_at')>0 then raise exception 'Economia incompatível';end if;
 execute v;
end $patch$;
-- Individual duels remain consensual: an autonomous target makes its own
-- decision, using the same accept procedure and publicly visible power.
create function wealth.autonomous_duel_accept(t timestamptz) returns int
language plpgsql set search_path=wealth,pg_temp as $$
declare q record;n int:=0;
begin
 if not (select enabled and bots and military_enabled from rules) or not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0;end if;
 if not exists(select from military_battles b join homes h on h.id=b.target where b.mode='duel' and b.status='preparing' and b.accepted_at is null and b.deadline>t and h.owner_id is null) then return 0;end if;
 if not pg_try_advisory_xact_lock(7283120) then return 0;end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 for q in select b.id bid,h.id target
 from military_battles b join homes h on h.id=b.target join aeterna_private.autonomous_agents a on a.code=h.code and a.active
 where b.mode='duel' and b.status='preparing' and b.accepted_at is null and b.deadline>t
 and h.owner_id is null and not h.duel_blocked and not military_locked(h.code)
 and wealth.home_life_day(h,t) between 6 and 63
 and (military_snapshot(b.actor)->>'power')::numeric<=(military_snapshot(h.id)->>'power')::numeric*(1+a.weights[1]::numeric/200)
 order by b.deadline limit 10 loop
   begin perform duel_join(q.bid,q.target,t);n:=n+1;
   exception when others then raise warning 'Aceite autônomo: %',sqlstate;end;
 end loop;
 return n;
end$$;
-- The military resolution runs every five seconds, but strategic scans only
-- once per 15-minute bucket. Least recently evaluated characters go first.
create table aeterna_private.autonomous_combat_state(
 agent int primary key references aeterna_private.autonomous_agents(id),
 evaluated_at timestamptz not null
);
create table aeterna_private.autonomous_combat_scheduler(singleton boolean primary key check(singleton), bucket timestamptz not null);
insert into aeterna_private.autonomous_combat_scheduler values(true,'-infinity');
alter table aeterna_private.autonomous_combat_state enable row level security;
alter table aeterna_private.autonomous_combat_scheduler enable row level security;
revoke all on aeterna_private.autonomous_combat_state,aeterna_private.autonomous_combat_scheduler from public,anon,authenticated;
-- Enemies are derived only from public encounters/own battle history.
-- Bot policy limits attempts separately from the common server rules.
create function wealth.autonomous_combat(t timestamptz) returns int
language plpgsql set search_path=wealth,pg_temp as $$
declare a record; z record; n int:=0; own_power bigint; cfg jsonb:=military_rules(); choice numeric; slot_at timestamptz:=date_bin('15 minutes',t,'2000-01-01');
begin
 if not (select enabled and bots and military_enabled from rules) or not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0;end if;
 if not exists(select from aeterna_private.autonomous_combat_scheduler where bucket<slot_at) then return 0;end if;
 if not pg_try_advisory_xact_lock(7283120) then return 0;end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 update aeterna_private.autonomous_combat_scheduler set bucket=slot_at where bucket<slot_at;
 if not found then return 0;end if;
 for a in select h.*,b.weights,b.id agent_id from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active left join aeterna_private.autonomous_combat_state state on state.agent=b.id
 where h.era=(select current_era from aeterna_private.world) and h.owner_id is null
 and wealth.home_life_day(h,t) between 6 and 60 and not military_locked(h.code)
 and not exists(select from military_battles m where m.actor=h.id and m.declared_at>t-interval '12 hours')
 order by state.evaluated_at nulls first,random() limit 3 loop
   insert into aeterna_private.autonomous_combat_state values(a.agent_id,t) on conflict(agent) do update set evaluated_at=excluded.evaluated_at;
   if random()>a.weights[1]::numeric/100 then continue;end if;
   own_power:=(military_snapshot(a.id)->>'power')::bigint;
   select h.id,h.code into z from homes h
   where h.id<>a.id and h.era=a.era and wealth.home_life_day(h,t) between 6 and 60
     and (h.owner_id is not null or exists(select from aeterna_private.autonomous_agents b where b.code=h.code and b.active))
     and not military_locked(h.code) and coalesce(military_protected(h.id),'-infinity')<=t
     and (military_snapshot(h.id)->>'power')::bigint*100>=own_power*(cfg->>'honor_pct')::int
     and (military_snapshot(h.id)->>'power')::bigint<=own_power*1.35
     and not exists(select from military_battles m where m.actor=a.id and m.target=h.id and m.declared_at>t-interval '24 hours')
   order by exists(select from military_battles m where m.actor=h.id and m.target=a.id and m.status='resolved' and m.ended_at>t-interval '7 days') desc,
    random()+case when h.owner_id is not null then -0.20 else 0 end limit 1;
   if not found then continue;end if;
   begin
    choice:=random();
    if choice<.10 then perform duel_declare(a.id,z.id,null,t);
    else perform military_declare(a.id,z.id,case when choice<.75 then 'raid' else 'attack' end,false,t);end if;n:=n+1;
   exception when others then raise warning 'Combate autônomo: %',sqlstate;end;
 end loop;
 return n;
end$$;
create or replace function wealth.military_worker() returns int
language plpgsql set search_path=wealth,pg_temp as $$
declare t timestamptz:=clock_timestamp(); n int;
begin
 if (select mode from aeterna_private.vigil for share) is distinct from 'live' then return 0;end if;
 n:=military_resolve_due(t);
 perform autonomous_duel_accept(t);
 perform autonomous_combat(t);
 return n;
end$$;
revoke all on function aeterna_private.agent_life_day(int,timestamptz),aeterna_private.agent_collection_reserve(int,timestamptz,timestamptz),wealth.military_identity(wealth.homes),wealth.autonomous_combat(timestamptz),wealth.autonomous_duel_accept(timestamptz),wealth.military_worker(),wealth.autonomous_trip_budget(),aeterna_private.agent_honor_metrics(int,timestamptz),aeterna_private.agent_titles(int),aeterna_private.agent_refresh_honors(bigint,timestamptz) from public,anon,authenticated;

-- Exactly 20 new profiles distributed across the ten peoples, no legacy row updated.
do $$
declare n int;
begin
 insert into aeterna_private.autonomous_agents(id,name,persona,style,personality,weights,preferences)
 select 20+i,name,persona,style,personality,weights,array['Fortuna','Vitalidade']
 from (values
 (1,'Lysandor','alvor','Bastião','Guardião',array[40,70,80,75,50]),
 (2,'Elyria','alvor','Arcanista','Estrategista',array[75,80,40,80,35]),
 (3,'Vesperyn','nyxel','Sentinela','Explorador',array[66,90,60,45,75]),
 (4,'Nymeris','nyxel','Bastião','Vingativa',array[90,45,35,80,70]),
 (5,'Tharvok','ametis','Sombra','Conquistador',array[85,60,35,65,70]),
 (6,'Ismeria','ametis','Arcanista','Estudiosa',array[30,80,90,70,35]),
 (7,'Solvar','solis','Sentinela','Justiceiro',array[78,50,80,65,50]),
 (8,'Lumara','solis','Sombra','Oportunista',array[65,80,50,70,90]),
 (9,'Aerion','zefiro','Bastião','Aventureiro',array[55,95,60,45,75]),
 (10,'Celestya','zefiro','Arcanista','Estrategista',array[70,80,70,50,65]),
 (11,'Faelorn','florael','Sentinela','Protetor',array[35,85,95,80,30]),
 (12,'Sylvaris','florael','Sombra','Sobrevivente',array[45,90,65,75,70]),
 (13,'Varkesh','coralim','Bastião','Guerreiro',array[95,50,30,55,90]),
 (14,'Emberis','coralim','Sentinela','Vingativa',array[88,60,40,70,60]),
 (15,'Roselyn','rosalia','Sombra','Diplomata',array[45,60,95,85,55]),
 (16,'Miralys','rosalia','Bastião','Justiceira',array[70,75,60,65,50]),
 (17,'Pelagor','aquaris','Sentinela','Explorador',array[60,95,55,60,75]),
 (18,'Nymara','aquaris','Bastião','Guardião',array[45,65,85,75,40]),
 (19,'Rhazek','rubion','Arcanista','Acumulador',array[60,50,45,90,95]),
 (20,'Crimara','rubion','Sombra','Conquistadora',array[85,75,35,60,80])
 ) as s(i,name,persona,style,personality,weights);
 get diagnostics n=row_count;
 if exists(select from aeterna_private.autonomous_agents a join auth.users u on u.id=md5('aeterna-military-autonomous:'||a.code)::uuid) then raise exception 'Identidade militar em conflito';end if;
 if n<>20 then raise exception 'Expansão não integral';end if;
 perform wealth.sync_homes((select current_era from aeterna_private.world));
end$$;
-- Double only the civil scheduler capacity to preserve actions per bot;
-- no new cron schedule. Admin UI must expose matching bounds on promotion.
alter table aeterna_private.autonomous_settings drop constraint autonomous_settings_batch_check,drop constraint autonomous_settings_quota_check;
alter table aeterna_private.autonomous_settings add constraint autonomous_settings_batch_check check(batch between 1 and 8),add constraint autonomous_settings_quota_check check(quota between 1 and 768);
update aeterna_private.autonomous_settings set batch=least(8,batch*2),quota=least(768,quota*2);

commit;
