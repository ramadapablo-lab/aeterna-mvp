-- 073: authoritative reveal and choice windows; no changes to combat math.
alter table wealth.tactical_duels add column reveal_until timestamptz;

CREATE OR REPLACE FUNCTION wealth.tactical_advance(bid uuid, t timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare q tactical_duels; b military_battles; av bigint; dv bigint; ac text; dc text; ae int; de int; p int; delta bigint; as_ text; ds_ text; abot boolean; dbot boolean; ag int:=0; dg int:=0; done boolean; outcome text; h jsonb;
begin
 select * into q from tactical_duels where battle_id=bid for update;
 if not found or q.finished then return false;end if;
 if q.reveal_until is not null and q.reveal_until>t then return false;end if;
 select * into strict b from military_battles where id=bid for update;
 if b.status<>'preparing' or b.era<>(select current_era from aeterna_private.world) then
  update tactical_duels set finished=true where battle_id=bid;
  update military_battles set status='cancelled',ended_at=t where id=bid and status='preparing';
  update military_participants set active=false where battle_id=bid;return true;
 end if;
 select style,owner_id is null into as_,abot from homes where id=q.actor;
 select style,owner_id is null into ds_,dbot from homes where id=q.target;
 -- Autonomous decisions use only visible state and past resolved rounds.
 if abot and q.actor_choice is null then q.actor_choice:=tactical_bot_choice(q.actor_energy,q.target_energy,as_,q.history,'target');end if;
 if dbot and q.target_choice is null then q.target_choice:=tactical_bot_choice(q.target_energy,q.actor_energy,ds_,q.history,'actor');end if;
 update tactical_duels set actor_choice=q.actor_choice,target_choice=q.target_choice where battle_id=bid;
 if (q.actor_choice is null or q.target_choice is null) and q.due>t then return false;end if;
 ac:=coalesce(q.actor_choice,'defend');dc:=coalesce(q.target_choice,'defend');
 ae:=least(5,q.actor_energy-tactical_cost(ac));de:=least(5,q.target_energy-tactical_cost(dc));
 select vitality into strict av from tactical_balance where home_id=q.actor for update;
 select vitality into strict dv from tactical_balance where home_id=q.target for update;
 p:=tactical_points(ac,dc);
 if p>0 and ac='special' and as_='Sombra' then p:=45;elsif p<0 and dc='special' and ds_='Sombra' then p:=-45;end if;
 if p>0 then
  delta:=least(dv,greatest(0,p-q.target_guard));
  if ac='special' then
   case as_ when 'Bastião' then ag:=10;when 'Sentinela' then de:=greatest(0,de-1);when 'Arcanista' then ae:=least(5,ae+1);else null;end case;
  end if;
 elsif p<0 then
  delta:=-least(av,greatest(0,-p-q.actor_guard));
  if dc='special' then
   case ds_ when 'Bastião' then dg:=10;when 'Sentinela' then ae:=greatest(0,ae-1);when 'Arcanista' then de:=least(5,de+1);else null;end case;
  end if;
 else delta:=0;end if;
 av:=av+delta;dv:=dv-delta;
 update tactical_balance set vitality=av where home_id=q.actor;
 update tactical_balance set vitality=dv where home_id=q.target;
 q.net:=q.net+delta;
 h:=q.history||jsonb_build_array(jsonb_build_object('round',q.round_no,'actor',ac,'target',dc,'delta',delta,'actor_energy',ae,'target_energy',de,'actor_vitality',av,'target_vitality',dv,'auto_actor',q.actor_choice is null,'auto_target',q.target_choice is null,'special_side',case when p>0 and ac='special' then 'actor' when p<0 and dc='special' then 'target' end));
 done:=q.round_no=7 or av=0 or dv=0;
 update tactical_duels set actor_choice=null,target_choice=null,actor_energy=ae,target_energy=de,actor_guard=ag,target_guard=dg,net=q.net,history=h,finished=done,
 round_no=case when done then q.round_no else q.round_no+1 end,reveal_until=t+interval '5 seconds',due=t+interval '30 seconds' where battle_id=bid;
 if done then
  outcome:=case when dv=0 or q.net>0 then 'attack' when av=0 or q.net<0 then 'defense' else 'draw' end;
  update tactical_balance set wins=wins+(outcome='attack')::int,losses=losses+(outcome='defense')::int where home_id=q.actor;
  update tactical_balance set wins=wins+(outcome='defense')::int,losses=losses+(outcome='attack')::int where home_id=q.target;
  update military_battles set status='resolved',ended_at=t,result=jsonb_build_object('version','TACTICAL-1','outcome',outcome,'attack_points',greatest(0,q.net),'defense_points',greatest(0,-q.net),'net',q.net,'history',h,'honorable',null,'actor_vitality',av,'target_vitality',dv),loot='{}' where id=bid;
  perform military_recognize(bid,t);
  update military_participants set active=false where battle_id=bid;
  perform tactical_open_balance(q.actor,t);perform tactical_open_balance(q.target,t);
  perform military_notify(bid,t);
 else
  -- Keep the existing military UI locked throughout the seven rounds.
  update military_battles set deadline=t+interval '30 seconds' where id=bid;
 end if;
 return true;
end$function$;

CREATE OR REPLACE FUNCTION wealth.tactical_state(bid uuid, w bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select jsonb_build_object('id',q.battle_id,'round',q.round_no,'due',q.due,'finished',q.finished,'server_now',clock_timestamp(),'reveal_until',q.reveal_until,'phase',case when q.reveal_until>clock_timestamp() then 'reveal' when q.finished then 'finished' else 'choose' end,'history',q.history,'net',q.net,
 'my_side',case when w=q.actor then 'actor' else 'target' end,
 'selected',case when w=q.actor then q.actor_choice is not null else q.target_choice is not null end,
 'my_action',case when w=q.actor then q.actor_choice else q.target_choice end,
 'actor',jsonb_build_object('name',b.actor_name,'style',a.style,'people',a.people,'energy',q.actor_energy,'vitality',case when q.finished then (b.result->>'actor_vitality')::bigint else x.vitality end,'guard',q.actor_guard),
 'target',jsonb_build_object('name',b.target_name,'style',d.style,'people',d.people,'energy',q.target_energy,'vitality',case when q.finished then (b.result->>'target_vitality')::bigint else y.vitality end,'guard',q.target_guard),
 'outcome',b.result->>'outcome')
 from tactical_duels q join military_battles b on b.id=q.battle_id join homes a on a.id=q.actor join homes d on d.id=q.target join tactical_balance x on x.home_id=q.actor join tactical_balance y on y.home_id=q.target
 where q.battle_id=bid and w in(q.actor,q.target)
$function$;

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
 select * into strict a from homes where id=w and era=b.era;
 if coalesce(wealth.home_life_day(a,t),64) not between (case when b.mode='duel' then 1 else 6 end) and (case when b.mode='duel' then 63 else 60 end) then raise exception 'Fase protegida';end if;
 perform 1 from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code and not is_eternal and not is_divo for update;
 if (a.owner_id is not null and not found) or (a.owner_id is null and (b.mode<>'duel' or not exists(select from aeterna_private.autonomous_agents x where x.code=a.code and x.active))) or military_locked(a.code) then raise exception 'Personagem indisponível';end if;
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
 if b.mode='duel' then
  if tactical_open_balance(b.actor,t)=0 or tactical_open_balance(b.target,t)=0 then raise exception 'Vitalidade esgotada';end if;
  if not exists(select from military_participants where battle_id=bid and home_id=b.actor and active) then raise exception 'Desafiante indisponível';end if;
  -- Active challenge locks actor, and military_locked already checks the accepting player.
  insert into tactical_duels(battle_id,actor,target,due) values(bid,b.actor,b.target,t+interval '25 seconds');
  update military_battles set deadline=t+interval '25 seconds' where id=bid;
 end if;
 perform military_notify(bid,t);
end$function$;

CREATE OR REPLACE FUNCTION public.tactical_duel(req jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare w bigint;bid uuid; q wealth.tactical_duels;k text;op text:=req->>'op';t timestamptz:=clock_timestamp();r jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select h.id into strict w from wealth.homes h join public.chronicles c on c.owner_id=h.owner_id and c.chronicle_code=h.code where h.owner_id=auth.uid() and h.era=(select current_era from aeterna_private.world);
 if op='ranking' then
  perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
  perform wealth.tactical_open_balance(w,t);
  return jsonb_build_object('me',(select jsonb_build_object('vitality',vitality,'ranking',ranking,'wins',wins,'losses',losses) from wealth.tactical_balance where home_id=w),'rows',(select coalesce(jsonb_agg(to_jsonb(v)),'[]') from (select coalesce(c.player_name,h.nickname) name,h.people,h.style,b.ranking+case when b.cycle<wealth.tactical_day(t) and not exists(select from wealth.tactical_duels td where not td.finished and b.home_id in(td.actor,td.target)) then greatest(0,b.vitality-1000) else 0 end ranking,b.wins,b.losses from wealth.tactical_balance b join wealth.homes h on h.id=b.home_id left join public.chronicles c on c.owner_id=h.owner_id and c.chronicle_code=h.code where h.era=(select current_era from aeterna_private.world) and exists(select from wealth.tactical_duels td join wealth.military_battles mb on mb.id=td.battle_id where td.finished and mb.status='resolved' and b.home_id in(td.actor,td.target)) order by 4 desc,b.wins desc,h.id limit 100)v));
 end if;
 bid:=(req->>'battle_id')::uuid;
 if op not in ('read','choose') or op is null or not exists(select from wealth.tactical_duels where battle_id=bid and w in(actor,target)) then raise insufficient_privilege;end if;
 -- Read operations are non-locking. The background worker resolves timeouts.
 if op='choose' then
  perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
  t:=clock_timestamp();
  select * into strict q from wealth.tactical_duels where battle_id=bid for update;
  k:=req->>'action';
  if q.finished or q.round_no is distinct from (req->>'round')::int or q.due<=t or q.reveal_until>t then return wealth.tactical_state(bid,w);end if;
  if wealth.tactical_cost(k) is null then raise exception 'Ação inválida';end if;
  if w=q.actor then
   if q.actor_choice is not null or wealth.tactical_cost(k)>q.actor_energy then raise exception 'Ação indisponível';end if;
   update wealth.tactical_duels set actor_choice=k where battle_id=bid;
  else
   if q.target_choice is not null or wealth.tactical_cost(k)>q.target_energy then raise exception 'Ação indisponível';end if;
   update wealth.tactical_duels set target_choice=k where battle_id=bid;
  end if;
  perform wealth.tactical_advance(bid,t);
 end if;
 return wealth.tactical_state(bid,w);
end$function$;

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
 if op is null or op not in ('declare','join','cancel','decline','block','policy') then raise exception 'Ação de duelo inválida';end if;
 perform wealth.military_resolve_due(clock_timestamp());
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 if not (select enabled and military_enabled from wealth.rules) then raise exception 'Guerra indisponível';end if;
 select * into strict c from public.chronicles where owner_id=auth.uid() for update;
 select id into strict w from wealth.homes where owner_id=auth.uid() and code=c.chronicle_code and era=(select current_era from aeterna_private.world);
 t:=clock_timestamp();
 if ((op='declare' and req->>'target' is not null) or (op='join' and exists(select from wealth.military_battles where id=(req->>'battle_id')::uuid and mode='duel'))) and req->>'tactical_version' is distinct from '2' then
   raise exception 'Atualize a página para acessar o Duelo Tático';end if;
 if op in ('declare','join') and (req->>'expected')::timestamptz is distinct from c.last_seen then raise exception 'Sessão desatualizada';end if;
 if op='declare' then bid:=wealth.duel_declare(w,(req->>'target')::bigint,(req->>'alliance')::uuid,t);
 elsif op='join' then bid:=(req->>'battle_id')::uuid;perform wealth.duel_join(bid,w,t);
 elsif op='decline' then
   bid:=(req->>'battle_id')::uuid;
   update wealth.military_battles set status='cancelled',ended_at=t where id=bid and mode='duel' and target=w and status='preparing' and accepted_at is null;
   get diagnostics updated=row_count;if updated<>1 then raise exception 'Desafio indisponível';end if;
   update wealth.military_participants set active=false where battle_id=bid;
   perform wealth.military_notify(bid,t);
 elsif op='cancel' then
   bid:=(req->>'battle_id')::uuid;
   if not exists(select from wealth.military_battles where id=bid and mode in ('duel','alliance_duel')) then raise exception 'Duelo inválido';end if;
   perform wealth.military_cancel(bid,w,t);
 else
   if wealth.military_locked(c.chronicle_code) then raise exception 'EM_COMBATE';end if;
   select * into strict cal from aeterna_private.life_calendar_at(t);
   if c.is_eternal or c.is_divo or cal.day not between 1 and 63 then raise exception 'Fase protegida';end if;
   if op='block' then
     if jsonb_typeof(req->'blocked') is distinct from 'boolean' then raise exception 'Política inválida';end if;
     update wealth.homes set duel_blocked=(req->>'blocked')::boolean where id=w;
   else
     p:=req->>'policy';if p is null or p not in ('blocked','leader','any') or cal.day not between 6 and 60 then raise exception 'Política inválida';end if;
     update aeterna_private.named_alliances g set duel_policy=p where g.era=cal.era and g.leader_code=c.chronicle_code
     and exists(select from aeterna_private.named_alliance_members m where m.alliance_id=g.id and m.code=c.chronicle_code and m.era=g.era);
     get diagnostics updated=row_count;if updated<>1 then raise insufficient_privilege;end if;
   end if;
 end if;
 return jsonb_build_object('battle_id',bid,'last_seen',c.last_seen,'shieldExpiresAt',coalesce(c.dados_json->'shieldExpiresAt','0'),'shieldDays',coalesce(c.dados_json->'shieldDays','0'),'autoProtHours',coalesce(c.dados_json->'autoProtHours','0'));
end$function$;
