begin;
set local lock_timeout='5s';
-- Protótipo de homologação, NÃO é uma migração liberada para produção.
-- A idade fica no servidor, separada do calendário da Era.

create table aeterna_private.chronicle_life (
 code text primary key references public.chronicles(chronicle_code) on delete cascade,
 born_at timestamptz not null,
 legacy_anchor boolean not null default false
);
alter table aeterna_private.chronicle_life enable row level security;
revoke all on aeterna_private.chronicle_life from public,anon,authenticated;

-- As crônicas existentes conservam a maior idade entre a registrada e
-- o tempo decorrido desde a criação aprovada pelo servidor; nunca a idade global.
with origins as (
 select chronicle_code,greatest(1,least(63,coalesce(real_day,1))) saved,
 least(now(),case when dados_json->>'createdAt' ~ '^[0-9]{10,16}$'
 then to_timestamp((dados_json->>'createdAt')::bigint/1000.0) else coalesce(created_at,now()) end) origin
 from public.chronicles where owner_id is not null
)
insert into aeterna_private.chronicle_life(code,born_at,legacy_anchor)
select chronicle_code,origin-greatest(0,saved-(1+floor(extract(epoch from (now()-origin))/86400)::int))*interval '24 hours',false
from origins;

-- Conserva a unicidade das recompensas civis já concedidas pelo calendário antigo.
update wealth.reward_grants set event='civil:'||((at at time zone 'UTC'-interval '10 hours')::date)::text||':'||
 case when event ~ '^[0-9]+:daily:' then 'daily:style' else regexp_replace(event,'^[0-9]+:','') end
where event ~ '^[0-9]+:(farm:[0-9]+|daily:.*|family|epoch)$';

create function aeterna_private.start_chronicle_life() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.owner_id is not null then
  insert into aeterna_private.chronicle_life(code,born_at)
  values(new.chronicle_code,clock_timestamp());
 end if;
 return new;
end$$;
create trigger start_chronicle_life after insert on public.chronicles
for each row execute function aeterna_private.start_chronicle_life();
revoke all on function aeterna_private.start_chronicle_life() from public,anon,authenticated;

-- Tempo corrido no servidor: 24 horas completas para cada ano de vida.
-- 1..60: jornada, 61..63: arrebatamento; 64: apto a encerrar a existência.
-- Nenhuma dependência do dia/ano da Era. Não retornar data de nascimento
-- no perfil público, somente a fase quando os pontos de leitura forem adaptados.
create function aeterna_private.life_day(code_in text,at_time timestamptz) returns int
language sql stable set search_path='' as $$
 select least(64,greatest(1,1+floor(extract(epoch from (at_time-born_at))/86400)::int))
 from aeterna_private.chronicle_life where code=code_in
$$;
create function aeterna_private.life_phase(life_day int) returns text
language sql immutable set search_path='' as $$
 select case when life_day is null then null
 when life_day<=5 then 'Infância' when life_day<=20 then 'Juventude'
 when life_day<=44 then 'Maioridade' when life_day<=60 then 'Limiar'
 when life_day<=63 then 'Arrebatamento' else 'Fim da existência' end
$$;
revoke all on function aeterna_private.life_day(text,timestamptz),aeterna_private.life_phase(int) from public,anon,authenticated;

-- Protótipo integrado: depende de relogio-individual.sql. Não publicar isoladamente.

create function aeterna_private.life_calendar_at(t timestamptz) returns table(era int,day int)
language sql stable set search_path='' as $$
 select w.current_era,coalesce((select least(63,aeterna_private.life_day(c.chronicle_code,t))
 from public.chronicles c where c.owner_id=auth.uid()),1)
 from aeterna_private.world w
$$;
create function aeterna_private.life_clock(t timestamptz) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('worldEra',g.era,'worldDay',g.day,
 'lifeDay',least(63,coalesce(aeterna_private.life_day(c.chronicle_code,t),1)),
 'lifeCode',c.chronicle_code,
 'nextBirthday',case when l.born_at is not null then floor(extract(epoch from
   (l.born_at+least(63,greatest(1,aeterna_private.life_day(c.chronicle_code,t)))*interval '24 hours'))*1000)::bigint end)
 from aeterna_private.calendar_at(t) g
 left join public.chronicles c on c.owner_id=auth.uid()
 left join aeterna_private.chronicle_life l on l.code=c.chronicle_code
$$;
revoke all on function aeterna_private.life_calendar_at(timestamptz),aeterna_private.life_clock(timestamptz) from public,anon,authenticated;

do $$
declare s text; t text; sig text;
begin
 -- A idade é do autor autenticado; o realm operacional continua estável.
 -- Estes pontos não consultam a idade do adversário.
 foreach sig in array array[
  'public.save_world(jsonb,timestamptz,integer)',
  'public.world_clock()',
  'public.recharge_activity(jsonb)',
  'public.pulse(jsonb)',
  'public.legacy_play(jsonb)'
 ] loop
  s:=pg_get_functiondef(sig::regprocedure);
  t:=replace(s,'aeterna_private.calendar_at(','aeterna_private.life_calendar_at(');
  if s=t then raise exception 'Calendário incompatível: %',sig;end if;
  if sig='public.world_clock()' then
   t:=replace(t,'''amaravati'',wealth.amaravati_status(auth.uid()),','''amaravati'',wealth.amaravati_status(auth.uid()),''life'',aeterna_private.life_clock(now()),');
   if strpos(t,'''life'',aeterna_private.life_clock(now())')=0 then raise exception 'Relógio incompatível';end if;
  end if;
  -- A troca do dia pessoal das provações não depende mais do reset às 07h.
  if sig='public.save_world(jsonb,timestamptz,integer)' then
   -- Horário da provação deve caber inteiramente no ano individual de vida.
   t:=replace(t,'if snapshot->''raptureTrial''->>''start'' is not null then','if trial>0 and coalesce((snapshot->>''raptureHourLocked'')::boolean,false) and (coalesce((snapshot->>''raptureScheduleAt'')::bigint,0) < (aeterna_private.life_clock(now())->>''nextBirthday'')::bigint-86400000 or coalesce((snapshot->>''raptureScheduleAt'')::bigint,0)+420000+(trial-1)*30000 > (aeterna_private.life_clock(now())->>''nextBirthday'')::bigint) then raise exception ''trial schedule outside life day'';end if;
 if snapshot->''raptureTrial''->>''start'' is not null then');
   t:=replace(t,'or (snapshot->''raptureTrial''->>''start'')::bigint>server_ms+1000','or (snapshot->''raptureTrial''->>''end'')::bigint>(aeterna_private.life_clock(now())->>''nextBirthday'')::bigint or (snapshot->''raptureTrial''->>''start'')::bigint>server_ms+1000');
   t:=replace(t,'(not fresh and j->''raptureTrial''->>''start'' is not null','(coalesce((j->>''raptureDay'')::int,0)=trial and j->''raptureTrial''->>''start'' is not null');
  end if;
  execute t;
 end loop;

 -- O validador de snapshot precisa aceitar a aparência nula das crônicas antigas
 -- e m/f das novas, sem abrir uma lista genérica de chaves arbitrárias.
 s:=pg_get_functiondef('aeterna_private.save_chronicle(jsonb,timestamptz)'::regprocedure);
 t:=replace(s,'when k=any(strings) then','when k=''portraitVariant'' then jsonb_typeof(v)=''null'' or (jsonb_typeof(v)=''string'' and v#>>''{}'' in (''m'',''f'')) when k=any(strings) then');
 if t=s then raise exception 'Validador de aparência incompatível';end if;
 -- Bloqueio do horário da provação acompanha a data de vida, não o dia civil.
 t:=replace(t,'(previous_version at time zone ''UTC'' - interval ''10 hours'')::date=today','coalesce((prior->>''raptureDay'')::int,0)=coalesce((snapshot->>''raptureDay'')::int,0)');
 execute t;

 -- Recompensas por idade: usar a crônica da linha, mesmo em trabalhos do servidor.
 -- Crônicas antigas preservam as mesmas chaves das recompensas já recebidas.
 s:=pg_get_functiondef('wealth.chronicle_rewards()'::regprocedure);
 t:=replace(s,'select day into d from aeterna_private.calendar_at(now());','d:=least(63,coalesce(aeterna_private.life_day(new.chronicle_code,now()),1));');
 if s=t then raise exception 'Recompensas incompatíveis';end if;
 t:=replace(t,'daykey:=d::text||'':'';','daykey:=case when coalesce((select legacy_anchor from aeterna_private.chronicle_life where code=new.chronicle_code),false) then d::text else ''civil:''||((now() at time zone ''UTC''-interval ''10 hours'')::date)::text end||'':'';');
 -- Atividades exclusivas do arrebatamento são identificadas pela provação pessoal.
 t:=replace(t,'daykey||''eternal:','d::text||'':eternal:');
 t:=replace(t,'daykey||''daily:''||k','daykey||''daily:style''');
 t:=replace(t,'(((d-1)%2)+1)','((((select day from aeterna_private.calendar_at(now()))-1)%2)+1)');
 execute t;


end$$;

-- Laboratório: depende das etapas de relógio e progressão. Não publicar isoladamente.

create function wealth.home_life_day(h wealth.homes,t timestamptz) returns int
language sql stable set search_path='' as $$
 select case when h.owner_id is null then least(60,greatest(1,1+floor(extract(epoch from (t-w.origin))/86400)::int))
 else aeterna_private.life_day(h.code,t) end
 from aeterna_private.world w
$$;
revoke all on function wealth.home_life_day(wealth.homes,timestamptz) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION wealth.military_declare(actor_id bigint, target_id bigint, mode_name text, grouped_attack boolean, t timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes;b homes;cal record;bid uuid;asnap jsonb;bsnap jsonb;aa jsonb;ba jsonb;
begin
 if actor_id=target_id or grouped_attack is null or mode_name is null or mode_name not in ('attack','raid') then raise exception 'Ataque inválido';end if;
 perform pg_advisory_xact_lock(7283120);
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 select current_era as era into strict cal from aeterna_private.world;
 
 perform 1 from public.chronicles c join homes h on h.owner_id=c.owner_id and h.code=c.chronicle_code where h.id in (actor_id,target_id) order by h.id for update of c;
 perform resolve(t);
 perform 1 from homes where id in (actor_id,target_id) order by id for update;
 select * into strict a from homes where id=actor_id and era=cal.era and owner_id is not null;
 select * into strict b from homes where id=target_id and era=cal.era;
 if coalesce(wealth.home_life_day(a,t),64) not between 6 and 60 or coalesce(wealth.home_life_day(b,t),64) not between 6 and 60 then raise exception 'Fase protegida';end if;
 if not exists(select from public.chronicles c where c.owner_id=a.owner_id and c.chronicle_code=a.code and not c.is_eternal and not c.is_divo)
 or (b.owner_id is not null and not exists(select from public.chronicles c where c.owner_id=b.owner_id and c.chronicle_code=b.code and not c.is_eternal and not c.is_divo))
 or (b.owner_id is null and not exists(select from aeterna_private.autonomous_agents x where x.code=b.code and x.active)) then raise exception 'Personagem indisponível';end if;
 if military_locked(a.code) or military_locked(b.code) then raise exception 'EM_COMBATE';end if;
 if military_protected(b.id)>t then raise exception 'Alvo protegido';end if;
 aa:=military_allies(cal.era,a.code);ba:=military_allies(cal.era,b.code);
 if aa ? b.code or ba ? a.code or exists(select from military_ex_allies where era=cal.era
   and code_a=least(a.code,b.code) and code_b=greatest(a.code,b.code) and until_at>t)
 then raise exception 'Aliado protegido';end if;
 if exists(select from military_battles where actor=a.id and target=b.id and status='cancelled'
   and ended_at+make_interval(secs=>(military_rules()->>'cancel_attack_seconds')::int)>t) then raise exception 'Aguarde antes de atacar novamente';end if;
 if grouped_attack and jsonb_array_length(aa)=0 then raise exception 'Ataque coletivo exige aliança';end if;
 asnap:=military_snapshot(a.id);bsnap:=military_snapshot(b.id);
 perform military_drop_shield(a.id,t);
 insert into military_battles(era,mode,grouped,actor,target,actor_name,target_name,declared_at,deadline,version,attack_allies,defense_allies,target_stock,excluded_trips)
 values(cal.era,mode_name,grouped_attack,a.id,b.id,coalesce((select player_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code),a.nickname),coalesce((select player_name from public.chronicles where owner_id=b.owner_id and chronicle_code=b.code),b.nickname),t,
   t+make_interval(secs=>(military_rules()->>'attack_seconds')::int),military_rules()->>'version',
   case when grouped_attack then aa else '[]'::jsonb end,ba,
   (select coalesce(jsonb_object_agg(item,jsonb_build_object('qty',qty,'free',free_qty(b.id,item))),'{}') from stock where h=b.id),
   (select coalesce(jsonb_agg(id),'[]') from trips where h=b.id))
 returning id into bid;
 insert into military_participants(battle_id,home_id,code,side,principal,joined_at,snapshot)
 values(bid,a.id,a.code,'attack',true,t,asnap),(bid,b.id,b.code,'defense',true,t,bsnap);
 perform military_notify(bid,t);return bid;
end$function$;

CREATE OR REPLACE FUNCTION wealth.military_reinforce(bid uuid, w bigint, side_name text, t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare b military_battles;a homes;principal_home homes;eligible jsonb;sn jsonb;
begin
 if side_name is null or side_name not in ('attack','defense') then raise exception 'Lado inválido';end if;
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 select * into strict b from military_battles where id=bid and era=(select current_era from aeterna_private.world) for update;
 if b.mode not in ('attack','raid') or b.status<>'preparing' or t>=b.deadline then raise exception 'Preparação encerrada';end if;
 perform 1 from public.chronicles c join homes h on h.owner_id=c.owner_id and h.code=c.chronicle_code where h.id=w for update of c;
 select * into strict a from homes where id=w and era=b.era and owner_id is not null for update;
 if coalesce(wealth.home_life_day(a,t),64) not between 6 and 60 then raise exception 'Fase protegida';end if;
 if not exists(select from public.chronicles c where c.owner_id=a.owner_id and c.chronicle_code=a.code and not c.is_eternal and not c.is_divo) then raise exception 'Personagem indisponível';end if;
 if military_locked(a.code) then raise exception 'EM_COMBATE';end if;
 eligible:=case when side_name='attack' then b.attack_allies else b.defense_allies end;
 select * into strict principal_home from homes where id=case when side_name='attack' then b.actor else b.target end;
 if not (eligible ? a.code) or not (military_allies(b.era,principal_home.code) ? a.code)
 or (select count(*) from military_participants where battle_id=bid and side=side_name)>=4 then raise exception 'Reforço indisponível';end if;
 if exists(select from military_participants p where p.battle_id=bid and p.side<>side_name and
   (military_allies(b.era,a.code) ? p.code or exists(select from military_ex_allies q where q.era=b.era and q.code_a=least(a.code,p.code) and q.code_b=greatest(a.code,p.code) and q.until_at>t))) then raise exception 'Aliado protegido';end if;
 sn:=military_snapshot(a.id);
 if side_name='attack' then perform military_drop_shield(a.id,t);end if;
 insert into military_participants(battle_id,home_id,code,side,principal,joined_at,snapshot)
 values(bid,a.id,a.code,side_name,false,t,sn);
end$function$;

CREATE OR REPLACE FUNCTION wealth.duel_declare(w bigint, target_home bigint, target_group uuid, t timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes;b homes;ga aeterna_private.named_alliances;gb aeterna_private.named_alliances;
 cal record;cfg jsonb:=military_rules();kind text;aa jsonb;ba jsonb;bid uuid:=gen_random_uuid();
 an text;bn text;arena_name text;seconds int;
begin
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 select current_era as era into strict cal from aeterna_private.world;
 if (target_home is null)=(target_group is null) then raise exception 'Desafio indisponível';end if;
 select * into strict a from homes where id=w and era=cal.era and owner_id is not null;
 if coalesce(wealth.home_life_day(a,t),64) not between 6 and 63 then raise exception 'Fase protegida';end if;
 perform 1 from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code and not is_eternal and not is_divo for update;
 if not found or military_locked(a.code) then raise exception 'Personagem indisponível';end if;
 if target_group is null then
   kind:='duel';seconds:=(cfg->>'duel_seconds')::int;
   select * into strict b from homes where id=target_home and era=cal.era and owner_id is not null;
   if coalesce(wealth.home_life_day(b,t),64) not between 6 and 63 or a.id=b.id or b.duel_blocked or military_locked(b.code) or not exists(select from public.chronicles where owner_id=b.owner_id and chronicle_code=b.code and not is_eternal and not is_divo)
   then raise exception 'Adversário indisponível para duelo';end if;
   if exists(select from military_battles where era=cal.era and mode=kind and actor=a.id and target=b.id and status='cancelled'
      and ended_at+make_interval(secs=>(cfg->>'duel_retry_seconds')::int)>t) then raise exception 'Aguarde dez minutos para desafiar novamente';end if;
   aa:=jsonb_build_array(a.code);ba:=jsonb_build_array(b.code);
   select player_name into an from public.chronicles where owner_id=a.owner_id;select player_name into bn from public.chronicles where owner_id=b.owner_id;
 else
   if coalesce(wealth.home_life_day(a,t),64) not between 6 and 60 then raise exception 'Duelo coletivo indisponível no Arrebatamento';end if;
   kind:='alliance_duel';seconds:=(cfg->>'alliance_duel_seconds')::int;
   select g.* into strict ga from aeterna_private.named_alliances g join aeterna_private.named_alliance_members m on m.alliance_id=g.id where m.era=cal.era and m.code=a.code;
   select * into strict gb from aeterna_private.named_alliances where id=target_group and era=cal.era;
   if ga.id=gb.id or gb.duel_policy='blocked' then raise exception 'Aliança indisponível para duelo';end if;
   if exists(select from military_battles where era=cal.era and mode=kind and status='preparing'
    and (attack_alliance in (ga.id,gb.id) or defense_alliance in (ga.id,gb.id))) then raise exception 'Uma aliança já está em duelo';end if;
   if exists(select from military_battles where era=cal.era and mode=kind and attack_alliance=ga.id and defense_alliance=gb.id and status='cancelled'
      and ended_at+make_interval(secs=>(cfg->>'duel_retry_seconds')::int)>t) then raise exception 'Aguarde dez minutos para desafiar novamente';end if;
   select jsonb_agg(code order by code) into aa from aeterna_private.named_alliance_members where alliance_id=ga.id and era=cal.era;
   select jsonb_agg(code order by code) into ba from aeterna_private.named_alliance_members where alliance_id=gb.id and era=cal.era;
   select * into strict b from homes where era=cal.era and ba ? code and owner_id is not null and wealth.home_life_day(homes,t) between 6 and 60 order by (code=gb.leader_code) desc,id limit 1;
   an:=ga.name;bn:=gb.name;
 end if;
 arena_name:=(array['Vale das Cinzas','Planície dos Ecos','Arena do Crepúsculo'])[1+mod(abs(hashtext(bid::text)::bigint),3)::int];
 insert into military_battles(id,era,mode,grouped,actor,target,actor_name,target_name,declared_at,deadline,version,attack_allies,defense_allies,target_stock,excluded_trips,arena,attack_alliance,defense_alliance,frozen_policy,frozen_leader)
 values(bid,cal.era,kind,kind='alliance_duel',a.id,b.id,coalesce(an,a.nickname),coalesce(bn,b.nickname),t,t+make_interval(secs=>seconds),cfg->>'version',aa,ba,'{}','[]',arena_name,ga.id,gb.id,gb.duel_policy,gb.leader_code);
 insert into military_participants(battle_id,home_id,code,side,principal,joined_at,snapshot)
 values(bid,a.id,a.code,'attack',true,t,military_snapshot(a.id));
 perform military_notify(bid,t);
 return bid;
end$function$;

CREATE OR REPLACE FUNCTION wealth.duel_join(bid uuid, w bigint, t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare b military_battles;a homes;cal record;side_name text;group_id uuid;is_first boolean;
begin
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 select current_era as era into strict cal from aeterna_private.world;
 select * into strict b from military_battles where id=bid and era=cal.era and mode in ('duel','alliance_duel') for update;
 if b.status<>'preparing' or t>=b.deadline or cal.era is distinct from (select current_era from aeterna_private.world) then raise exception 'Desafio encerrado';end if;
 select * into strict a from homes where id=w and era=b.era and owner_id is not null;
 if coalesce(wealth.home_life_day(a,t),64) not between 6 and (case when b.mode='duel' then 63 else 60 end) then raise exception 'Fase protegida';end if;
 perform 1 from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code and not is_eternal and not is_divo for update;
 if not found or military_locked(a.code) then raise exception 'Personagem indisponível';end if;
 if b.mode='duel' then
   if a.id<>b.target or b.accepted_at is not null then raise exception 'Aceite indisponível';end if;
   side_name:='defense';
 else
   if b.defense_allies ? a.code then side_name:='defense';group_id:=b.defense_alliance;
   elsif b.attack_allies ? a.code then side_name:='attack';group_id:=b.attack_alliance;
   else raise exception 'Não pertence ao desafio';end if;
   if not exists(select from aeterna_private.named_alliance_members where era=b.era and alliance_id=group_id and code=a.code)
    then raise exception 'Vínculo de aliança encerrado';end if;
   if b.accepted_at is null and (side_name<>'defense' or (b.frozen_policy='leader' and a.code<>b.frozen_leader))
   then raise exception 'Aguarde o aceite autorizado';end if;
 end if;
 select not exists(select from military_participants where battle_id=bid and side=side_name) into is_first;
 if (select count(*) from military_participants where battle_id=bid and side=side_name)>=4 then raise exception 'Equipe completa';end if;
 insert into military_participants(battle_id,home_id,code,side,principal,joined_at,snapshot)
 values(bid,a.id,a.code,side_name,is_first,t,military_snapshot(a.id));
 if b.accepted_at is null then update military_battles set accepted_at=t where id=bid;end if;
 perform military_notify(bid,t);
end$function$;

CREATE OR REPLACE FUNCTION wealth.military_snapshot(w bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes; j jsonb; style_name text; d int; equipment jsonb; counters jsonb; fortlevels int[];decor int;
begin
 select * into strict a from homes where id=w and era=(select current_era from aeterna_private.world);
 d:=coalesce(wealth.home_life_day(a,now()),64);
 if a.owner_id is null then
   select gear,style into strict j,style_name from aeterna_private.autonomous_agents where code=a.code and active;
 else
   select dados_json,style into strict j,style_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code;
 end if;
 select coalesce(jsonb_object_agg(effect,v),'{}') into equipment from (
  select c.effect,sum(greatest(0,c.value)) v from places p join catalog c on c.id=p.item
  where p.h=w and c.kind='gear' and p.slot=c.slot and c.effect in ('attack','defense','speed','focus') group by c.effect
 ) s;
 -- Contrapeso em pontos, maior item por estilo (não empilha dois iguais).
 select coalesce(jsonb_object_agg(effect,v),'{}') into counters from (
  select c.effect,greatest(0,c.value) v
  from places p join catalog c on c.id=p.item where p.h=w and c.kind='counter'
  and p.slot in ('natural','choice') and c.effect in ('Bastião','Sombra','Sentinela','Arcanista') order by c.value desc,p.slot,c.id limit 1
 ) s;
 select coalesce(array_agg(a.forts[i]),'{}') into fortlevels from
 (select distinct u i from unnest(a.armed) u where u between 1 and 3) s;
 select coalesce(sum(v),0)::int into decor from (select c.military_defense_points v from places p join catalog c on c.id=p.item where p.h=w and p.slot~'^d[0-9]+$' and c.kind='decor' and c.recipe is not null order by v desc limit 4) q;
 return military_components(style_name,d,j,equipment||jsonb_build_object('counters',counters),a.home,fortlevels,decor,a.inherited_attack,a.inherited_defense)
  ||jsonb_build_object('code',a.code,'generation',a.generation,'portrait_variant',wealth.portrait_variant(a),'portrait_tier',wealth.portrait_tier(d),'portrait_people',a.people);
end$function$;

CREATE OR REPLACE FUNCTION wealth.scout(a wealth.homes, b wealth.homes, t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare snap jsonb; d int;
begin
 if exists(select from ravens where h=a.id and ready>t) then raise exception 'Corvo em recarga';end if;
 if coalesce(wealth.home_life_day(a,t),64) not between 6 and 60 or coalesce(wealth.home_life_day(b,t),64) not between 6 and 60 then raise exception 'Fase protegida';end if;
 d:=wealth.home_life_day(b,t);
 select map_profile(b,a,d)||jsonb_build_object('at',t,'visual',habitat_visual(b.id,t),'home',b.home,'armazem',b.depot,'places',coalesce((select jsonb_object_agg(slot,item) from places where h=b.id),'{}'),
 'resources',coalesce((select jsonb_object_agg(item,qty) from stock where h=b.id),'{}'),
 'forts',to_jsonb(b.forts),'armed',to_jsonb(b.armed),'escudo',protection(b.id),'egide',case when b.charges>0 then b.aegis end,
 'years',least(72,9+d),'level',greatest(1,coalesce(least(18,floor((round(d*6570.0/59)+coalesce((c.dados_json->>'bonusGameDays')::int,0))/365)::int),0)+coalesce((c.dados_json->>'expeditionsTotal')::int,0)/25,coalesce((select max(floor_level) from aeterna_private.legacies where code=b.code and era=b.era),0)),
 'runes',coalesce(c.dados_json->'equippedRunes',j->'runes'),'attributes',coalesce(c.dados_json->'attributes','{}'))
 into snap from (select 1) seed left join public.chronicles c on c.owner_id=b.owner_id and c.chronicle_code=b.code
 left join lateral (select x j from aeterna_private.agent_profiles() x where x->>'code'=b.code) bot on true;
 if b.cloak>t then snap:='{"oculto":true}'::jsonb;end if;
 insert into ravens(h,target,bird,arrival,ready,snapshot) values(a.id,b.id,1,t+interval '10 seconds',t+interval '10 minutes',snap);
 if b.owner_id is not null then
   insert into public.wealth_signal(recipient,at,scout_name) values(b.owner_id,t,coalesce((select player_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code),a.nickname));
 end if;
end$function$;

CREATE OR REPLACE FUNCTION wealth.map_profile_pre_duel(z wealth.homes, a wealth.homes, d integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select jsonb_build_object('id',z.id,'code',z.code,'name',coalesce(c.player_name,bot.name,z.nickname),'people',coalesce(c.creature_id,bot.persona,z.people),
 'style',coalesce(c.style,bot.style,z.style),'power',coalesce((select power from public.world_profiles() where code=z.code),(select (j->>'power')::int from aeterna_private.agent_profiles() j where j->>'code'=z.code),0),
 'phase',case when c.is_divo then 'Divo' when c.is_eternal then 'Etéreo' else aeterna_private.life_phase(wealth.home_life_day(z,now())) end,
 'titles',coalesce(c.dados_json->'unlockedTitles','[]'::jsonb),'alliance',exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=z.code and p.era=z.era),
 'relation',case when z.id=a.id then 'self' when coalesce(wealth.home_life_day(z,now()),64) not between 6 and 60 then 'protected' when exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=z.code and p.era=z.era) then 'ally' when exists(select from aeterna_private.conflicts f where f.era=z.era and ((f.actor=a.code and f.target=z.code) or (f.actor=z.code and f.target=a.code))) then 'rival' else 'neutral' end)
 from (select 1) seed left join public.chronicles c on c.owner_id=z.owner_id and c.chronicle_code=z.code
 left join aeterna_private.autonomous_agents bot on bot.code=z.code and bot.active
$function$;

CREATE OR REPLACE FUNCTION wealth.map_profile(z wealth.homes, a wealth.homes, d integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select map_profile_pre_duel(z,a,d)||jsonb_build_object('portrait_variant',wealth.portrait_variant(z),'portrait_tier',case when exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and (c.is_eternal or c.is_divo)) then 4 else wealth.portrait_tier(wealth.home_life_day(z,now())) end,'coward_until',case when z.military_coward_until>now() then z.military_coward_until end,'power', (wealth.military_snapshot(z.id)->>'power')::bigint,'shield_active',coalesce(wealth.military_protected(z.id)>now(),false),'generation',z.generation,'duel_blocked',z.duel_blocked,
 'duel_eligible',wealth.home_life_day(z,now()) between 6 and 63 and wealth.home_life_day(a,now()) between 6 and 63 and z.owner_id is not null and exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and not c.is_eternal and not c.is_divo))
$function$;

CREATE OR REPLACE FUNCTION public.riches(req jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare
 a homes;b homes;r rules;cal record;t timestamptz;act text:=req->>'op';k text:=req->>'item';
 n int:=coalesce((req->>'qty')::int,1);i bigint:=(req->>'id')::bigint;
 reply jsonb;view_name text:=req->>'view';admin_ok boolean:=false;price int;
begin
 perform aeterna_private.gate('wealth'); if act is distinct from 'read' then perform wealth.military_guard(); end if;
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict r from rules;
 if r.enabled is not true then raise exception 'Riquezas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 t:=clock_timestamp();
 select * into cal from aeterna_private.life_calendar_at(t);
 if cal.era<>(select current_era from aeterna_private.world) then raise exception 'Troca de Era';end if;
 if not exists(select from homes where era=cal.era and owner_id=auth.uid()) or view_name='map' then perform sync_homes(cal.era);end if;
 perform resolve(t);
 select z.* into strict a from homes z join public.chronicles c on z.owner_id=c.owner_id and z.code=c.chronicle_code where z.owner_id=auth.uid() and z.era=cal.era for update of z;
 if act is distinct from 'read' then
   if (req->>'home')::bigint is distinct from a.id or (req->>'rev')::bigint is distinct from a.revision then raise exception 'Estado desatualizado';end if;
   update homes set revision=revision+1 where id=a.id;
 end if;
 if act='read' then null;
 elsif act='collect' then perform send_cart(a.id,k,n,req->>'boost');
 elsif act in ('depot','home','fort','craft') then perform queue_production(a.id,act,k,n,t);
 elsif act='recycle' then perform produce(a.id,k,true);
 elsif act='discard' then
   if n is null or n<1 or not exists(select from catalog where id=k and kind in ('material','decor','aspect','use')) or (k='seal' and a.seal) then raise exception 'Item não pode ser descartado';end if;
   if free_qty(a.id,k)<n then raise exception 'Retire os itens equipados e confira a quantidade livre antes de descartar';end if;
   perform put(a.id,k,-n);
 elsif act='place' then perform place(a.id,k,req->>'slot');
 elsif act='move' then
   if i not between 1 and r.slots[a.home] or n not between 1 and r.slots[a.home] or i is null then raise exception 'Espaço inválido';end if;
   update places set slot='swap' where h=a.id and slot='d'||i;
   update places set slot='d'||i where h=a.id and slot='d'||n;
   update places set slot='d'||n where h=a.id and slot='swap';
 elsif act='arm' and n between 1 and 4 and a.forts[n]>0 then
   if n=any(a.armed) then update homes set armed=array_remove(armed,n) where id=a.id;
   elsif cardinality(a.armed)<2 then update homes set armed=array_append(armed,n) where id=a.id;
   else raise exception 'Duas defesas já equipadas';end if;
 elsif act='shop' and r.shop then
   if k='aegis' and not r.war then raise exception 'Égide aguarda definição militar';end if;
   select c.price into strict price from catalog c where id=k and c.price>=50 and k<>'seal';
   if (req->>'expected_price')::int is distinct from price then raise exception 'Preço atualizado. Recarregue o Mercado';end if;
   if n not between 1 and 100 or (n<>1 and not exists(select from catalog where id=k and kind='material')) then raise exception 'Quantidade inválida';end if;
   if a.gold<price*n then raise exception 'Áureos insuficientes';end if;
   perform put(a.id,k,n*(select lot from catalog where id=k));
   update homes set gold=gold-price*n where id=a.id;
 elsif act='use' and k in ('produce_10','produce_30','produce_60','produce_180') then
   if not r.shop then raise exception 'Aceleradores ainda indisponíveis';end if;
   perform production_boost_add(a.id,k,n,t);
 elsif act='use' and k in ('wind','breath','collect_60','collect_180') then
   if not r.shop then raise exception 'Aceleradores ainda indisponíveis';end if;
   perform collection_boost_add(a.id,k,n,t);
 elsif act='use' and k in ('small','large','shield_24h','shield_48h') then
   if not r.shop then raise exception 'Proteções ainda indisponíveis';end if;
   perform shield_add(a.id,k,n,t);
 elsif act='use' and k='caravan' then
   if a.caravan_until>t then raise exception 'Caravana já está ativa';end if;
   perform put(a.id,k,-1);update homes set caravan_until=t+interval '24 hours' where id=a.id;
 elsif act='use' and (r.war or (k='cloak' and r.scouting)) then perform activate(a,k,t);
 elsif act='sell' and r.market then perform sell(a.id,k,n,(req->>'price')::int);
 elsif act='cancel' then update orders set qty=0 where id=i and h=a.id;
 elsif act='buy' and r.market then perform buy(a.id,i,n);
 elsif ((act='scout' and r.scouting) or (act='invade' and r.war)) and cal.day between 6 and 60 then
   select * into strict b from homes where id=i and era=a.era and id<>a.id for update;
   if exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era
     where p.actor=a.code and p.target=b.code and p.era=a.era) then raise exception 'Aliado';end if;
   if coalesce(wealth.home_life_day(b,t),64) not between 6 and 60 then raise exception 'Fase protegida';end if;
   if act='scout' then perform scout(a,b,t);else reply:=invade(a,b,t);end if;
 elsif act in ('say','report','mute','hide','ban') and r.chat and cal.day>5 then perform speak(a,act,i,req->>'body',t);
 elsif act='unmute' and r.chat then delete from muted where h=a.id and other=i;
 else raise exception 'Operação bloqueada';end if;
 perform flush(a.id);
 select * into a from homes where id=a.id;
 admin_ok:=coalesce(public.asc_admin(),false);
 return jsonb_build_object('me',to_jsonb(a)-'owner_id','day',cal.day,'room',room(a.id),'visual',habitat_visual(a.id,t),'result',reply,
 'rules',case when req->>'init'='yes' then (to_jsonb(r)-'words')||jsonb_build_object('home_recipes',home_recipes(),'depot_recipes',depot_recipes(),'military_rules',military_rules(),'production_times',production_times(),'aureos_packs',jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5,'bonus',0),jsonb_build_object('name','Algibeira de Áureos','gold',500,'brl',10,'bonus',0),jsonb_build_object('name','Baú de Áureos','gold',1050,'brl',20,'bonus',5),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',50,'bonus',10),jsonb_build_object('name','Tesouro de Amaravati','gold',5750,'brl',100,'bonus',15),jsonb_build_object('name','Tesouro Ancestral','gold',12000,'brl',200,'bonus',20))) end,
 'catalog',case when req->>'init'='yes' then (select jsonb_object_agg(c.id,to_jsonb(c)) from catalog c) end,
 'stock',(select jsonb_object_agg(item,jsonb_build_array(qty,waiting,free_qty(h,item))) from stock where h=a.id),
 'places',(select jsonb_object_agg(slot,item) from places where h=a.id),
 'production',(select jsonb_agg(j order by j.due,j.kind,j.job_key) from production_jobs j where j.h=a.id),
 'trips',(select jsonb_agg(x) from trips x where h=a.id),
 'notices',(select jsonb_agg(u) from (select at,body from notices where h=a.id order by id desc limit 6) u),
 'people',case when view_name='map' then (select jsonb_agg(wealth.map_profile(z,a,cal.day)) from homes z where z.era=a.era and (exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code) or exists(select from aeterna_private.autonomous_agents bot where bot.code=z.code and bot.active))) end,
 'birds',case when view_name='map' then (select jsonb_agg(u) from (select id,target,bird,arrival,ready,report from ravens where h=a.id and arrival>t-interval '24 hours' order by id desc) u) end,
 'orders',case when view_name='market' and r.market then (select jsonb_agg(o order by o.id) from orders o join homes z on o.h=z.id where z.era=a.era and o.expires>t and o.qty>0) end,
 'admin',admin_ok,'muted',(select jsonb_agg(other) from muted where h=a.id),
 'messages',case when view_name='chat' and r.chat and cal.day>5 then (select jsonb_agg(u order by u.id) from
   (select m.id,z.nickname,m.body,m.at,case when admin_ok then (select count(*) from reports where msg=m.id) end flags
   from messages m join homes z on m.h=z.id where z.era=a.era and m.at>=t-interval '7 days' and not m.hidden
   and not exists(select from muted where h=a.id and other=m.h) order by m.id desc limit 50) u) end);
end$function$;

CREATE OR REPLACE FUNCTION public.named_alliance_room(req jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 cal record; me public.chronicles; g aeterna_private.named_alliances;
 op text:=coalesce(req->>'op','read'); target_player text; title text; msg text; gid uuid;
begin
 if public.pin_ready() is not true or auth.uid() is null then raise insufficient_privilege; end if;
 if op<>'read' then
   perform aeterna_private.gate('partner'); if op<>'send' then perform wealth.military_guard(); end if;
   perform aeterna_private.roll_world();
   perform 1 from aeterna_private.world for share;
   perform pg_advisory_xact_lock(7283103);
 end if;
 select * into me from public.chronicles where owner_id=auth.uid() and not is_eternal and not is_divo;
 select * into cal from aeterna_private.life_calendar_at(now());
 if me.chronicle_code is null or cal.day not between 6 and 60 or cal.era is distinct from (select current_era from aeterna_private.world) then
   if op='read' then return jsonb_build_object('eligible',false); end if;
   raise insufficient_privilege;
 end if;
 select a.* into g from aeterna_private.named_alliance_members m join aeterna_private.named_alliances a on a.id=m.alliance_id where m.era=cal.era and m.code=me.chronicle_code;
 target_player:=req->>'target';
 if op='create' then
   if g.id is not null then raise exception 'ALREADY_MEMBER'; end if;
   title:=btrim(coalesce(req->>'name',''));
   if char_length(title) not between 1 and 40 or title ~ '[[:cntrl:]]' then raise exception 'INVALID_NAME'; end if;
   insert into aeterna_private.named_alliances(era,name,leader_code) values(cal.era,title,me.chronicle_code) returning * into g;
   insert into aeterna_private.named_alliance_members values(g.id,cal.era,me.chronicle_code);
   delete from aeterna_private.named_alliance_invites where era=cal.era and target_code=me.chronicle_code;
 elsif op='rename' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   title:=btrim(coalesce(req->>'name',''));
   if char_length(title) not between 1 and 40 or title ~ '[[:cntrl:]]' then raise exception 'INVALID_NAME'; end if;
   update aeterna_private.named_alliances set name=title where id=g.id returning * into g;
 elsif op='invite' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   if target_player is null or target_player=me.chronicle_code or not exists(select 1 from public.chronicles where chronicle_code=target_player and owner_id is not null and not is_eternal and not is_divo and aeterna_private.life_day(chronicle_code,now()) between 6 and 60) then raise insufficient_privilege; end if;
   if exists(select 1 from aeterna_private.named_alliance_members where era=cal.era and code=target_player) then raise exception 'ALREADY_MEMBER'; end if;
   if exists(select 1 from aeterna_private.named_alliance_invites where alliance_id=g.id and target_code=target_player) then null;
   elsif (select count(*) from aeterna_private.named_alliance_members where alliance_id=g.id)+(select count(*) from aeterna_private.named_alliance_invites where alliance_id=g.id)>=4 then raise exception 'TEAM_FULL';
   else insert into aeterna_private.named_alliance_invites values(g.id,cal.era,target_player);
   end if;
 elsif op='cancel' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   delete from aeterna_private.named_alliance_invites where alliance_id=g.id and target_code=target_player;
 elsif op in ('accept','decline') then
   gid:=(req->>'alliance_id')::uuid;
   if not exists(select 1 from aeterna_private.named_alliance_invites where alliance_id=gid and era=cal.era and target_code=me.chronicle_code) then raise insufficient_privilege; end if;
   if op='accept' then
     if g.id is not null then raise exception 'ALREADY_MEMBER'; end if;
     if (select count(*) from aeterna_private.named_alliance_members where alliance_id=gid)>=4 then raise exception 'TEAM_FULL'; end if;
     insert into aeterna_private.partners(era,actor,target)
       select cal.era,me.chronicle_code,m.code from aeterna_private.named_alliance_members m where m.alliance_id=gid
       union all select cal.era,m.code,me.chronicle_code from aeterna_private.named_alliance_members m where m.alliance_id=gid
       on conflict do nothing;
     insert into aeterna_private.named_alliance_members values(gid,cal.era,me.chronicle_code);
     delete from aeterna_private.named_alliance_invites where era=cal.era and target_code=me.chronicle_code;
     select * into g from aeterna_private.named_alliances where id=gid;
   else delete from aeterna_private.named_alliance_invites where alliance_id=gid and target_code=me.chronicle_code;
   end if;
 elsif op in ('leave','remove') then
   if g.id is null then raise insufficient_privilege; end if;
   if op='remove' and g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   if op='leave' then target_player:=me.chronicle_code; end if;
   if target_player is null or target_player=g.leader_code or not exists(select 1 from aeterna_private.named_alliance_members where alliance_id=g.id and code=target_player) then raise insufficient_privilege; end if;
   if wealth.military_locked(target_player) then raise exception 'EM_COMBATE';end if; delete from aeterna_private.partners p where p.era=cal.era and ((p.actor=target_player and p.target in (select code from aeterna_private.named_alliance_members where alliance_id=g.id)) or (p.target=target_player and p.actor in (select code from aeterna_private.named_alliance_members where alliance_id=g.id)));
   delete from aeterna_private.named_alliance_members where alliance_id=g.id and code=target_player;
   if op='leave' then g:=null; end if;
 elsif op='dissolve' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   if exists(select from aeterna_private.named_alliance_members m where m.alliance_id=g.id and wealth.military_locked(m.code)) then raise exception 'EM_COMBATE';end if; delete from aeterna_private.partners p where p.era=cal.era and p.actor in (select code from aeterna_private.named_alliance_members where alliance_id=g.id) and p.target in (select code from aeterna_private.named_alliance_members where alliance_id=g.id);
   delete from aeterna_private.named_alliances where id=g.id;
   g:=null;
 elsif op='send' then
   if g.id is null then raise insufficient_privilege; end if;
   msg:=btrim(coalesce(req->>'body',''));
   if char_length(msg) not between 1 and 300 then raise exception 'INVALID_MESSAGE'; end if;
   if exists(select 1 from public.named_alliance_chat where alliance_id=g.id and sender_code=me.chronicle_code and created_at>now()-interval '3 seconds') then raise exception 'CHAT_RATE_LIMIT'; end if;
   insert into public.named_alliance_chat(alliance_id,sender_code,sender_name,body) values(g.id,me.chronicle_code,coalesce(me.player_name,me.chronicle_code),msg);
   delete from public.named_alliance_chat where alliance_id=g.id and id in (select id from public.named_alliance_chat where alliance_id=g.id order by id desc offset 100);
 elsif op<>'read' then raise exception 'INVALID_ACTION';
 end if;
 return jsonb_build_object('eligible',true,'me',me.chronicle_code,
  'group',case when g.id is not null then jsonb_build_object('id',g.id,'name',g.name,'leader',g.leader_code,
  'members',coalesce((select jsonb_agg(jsonb_build_object('code',m.code,'name',c.player_name) order by (m.code=g.leader_code) desc,m.code) from aeterna_private.named_alliance_members m join public.chronicles c on c.chronicle_code=m.code where m.alliance_id=g.id),'[]'::jsonb),
  'pending',case when g.leader_code=me.chronicle_code then coalesce((select jsonb_agg(jsonb_build_object('code',i.target_code,'name',c.player_name)) from aeterna_private.named_alliance_invites i join public.chronicles c on c.chronicle_code=i.target_code where i.alliance_id=g.id),'[]'::jsonb) else '[]'::jsonb end,
  'messages',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'sender',x.sender_name,'code',x.sender_code,'generation',x.generation,'coward_until',x.coward_until,'body',x.body,'created_at',x.created_at) order by x.id) from (select * from public.named_alliance_chat where alliance_id=g.id order by id desc limit 100) x),'[]'::jsonb)
  ) else null end,
  'invites',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'name',a.name,'leader',c.player_name)) from aeterna_private.named_alliance_invites i join aeterna_private.named_alliances a on a.id=i.alliance_id join public.chronicles c on c.chronicle_code=a.leader_code where i.era=cal.era and i.target_code=me.chronicle_code),'[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.named_alliance_chat_access(group_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(public.pin_ready(),false) and exists(
    select 1 from aeterna_private.named_alliance_members m
    join public.chronicles c on c.chronicle_code=m.code
    cross join aeterna_private.life_calendar_at(now()) cal
    where m.alliance_id=group_id and m.era=cal.era and cal.day between 6 and 60
      and m.era=(select current_era from aeterna_private.world)
      and c.owner_id=auth.uid() and not c.is_eternal and not c.is_divo
  )
$function$;

CREATE OR REPLACE FUNCTION public.duel_action(req jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.chronicles;w bigint;bid uuid;op text:=req->>'op';p text;cal record;t timestamptz;updated int;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 if op is null or op not in ('declare','join','cancel','block','policy') then raise exception 'Ação de duelo inválida';end if;
 perform wealth.military_resolve_due(clock_timestamp());
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 if not (select enabled and military_enabled from wealth.rules) then raise exception 'Guerra indisponível';end if;
 select * into strict c from public.chronicles where owner_id=auth.uid() for update;
 select id into strict w from wealth.homes where owner_id=auth.uid() and code=c.chronicle_code and era=(select current_era from aeterna_private.world);
 t:=clock_timestamp();
 if op in ('declare','join') and (req->>'expected')::timestamptz is distinct from c.last_seen then raise exception 'Sessão desatualizada';end if;
 if op='declare' then bid:=wealth.duel_declare(w,(req->>'target')::bigint,(req->>'alliance')::uuid,t);
 elsif op='join' then bid:=(req->>'battle_id')::uuid;perform wealth.duel_join(bid,w,t);
 elsif op='cancel' then
   bid:=(req->>'battle_id')::uuid;
   if not exists(select from wealth.military_battles where id=bid and mode in ('duel','alliance_duel')) then raise exception 'Duelo inválido';end if;
   perform wealth.military_cancel(bid,w,t);
 else
   if wealth.military_locked(c.chronicle_code) then raise exception 'EM_COMBATE';end if;
   select * into strict cal from aeterna_private.life_calendar_at(t);
   if c.is_eternal or c.is_divo or cal.day not between 6 and 63 then raise exception 'Fase protegida';end if;
   if op='block' then
     if jsonb_typeof(req->'blocked') is distinct from 'boolean' then raise exception 'Política inválida';end if;
     update wealth.homes set duel_blocked=(req->>'blocked')::boolean where id=w;
   else
     p:=req->>'policy';if p is null or p not in ('blocked','leader','any') or cal.day>60 then raise exception 'Política inválida';end if;
     update aeterna_private.named_alliances g set duel_policy=p where g.era=cal.era and g.leader_code=c.chronicle_code
     and exists(select from aeterna_private.named_alliance_members m where m.alliance_id=g.id and m.code=c.chronicle_code and m.era=g.era);
     get diagnostics updated=row_count;if updated<>1 then raise insufficient_privilege;end if;
   end if;
 end if;
 return jsonb_build_object('battle_id',bid,'last_seen',c.last_seen,'shieldExpiresAt',coalesce(c.dados_json->'shieldExpiresAt','0'),'shieldDays',coalesce(c.dados_json->'shieldDays','0'),'autoProtHours',coalesce(c.dados_json->'autoProtHours','0'));
end$function$;

CREATE OR REPLACE FUNCTION public.military_self()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.chronicles; w bigint;d int;p jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict c from public.chronicles where owner_id=auth.uid();
 d:=coalesce(aeterna_private.life_day(c.chronicle_code,now()),64);
 select id into w from wealth.homes where owner_id=auth.uid() and code=c.chronicle_code
  and era=(select current_era from aeterna_private.world);
 if w is null then p:=wealth.military_components(c.style,d,c.dados_json,'{}',1,'{}',0);
 else p:=wealth.military_snapshot(w);end if;
 return jsonb_build_object('rules',wealth.military_rules(),'profile',p,'war_enabled',(select enabled and military_enabled from wealth.rules));
end$function$;

CREATE OR REPLACE FUNCTION public.world_profiles()
 RETURNS TABLE(code text, traits jsonb, protection timestamp with time zone, power integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select c.chronicle_code,
 case when r.public_traits then (select jsonb_object_agg(k,v) from jsonb_each(case when jsonb_typeof(c.dados_json->'p22'->'traits')='object' then c.dados_json->'p22'->'traits' else '{}' end) e(k,v)
 where k=any(string_to_array('coragem compaixão ambição prudência lealdade astúcia mentiroso traidor manipulador impiedoso vingativo oportunista ganancioso corrupto intimidador egoísta',' ')) and jsonb_typeof(v)='number' and v>'0'::jsonb) end,
 aeterna_private.safe_until(c),
 coalesce(case when h.id is not null then (wealth.military_snapshot(h.id)->>'power')::integer
 when c.style in ('Bastião','Sombra','Sentinela','Arcanista') then
 (wealth.military_components(c.style,coalesce(aeterna_private.life_day(c.chronicle_code,now()),64),c.dados_json,'{}',1,'{}',0)->>'power')::integer end,0)
 from public.chronicles c left join aeterna_private.presence_rules r on r.code=c.chronicle_code
 left join wealth.homes h on h.owner_id=c.owner_id and h.code=c.chronicle_code and h.era=(select current_era from aeterna_private.world)
 where c.owner_id is not null and (select public.pin_ready())
$function$;

CREATE OR REPLACE FUNCTION public.asc_scan()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 if (select mode from aeterna_private.vigil for share)='maintenance' then return; end if;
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
      max_steps:=24+
   coalesce((select sum(paid) from aeterna_private.legacies where code=r.chronicle_code and cycle=r.cycle),0)+case when r.d<=60 then
        10*70+4*10+105+30+
        (select coalesce(sum(case v when 'r1' then 320 when 'r2' then 320 when 'r3' then 400 when 'r4' then 400 else 500 end),0)
          from jsonb_array_elements_text(j->'completedRare') v)
        else 853+3*60+3*60+50+30+10 end
        +(select coalesce(sum(greatest(0,case when x.actor=r.chronicle_code then x.amount else -x.amount end)),0)
          from aeterna_private.conflicts x where (x.actor=r.chronicle_code or x.target=r.chronicle_code)
          and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle)
         +62*50+500+100*(select count(*) from jsonb_array_elements(j->'chestItems') i where i->>'type'='steps_100' and i->>'used'='true')
        +case when r.d=1 then 120 else 0 end;
      reasons:=array_remove(array[
        case when r.current_steps::bigint-r.steps>max_steps or r.current_steps<0 then 'Passos acima do limite' end,
        case when exp_count>least(61,r.d+1)*10 or exp_count-r.expeditions>10 or (j->>'expeditionsToday')::int>10
          or (j->>'expeditionCharges')::int>case when j->>'part1Version' in ('4','5','6','7') then 5 else 10 end or (j->>'farmSessionsToday')::int>4 then 'Expedições ou coletas' end,
        case when r.wins>r.victories+(select count(*) from aeterna_private.conflicts x where (x.actor=r.chronicle_code and x.won or x.target=r.chronicle_code and not x.won) and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle) or (aeterna_private.life_day(r.chronicle_code,now())<=5 and r.wins>0) or (j->>'soloRaidsToday')::int>3
          or (j->>'teamRaidsToday')::int>4 then 'Vitórias sem conflito' end,
        case when r.d>aeterna_private.life_day(r.chronicle_code,now()) or r.years>73 or (j->>'raptureDay')::int>greatest(0,r.d-60)
          then 'Idade ou fase' end,
        case when rune_count-r.runes>case when r.d<=60 then 14 else 3 end
          or rune_count>exp_count+4*least(r.d+1,61)+3*greatest(0,r.d-60)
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
end $function$;

-- Apenas marco de fase, nunca idade precisa nem data de nascimento.
create or replace view public.aeterna_public_profiles as
 select c.chronicle_code,c.player_name,c.creature_id,c.style,
 case when c.is_eternal or c.is_divo then 61 when age.d<=5 then 1 when age.d<=20 then 6 when age.d<=44 then 21 when age.d<=60 then 45 else 61 end as real_day,
 0 as years,0 as steps,c.raids_won,c.defenses_won,c.rares_completed,c.is_eternal,c.is_divo,
 case when c.dados_json->>'portraitVariant' in ('m','f') then c.dados_json->>'portraitVariant' end as portrait_variant
 from public.chronicles c left join aeterna_private.chronicle_life l on l.code=c.chronicle_code
 cross join lateral (select coalesce(least(64,greatest(1,1+floor(extract(epoch from (now()-l.born_at))/86400)::int)),1) d) age
 where c.owner_id is not null;

-- Laboratório: encerramento individual e continuidade mundial.
-- Depende dos três protótipos de relógio anteriores; ainda não é migração de produção.

alter table aeterna_private.finalists add column closed_at timestamptz;
update aeterna_private.finalists f set closed_at=coalesce((select e.closed_at from aeterna_private.era_end e where e.era=f.era),now());
alter table aeterna_private.finalists alter column closed_at set not null,alter column closed_at set default now();
alter table aeterna_private.finalists drop constraint finalists_era_fkey,drop constraint finalists_pkey;
alter table aeterna_private.finalists add primary key(code);
create index finalists_owner_closed on aeterna_private.finalists(owner_id,closed_at desc);
-- Uma virada de Era é apenas um registro de calendário. Não zerar os Autônomos.
drop trigger autonomous_close on aeterna_private.era_end;
create function aeterna_private.agent_calendar_at(t timestamptz) returns table(era int,day int)
language sql stable set search_path='' as $$
 select current_era,least(60,greatest(1,1+floor(extract(epoch from (t-origin))/86400)::int)) from aeterna_private.world
$$;
revoke all on function aeterna_private.agent_calendar_at(timestamptz) from public,anon,authenticated;
-- current_era passa a ser a chave estável do reino; calendar_at é a Era exibida.
create or replace function aeterna_private.roll_world() returns void
language plpgsql security definer set search_path='' as $$
declare e int; target int; base timestamptz; c record; ending timestamptz; ending_era int; qualified boolean; medals bigint; t timestamptz:=now();
begin
 if (select mode from aeterna_private.vigil for share)='maintenance' then return;end if;
 select current_era,origin into e,base from aeterna_private.world;
 select era into target from aeterna_private.calendar_at(t);
 if not exists(select from aeterna_private.chronicle_life l join public.chronicles ch on ch.chronicle_code=l.code
 where ch.owner_id is not null and l.born_at<=t-interval '1440 hours' and
 (l.born_at<=t-interval '1512 hours' or exists(select from aeterna_private.named_alliance_members m where m.code=ch.chronicle_code)
 or exists(select from aeterna_private.named_alliance_invites i where i.target_code=ch.chronicle_code)))
 and not (target>e and not exists(select from aeterna_private.era_end x where x.era=target-1)) then return;end if;
 -- Mesma ordem de bloqueios do motor militar. Uma batalha já iniciada termina normalmente.
 perform pg_advisory_xact_lock(7283120);
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 perform pg_advisory_xact_lock(7283103);
 insert into aeterna_private.era_end(era,closed_at)
 select i,base+interval '10 hours'+(63*i)*interval '24 hours'
 from generate_series(e,target-1) i on conflict do nothing;
 for c in select ch.*,l.born_at from public.chronicles ch
 join aeterna_private.chronicle_life l on l.code=ch.chronicle_code
 where ch.owner_id is not null and l.born_at<=t-interval '1440 hours'
 order by l.born_at,ch.chronicle_code for update of ch skip locked loop
   if wealth.military_locked(c.chronicle_code) then continue;end if;
   perform wealth.depart_alliance(e,c.chronicle_code);
   delete from aeterna_private.named_alliance_invites where era=e and target_code=c.chronicle_code;
   if c.born_at>t-interval '1512 hours' then continue;end if;
   ending:=c.born_at+interval '1512 hours';
   select era into ending_era from aeterna_private.calendar_at(ending);
   qualified:=aeterna_private.qualified(c.dados_json,c.owner_id);
   medals:=coalesce((select insignias from wealth.military_progress where owner_id=c.owner_id),0);
   insert into aeterna_private.finalists(era,owner_id,code,position,divo,record,closed_at)
   values(ending_era,c.owner_id,c.chronicle_code,1,qualified,to_jsonb(c)-'born_at'||
    jsonb_build_object('years',73,'real_day',64,'is_eternal',true,'is_divo',qualified,
     'militaryRecognition',jsonb_build_object('insignias',medals,'goal',wealth.amaravati_insignias_goal())),ending)
   on conflict(code) do nothing;
   update public.chronicles set owner_id=null,is_eternal=true,is_divo=qualified,years=73,real_day=64,rapture_day=8,
    dados_json=coalesce(dados_json,'{}')||jsonb_build_object('realDay',64,'raptureDay',8)
   where chronicle_code=c.chronicle_code and owner_id=c.owner_id;
   -- Classificação de mérito dos finalistas da Era de conclusão; ranking militar permanece intacto.
   update aeterna_private.finalists f set position=r.pos from (
    select code,rank() over(order by coalesce((record#>>'{dados_json,expeditionsTotal}')::int,0) desc,
    coalesce((record#>>'{militaryRecognition,insignias}')::bigint,0) desc) pos
    from aeterna_private.finalists where era=ending_era
   ) r where f.code=r.code and f.position is distinct from r.pos;
 end loop;
end$$;

CREATE OR REPLACE FUNCTION wealth.inherit_home(w bigint, new_era integer, new_code text, new_people text, new_style text, new_name text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare h homes; p jsonb; a bigint; d bigint;
begin
 select * into strict h from homes where id=w for update;
 if h.era>new_era or (h.era=new_era and h.code=new_code) then raise exception 'INVALID_INHERITANCE';end if;
 if exists(select from military_participants where home_id=w and active) then raise exception 'EM_COMBATE';end if;
 p:=military_components(h.style,60,'{}','{}',1,'{}',0,h.inherited_attack,h.inherited_defense);
 a:=(p->>'permanent_attack')::bigint/2;
 d:=(p->>'permanent_defense')::bigint*60/100;
 insert into existence_history values(w,h.generation+1,
 coalesce((select cal.era from aeterna_private.chronicle_life l cross join lateral aeterna_private.calendar_at(l.born_at) cal where l.code=h.code),h.era),
 h.code,h.nickname,h.people,h.style,
 case when h.owner_id is not null then (select era from aeterna_private.calendar_at(now())) else new_era end,new_code,a,d);
 -- Chaves de atividades são únicas POR existência; não repetir a conversão histórica.
 update reward_grants set event='existence:'||h.code||':'||event
 where reward_grants.h=w and event not like 'era:%' and event not like 'existence:%' and event not in ('conversao_20261218','distribuicao_20261218');
 update homes set era=new_era,code=new_code,people=new_people,style=new_style,nickname=new_name,
 generation=h.generation+1,inherited_attack=a,inherited_defense=d,revision=revision+1 where id=w;
end$function$;

CREATE OR REPLACE FUNCTION wealth.transcend_on_birth()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare f record; h homes; e int; oldj jsonb; k text; p jsonb;
begin
 if new.owner_id is null then return new;end if;
 select current_era into e from aeterna_private.world;
 select * into f from aeterna_private.finalists where owner_id=new.owner_id order by closed_at desc,era desc,code limit 1;
 if not found then return new;end if;
 perform pg_advisory_xact_lock(201955);
 select * into h from homes where owner_id=new.owner_id and code=f.code for update;
 oldj:=coalesce(f.record->'dados_json','{}');
 -- Pioneiro é uma estreia, não um prêmio recorrente de Transcendência.
 new.steps:=0;new.dados_json:=jsonb_set(new.dados_json,'{steps}','0');
 if h.id is null then
   insert into homes(era,code,owner_id,people,style,nickname)
   values(e,f.code,new.owner_id,coalesce(f.record->>'creature_id',new.creature_id),coalesce(f.record->>'style',new.style),coalesce(f.record->>'player_name',new.player_name)) returning * into h;
 end if;
 -- O estilo e o nome finais vêm da crônica, inclusive edições autorizadas.
 update homes set style=coalesce(f.record->>'style',h.style),nickname=coalesce(f.record->>'player_name',h.nickname),
 people=coalesce(f.record->>'creature_id',h.people) where id=h.id;
 perform inherit_home(h.id,e,new.chronicle_code,new.creature_id,new.style,new.player_name);
 foreach k in array array['runeInventory','equippedRunes','chestItems','shieldExpiresAt','shieldDays','autoProtHours','galaSkinEquipped'] loop
   if oldj ? k then new.dados_json:=jsonb_set(new.dados_json,array[k],oldj->k,true);end if;
 end loop;
 return new;
end$function$;

CREATE OR REPLACE FUNCTION wealth.amaravati_status(u uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select jsonb_build_object('goal',wealth.amaravati_insignias_goal(),
  'insignias',coalesce((select insignias from wealth.military_progress where owner_id=u),0),
  'active_code',(select chronicle_code from public.chronicles where owner_id=u),
  'transcendent',exists(select from wealth.homes where owner_id=u and generation>0),
  'qualified',coalesce((select aeterna_private.qualified(dados_json,u) from public.chronicles where owner_id=u),false),
  'finalized',(select jsonb_build_object('code',f.code,'divo',f.divo,'insignias',f.record#>'{militaryRecognition,insignias}','goal',f.record#>'{militaryRecognition,goal}')
    from aeterna_private.finalists f where f.owner_id=u order by f.closed_at desc,f.era desc,f.code limit 1))
$function$;

CREATE OR REPLACE FUNCTION aeterna_private.qualified(j jsonb, u uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select coalesce(u is not null
 and not exists(select from wealth.homes where owner_id=u and generation>0)
 and (j->>'expeditionsTotal')::int>=350
 and jsonb_array_length(j->'completedRare')>=4
 and jsonb_array_length(j->'unlockedTitles')>=1
 and j->'raptureCompletedDays' @> '[1,2,3]'::jsonb
 and coalesce((select insignias from wealth.military_progress where owner_id=u),0)>=wealth.amaravati_insignias_goal(),false)
$function$;

CREATE OR REPLACE FUNCTION aeterna_private.agent_tick(t timestamp with time zone DEFAULT now())
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 s aeterna_private.autonomous_settings;
 a aeterna_private.autonomous_agents;
 cal record; qty int:=0;
 cycle_date date:=(t at time zone 'UTC'-interval '10 hours')::date;
 bucket timestamptz:=date_bin('15 minutes',t,'2000-01-01');
begin
 if (select mode from aeterna_private.vigil for share) is distinct from 'live' then return 0; end if;
 if not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0; end if;
 if not pg_try_advisory_xact_lock(7283115) then return 0; end if;
 perform 1 from aeterna_private.world for share;
 select * into s from aeterna_private.autonomous_settings for update;
 if not s.enabled or s.maintenance or s.last_slot>=bucket then return 0; end if;
 select * into cal from aeterna_private.agent_calendar_at(t);
 -- A virada e a recuperação continuam sob responsabilidade do cron da 008/011.
 if cal.era<>(select current_era from aeterna_private.world) then return 0; end if;
 if s.cycle is distinct from cycle_date then s.processed:=0; end if;
 if cal.day<=60 and s.processed<s.quota then
   for a in select * from aeterna_private.autonomous_agents where active and due<=t
     order by due,id limit least(s.batch,s.quota-s.processed) for update skip locked loop
     begin
       if aeterna_private.agent_turn(a,cal.day,t) then qty:=qty+1; end if;
     exception when others then
       s.failures:=s.failures+1; s.last_error:=sqlstate; s.failed_at:=t;
       update aeterna_private.autonomous_agents set due=t+interval '30 minutes' where id=a.id;
     end;
   end loop;
 end if;
 update aeterna_private.autonomous_settings set last_slot=bucket,last_run=t,cycle=cycle_date,
  processed=s.processed+qty,failures=s.failures,last_error=s.last_error,failed_at=s.failed_at;
 return qty;
end $function$;

CREATE OR REPLACE FUNCTION aeterna_private.agent_profiles()
 RETURNS SETOF jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select jsonb_build_object('code',a.code,'agent',true,'name',a.name,'creatureId',a.persona,
   'style',a.style,'personality',a.personality,'defenses',a.defenses,'epithet',a.epithet,'steps',a.steps,
   'activity',case when cal.day>=61 then 'repouso' else a.activity end,'last',a.last_at,
   'years',least(72,9+cal.day),
   'protection',(select max(protected_until) from aeterna_private.conflicts where target=a.code and era=cal.era),
   'power',500+20*cal.day+coalesce(g.power,0),'runes',g.runes,
   'history',(select jsonb_agg(h) from (select day,activity,points from aeterna_private.autonomous_actions
       where agent=a.id order by slot desc limit 3) h))
 from aeterna_private.autonomous_agents a cross join aeterna_private.agent_calendar_at(now()) cal
 cross join lateral (select sum(25*(1<<(r->>'rarity')::int)) power,
     jsonb_agg(jsonb_build_object('type',r->>'type','rarity',r->'rarity')) runes
     from jsonb_array_elements(a.gear->'runeInventory') r where a.gear->'equippedRunes' ? (r->>'instanceId')) g
 where a.active and cal.era=(select current_era from aeterna_private.world)
$function$;

CREATE OR REPLACE FUNCTION public.conflict_book()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.chronicles; cal record;
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  select * into a from public.chronicles where owner_id=auth.uid();
  select * into cal from aeterna_private.life_calendar_at(now());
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
      'offers',(select array_agg(target) from aeterna_private.partners where actor=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'invites',(select array_agg(actor) from aeterna_private.partners where target=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'alliance_name',(select g.name from aeterna_private.named_alliance_members m join aeterna_private.named_alliances g on g.id=m.alliance_id where m.code=a.chronicle_code and m.era=cal.era and cal.day between 6 and 60),
      'recent',(select jsonb_agg(x) from (select actor,target,amount,won,resolved,team from mine order by resolved desc limit 20)x))
    from mine);
end $function$;

CREATE OR REPLACE FUNCTION aeterna_private.resolve_raid(human uuid, my_code text, other_code text, team_mode boolean, request_id uuid, expected timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  bot aeterna_private.autonomous_agents;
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
  if human is null or my_code=other_code then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  -- Mesma ordem de bloqueio, inclusive em ataques cruzados.
  perform 1 from public.chronicles where chronicle_code in (my_code,other_code) order by chronicle_code for update;
  select * into a from public.chronicles where owner_id=human and chronicle_code=my_code;
  select * into b from public.chronicles where owner_id is not null and chronicle_code=other_code;
  if a.owner_id is null then raise insufficient_privilege; end if;
  if other_code like 'AUT-%' then
    select * into strict bot from aeterna_private.autonomous_agents where code=other_code and active for update;
    b.chronicle_code:=bot.code; b.steps:=bot.steps; b.dados_json:=bot.gear;
  elsif b.owner_id is null or a.owner_id=b.owner_id then raise insufficient_privilege; end if;
  if a.last_seen is distinct from expected then raise serialization_failure; end if;
  ts:=clock_timestamp();
  select * into cal from aeterna_private.life_calendar_at(ts);
  if cal.era<>(select current_era from aeterna_private.world) or cal.day not between 6 and 60
     or a.real_day<>cal.day or (b.owner_id is not null and coalesce(aeterna_private.life_day(b.chronicle_code,ts),64) not between 6 and 60) or aeterna_private.safe_until(b)>ts
     or exists(select from aeterna_private.presence_rules where code=my_code and legacy_until>ts)
      or coalesce((b.dados_json->>'raptureDay')::int,0)>0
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
  reward:=0;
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
  if bot.id is not null then
    update aeterna_private.autonomous_agents set steps=steps-reward,defenses=defenses+(not win)::int
      where id=bot.id;
  else
  update public.chronicles set steps=steps-reward,defenses_won=defenses_won+(not win)::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps-reward,'defensesWon',defenses_won+(not win)::int)
    where chronicle_code=other_code;
  end if;
  return result;
end $function$;

-- Exibir os consagrados, inclusive após uma nova existência. Sem dados pessoais.
create or replace view public.aeterna_public_profiles as
 select c.chronicle_code,c.player_name,c.creature_id,c.style,
 case when c.is_eternal or c.is_divo then 61 when age.d<=5 then 1 when age.d<=20 then 6 when age.d<=44 then 21 when age.d<=60 then 45 else 61 end as real_day,
 0 as years,0 as steps,c.raids_won,c.defenses_won,c.rares_completed,c.is_eternal,c.is_divo,
 case when c.dados_json->>'portraitVariant' in ('m','f') then c.dados_json->>'portraitVariant' end as portrait_variant
 from public.chronicles c left join aeterna_private.chronicle_life l on l.code=c.chronicle_code
 cross join lateral (select coalesce(least(64,greatest(1,1+floor(extract(epoch from (now()-l.born_at))/86400)::int)),1) d) age
 where c.owner_id is not null or (c.is_eternal and exists(select from aeterna_private.finalists f where f.code=c.chronicle_code));

notify pgrst,'reload schema';
commit;
