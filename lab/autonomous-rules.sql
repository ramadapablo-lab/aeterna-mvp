-- LAB ONLY: requires verified production backup and review before deployment.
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
-- Reserved quarter-hours cover the union of concurrent cart routes and field collection.
-- Calendar follows the established daily reset, UTC minus ten hours.
create table aeterna_private.autonomous_collection_slots(
 agent int not null references aeterna_private.autonomous_agents(id),
 slot timestamptz not null,
 primary key(agent,slot)
);
alter table aeterna_private.autonomous_collection_slots enable row level security;
revoke all on aeterna_private.autonomous_collection_slots from public,anon,authenticated;
create function aeterna_private.agent_collection_reserve(agent_id int, start_at timestamptz, end_at timestamptz)
returns boolean language plpgsql set search_path='' as $$
begin
 if end_at<=start_at or end_at-start_at>interval '8 hours' then return false; end if;
 perform pg_advisory_xact_lock(7283180,agent_id);
 if exists (
   with requested as (
    select slot from generate_series(date_bin('15 minutes',start_at,'2000-01-01'),end_at-interval '1 microsecond',interval '15 minutes') slot
   ), relevant_days as (
    select distinct (slot at time zone 'UTC'-interval '10 hours')::date d from requested
   ), combined as (
    select slot from requested union
    select s.slot from aeterna_private.autonomous_collection_slots s join relevant_days d on (s.slot at time zone 'UTC'-interval '10 hours')::date=d.d where s.agent=agent_id
   ) select 1 from combined group by (slot at time zone 'UTC'-interval '10 hours')::date having count(*)>32
 ) then return false;end if;
 insert into aeterna_private.autonomous_collection_slots
 select agent_id,slot from generate_series(date_bin('15 minutes',start_at,'2000-01-01'),end_at-interval '1 microsecond',interval '15 minutes') slot
 on conflict do nothing;
 return true;
end$$;
-- Stable non-login identity for existing military recognition tables. Never used for authorization.
create function wealth.military_identity(h wealth.homes) returns uuid
language sql immutable set search_path='' as $$
 select coalesce(h.owner_id,md5('aeterna-military-autonomous:'||h.code)::uuid)
$$;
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
 v:=replace(v,'then ''rival'' else ''neutral''','then ''rival'' when exists(select from military_battles b where b.status=''resolved'' and ((b.actor=a.id and b.target=z.id) or (b.actor=z.id and b.target=a.id))) then ''rival'' else ''neutral''');
 if v=s or strpos(v,'bot.id is not null')=0 then raise exception 'Mapa incompatível';end if;
 execute v;
 s:=pg_get_functiondef('aeterna_private.agent_turn(aeterna_private.autonomous_agents,integer,timestamptz)'::regprocedure);
 v:=replace(s,'kind:=''campo''; a.farms:=a.farms+1;', 'if not aeterna_private.agent_collection_reserve(a.id,t,t+interval ''150 seconds'') then update aeterna_private.autonomous_agents set due=t+interval ''30 minutes'',activity=''descanso'' where id=a.id; return false;end if; kind:=''campo''; a.farms:=a.farms+1;');
 if v=s then raise exception 'Coleta civil incompatível';end if;
 execute v;
 s:=pg_get_functiondef('wealth.bot_economy(bigint)'::regprocedure);
 v:=replace(s,'and b.active and wealth.bot_active_at(b.id,clock_timestamp())','and b.active and aeterna_private.agent_life_day(b.id,clock_timestamp())<=60');
 v:=replace(v,'if n>0 then perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;end if;',
 'if n>0 and aeterna_private.agent_collection_reserve((select id from aeterna_private.autonomous_agents where code=a.code),clock_timestamp(),clock_timestamp()+make_interval(mins=>(select minutes from catalog where id=x.id))) then perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;end if;');
 if v=s or strpos(v,'agent_collection_reserve')=0 or strpos(v,'wealth.bot_active_at')>0 then raise exception 'Economia incompatível';end if;
 execute v;
end $patch$;
-- Enemies are derived only from public encounters/own battle history.
-- Bot policy limits attempts separately from the common server rules.
create function wealth.autonomous_combat(t timestamptz) returns int
language plpgsql set search_path=wealth,pg_temp as $$
declare a record; z record; n int:=0; own_power bigint; cfg jsonb:=military_rules();
begin
 if not (select enabled and bots and military_enabled from rules) or not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0;end if;
 if not pg_try_advisory_xact_lock(7283120) then return 0;end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 for a in select h.*,b.weights,b.id agent_id from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active
 where h.era=(select current_era from aeterna_private.world) and h.owner_id is null
 and wealth.home_life_day(h,t) between 6 and 60 and not military_locked(h.code)
 and not exists(select from military_battles m where m.actor=h.id and m.declared_at>t-interval '12 hours')
 order by random() limit 3 loop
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
    perform military_declare(a.id,z.id,case when random()<.7 then 'raid' else 'attack' end,false,t);n:=n+1;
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
 perform autonomous_combat(t);
 return n;
end$$;
revoke all on function aeterna_private.agent_life_day(int,timestamptz),aeterna_private.agent_collection_reserve(int,timestamptz,timestamptz),wealth.military_identity(wealth.homes),wealth.autonomous_combat(timestamptz),wealth.military_worker() from public,anon,authenticated;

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
 if n<>20 then raise exception 'Expansão não integral';end if;
 perform wealth.sync_homes((select current_era from aeterna_private.world));
end$$;
commit;
