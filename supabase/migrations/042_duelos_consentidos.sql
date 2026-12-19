begin;
set local lock_timeout='5s';

alter table wealth.homes add column duel_blocked boolean not null default false;
alter table aeterna_private.named_alliances add column duel_policy text not null default 'any' check(duel_policy in ('blocked','leader','any'));
alter table wealth.military_battles drop constraint military_battles_mode_check;
alter table wealth.military_battles add constraint military_battles_mode_check check(mode in ('attack','raid','duel','alliance_duel'));
alter table wealth.military_battles add column accepted_at timestamptz,add column arena text,
 add column attack_alliance uuid,add column defense_alliance uuid,add column frozen_policy text,add column frozen_leader text;
create index military_duel_pair on wealth.military_battles(era,actor,target,ended_at) where mode='duel' and status='cancelled';
create index military_duel_alliances on wealth.military_battles(era,attack_alliance,defense_alliance) where mode='alliance_duel' and status='preparing';

-- A reserva de combate é compartilhada com ataques. O escudo nunca é alterado.
create function wealth.duel_declare(w bigint,target_home bigint,target_group uuid,t timestamptz) returns uuid
language plpgsql set search_path=wealth,pg_temp as $$
declare a homes;b homes;ga aeterna_private.named_alliances;gb aeterna_private.named_alliances;
 cal record;cfg jsonb:=military_rules();kind text;aa jsonb;ba jsonb;bid uuid:=gen_random_uuid();
 an text;bn text;arena_name text;seconds int;
begin
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 select * into strict cal from aeterna_private.calendar_at(t);
 if cal.era is distinct from (select current_era from aeterna_private.world) or cal.day not between 6 and 63
 or (target_home is null)=(target_group is null) then raise exception 'Desafio indisponível';end if;
 select * into strict a from homes where id=w and era=cal.era and owner_id is not null;
 perform 1 from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code and not is_eternal and not is_divo for update;
 if not found or military_locked(a.code) then raise exception 'Personagem indisponível';end if;
 if target_group is null then
   kind:='duel';seconds:=(cfg->>'duel_seconds')::int;
   select * into strict b from homes where id=target_home and era=cal.era and owner_id is not null;
   if a.id=b.id or b.duel_blocked or military_locked(b.code) or not exists(select from public.chronicles where owner_id=b.owner_id and chronicle_code=b.code and not is_eternal and not is_divo)
   then raise exception 'Adversário indisponível para duelo';end if;
   if exists(select from military_battles where era=cal.era and mode=kind and actor=a.id and target=b.id and status='cancelled'
      and ended_at+make_interval(secs=>(cfg->>'duel_retry_seconds')::int)>t) then raise exception 'Aguarde dez minutos para desafiar novamente';end if;
   aa:=jsonb_build_array(a.code);ba:=jsonb_build_array(b.code);
   select player_name into an from public.chronicles where owner_id=a.owner_id;select player_name into bn from public.chronicles where owner_id=b.owner_id;
 else
   if cal.day>60 then raise exception 'Duelo coletivo indisponível no Arrebatamento';end if;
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
   select * into strict b from homes where era=cal.era and ba ? code and owner_id is not null order by (code=gb.leader_code) desc,id limit 1;
   an:=ga.name;bn:=gb.name;
 end if;
 arena_name:=(array['Vale das Cinzas','Planície dos Ecos','Arena do Crepúsculo'])[1+mod(abs(hashtext(bid::text)::bigint),3)::int];
 insert into military_battles(id,era,mode,grouped,actor,target,actor_name,target_name,declared_at,deadline,version,attack_allies,defense_allies,target_stock,excluded_trips,arena,attack_alliance,defense_alliance,frozen_policy,frozen_leader)
 values(bid,cal.era,kind,kind='alliance_duel',a.id,b.id,coalesce(an,a.nickname),coalesce(bn,b.nickname),t,t+make_interval(secs=>seconds),cfg->>'version',aa,ba,'{}','[]',arena_name,ga.id,gb.id,gb.duel_policy,gb.leader_code);
 insert into military_participants(battle_id,home_id,code,side,principal,joined_at,snapshot)
 values(bid,a.id,a.code,'attack',true,t,military_snapshot(a.id));
 perform military_notify(bid,t);
 return bid;
end$$;

create function wealth.duel_join(bid uuid,w bigint,t timestamptz) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare b military_battles;a homes;cal record;side_name text;group_id uuid;is_first boolean;
begin
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 select * into strict cal from aeterna_private.calendar_at(t);
 select * into strict b from military_battles where id=bid and era=cal.era and mode in ('duel','alliance_duel') for update;
 if b.status<>'preparing' or t>=b.deadline or cal.era is distinct from (select current_era from aeterna_private.world)
 or cal.day not between 6 and (case when b.mode='duel' then 63 else 60 end) then raise exception 'Desafio encerrado';end if;
 select * into strict a from homes where id=w and era=b.era and owner_id is not null;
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
end$$;

-- O executor global usa o mesmo relógio e as mesmas reservas. Expiração sem
-- aceite não gera combate; duelo aceito não afeta patrimônio nem proteção.
do $$
declare s text;
begin
 s:=pg_get_functiondef('wealth.military_resolve_due(timestamp with time zone)'::regprocedure);
 if strpos(s,'select jsonb_agg(snapshot order by principal desc,code) into a')=0 then raise exception 'Resolver incompatível';end if;
 s:=replace(s,'select jsonb_agg(snapshot order by principal desc,code) into a',
 'if b.mode in (''duel'',''alliance_duel'') and b.accepted_at is null then
 update military_battles set status=''cancelled'',ended_at=t where id=b.id;
 update military_participants set active=false where battle_id=b.id;
 perform military_notify(b.id,t);done:=done+1;continue;end if;
 select jsonb_agg(snapshot order by principal desc,code) into a');
 s:=replace(s,'if not (r->>''honorable'')::boolean then','if b.mode not in (''duel'',''alliance_duel'') and not (r->>''honorable'')::boolean then');
 s:=replace(s,'update homes set shield=greatest(shield,t+make_interval(secs=>(cfg->>''post_attack_seconds'')::int)),revision=revision+1 where id=b.target;',
 'if b.mode not in (''duel'',''alliance_duel'') then update homes set shield=greatest(shield,t+make_interval(secs=>(cfg->>''post_attack_seconds'')::int)),revision=revision+1 where id=b.target;end if;');
 execute s;
 s:=pg_get_functiondef('wealth.military_reinforce(uuid,bigint,text,timestamp with time zone)'::regprocedure);
 execute replace(s,'if b.status<>''preparing'' or t>=b.deadline','if b.mode not in (''attack'',''raid'') or b.status<>''preparing'' or t>=b.deadline');
 s:=pg_get_functiondef('wealth.military_cancel(uuid,bigint,timestamp with time zone)'::regprocedure);
 execute replace(s,'if b.actor<>w or b.status<>''preparing''','if b.accepted_at is not null or b.actor<>w or b.status<>''preparing''');
 s:=pg_get_functiondef('public.military_reports()'::regprocedure);
 execute replace(s,'b.ended_at,b.result','b.ended_at,b.arena,b.result');
end$$;

-- RPC privada por identidade autenticada; políticas não alteram convites pendentes.
create function public.duel_action(req jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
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
   select * into strict cal from aeterna_private.calendar_at(t);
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
end$$;

create function public.duel_directory() returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.chronicles;h wealth.homes;data jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict c from public.chronicles where owner_id=auth.uid();
 select * into h from wealth.homes where owner_id=auth.uid() and code=c.chronicle_code and era=(select current_era from aeterna_private.world);
 select coalesce(jsonb_agg(jsonb_build_object('id',g.id,'name',g.name,'policy',g.duel_policy,'mine',exists(select from aeterna_private.named_alliance_members m where m.alliance_id=g.id and m.code=c.chronicle_code),'leader',g.leader_code=c.chronicle_code,
 'members',(select count(*) from aeterna_private.named_alliance_members m where m.alliance_id=g.id),
 'busy',exists(select from wealth.military_battles b where b.status='preparing' and b.mode='alliance_duel' and (b.attack_alliance=g.id or b.defense_alliance=g.id))) order by g.name,g.id),'[]') into data from aeterna_private.named_alliances g where g.era=(select current_era from aeterna_private.world);
 return jsonb_build_object('enabled',(select enabled and military_enabled from wealth.rules),'blocked',coalesce(h.duel_blocked,false),'alliances',data);
end$$;

-- Mantém o card original e acrescenta somente elegibilidade e bloqueio públicos.
alter function wealth.map_profile(wealth.homes,wealth.homes,integer) rename to map_profile_pre_duel;
create function wealth.map_profile(z wealth.homes,a wealth.homes,d integer) returns jsonb
language sql stable set search_path=wealth,pg_temp as $$
 select map_profile_pre_duel(z,a,d)||jsonb_build_object('duel_blocked',z.duel_blocked,
 'duel_eligible',d between 6 and 63 and z.owner_id is not null and exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and not c.is_eternal and not c.is_divo))
$$;
revoke all on function wealth.map_profile(wealth.homes,wealth.homes,integer),wealth.map_profile_pre_duel(wealth.homes,wealth.homes,integer) from public,anon,authenticated;
do $$
declare s text;
begin
 s:=pg_get_functiondef('public.military_context()'::regprocedure);
 execute replace(s,'''battles'',battles','''battles'',battles,''duel_blocked'',coalesce(h.duel_blocked,false)');
end$$;

create or replace function public.military_status() returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.chronicles; result jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 perform wealth.military_resolve_due(clock_timestamp());
 select * into strict c from public.chronicles where owner_id=auth.uid();
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'actor',b.actor_name,'target',b.target_name,'mode',b.mode,'grouped',b.grouped,'deadline',b.deadline,
 'role',case when p.principal and p.side='defense' then 'defender' when p.principal then 'attacker' when p.active then 'support'
 when b.defense_allies ? c.chronicle_code then 'defense_ally' else 'attack_ally' end,'locked',coalesce(p.active,false),
 'arena',b.arena,'accepted',b.accepted_at is not null,'can_cancel',p.home_id=b.actor and b.accepted_at is null,
 'can_join',b.mode in ('duel','alliance_duel') and p.home_id is null and b.deadline>clock_timestamp() and not wealth.military_locked(c.chronicle_code) and
 (b.accepted_at is not null or (b.defense_allies ? c.chronicle_code and (b.mode='duel' or b.frozen_policy='any' or b.frozen_leader=c.chronicle_code)))) order by b.deadline),'[]') into result
 from wealth.military_battles b left join wealth.military_participants p on p.battle_id=b.id and p.code=c.chronicle_code and p.active
 where b.era=(select current_era from aeterna_private.world) and b.status='preparing'
 and (p.active or (b.deadline>clock_timestamp() and (b.defense_allies ? c.chronicle_code or b.attack_allies ? c.chronicle_code)));
 return result;
end$$;

revoke all on function wealth.duel_declare(bigint,bigint,uuid,timestamptz),wealth.duel_join(uuid,bigint,timestamptz) from public,anon,authenticated;
revoke all on function public.duel_action(jsonb),public.duel_directory() from public,anon;
grant execute on function public.duel_action(jsonb),public.duel_directory() to authenticated;
commit;
