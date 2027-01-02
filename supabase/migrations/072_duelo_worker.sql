CREATE OR REPLACE FUNCTION wealth.tactical_worker(t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare duel_row record;
begin
 if not exists(select from tactical_duels where not finished) and not exists(select from tactical_balance where cycle<tactical_day(t)) then return;end if;
 if not pg_try_advisory_xact_lock(7283120) then return;end if;
 perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 for duel_row in select battle_id from tactical_duels where not finished order by due limit 25 loop
  perform tactical_advance(duel_row.battle_id,t);
 end loop;
 update tactical_balance b set ranking=ranking+greatest(0,vitality-1000),vitality=1000,cycle=tactical_day(t)
 where b.cycle<tactical_day(t) and not exists(select from tactical_duels active_duel where not active_duel.finished and b.home_id in(active_duel.actor,active_duel.target));
end$function$
;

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
 select * into strict a from homes where id=w and era=cal.era;
 if coalesce(wealth.home_life_day(a,t),64)>63 then raise exception 'Fase protegida';end if;
 perform 1 from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code and not is_eternal and not is_divo for update;
 if (a.owner_id is not null and not found) or (a.owner_id is null and (target_group is not null or not exists(select from aeterna_private.autonomous_agents x where x.code=a.code and x.active))) or military_locked(a.code) then raise exception 'Personagem indisponível';end if;
 if target_group is null then
   kind:='duel';seconds:=(cfg->>'duel_seconds')::int;
   select * into strict b from homes where id=target_home and era=cal.era;
   if coalesce(wealth.home_life_day(b,t),64)>63 or a.id=b.id or b.duel_blocked or military_locked(b.code) or (b.owner_id is not null and not exists(select from public.chronicles where owner_id=b.owner_id and chronicle_code=b.code and not is_eternal and not is_divo)) or (b.owner_id is null and not exists(select from aeterna_private.autonomous_agents x where x.code=b.code and x.active))
   then raise exception 'Adversário indisponível para duelo';end if;
   if (exists(select 1 from aeterna_private.named_alliance_members am join aeterna_private.named_alliance_members bm on bm.alliance_id=am.alliance_id and bm.era=am.era where am.code=a.code and bm.code=b.code and am.era=b.era) or exists(select 1 from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=b.code and p.era=b.era)) then raise exception 'Aliados não podem duelar entre si';end if;
   if exists(select from military_battles where era=cal.era and mode=kind and actor=a.id and target=b.id and status='cancelled' and coalesce(result->>'reason','') <> 'technical_timeout_072'
      and ended_at+make_interval(secs=>(cfg->>'duel_retry_seconds')::int)>t) then raise exception 'Aguarde dez minutos para desafiar novamente';end if;
   if tactical_open_balance(a.id,t)=0 or tactical_open_balance(b.id,t)=0 then raise exception 'Vitalidade esgotada';end if;
   if exists(select from military_battles m where m.mode='duel' and m.status='resolved' and m.ended_at>t-interval '6 hours' and ((m.actor=a.id and m.target=b.id) or (m.actor=b.id and m.target=a.id))) then raise exception 'Aguarde seis horas para duelar novamente com este adversário';end if;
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
end$function$
;

-- Refund only duels that were already stalled for more than a minute at deployment.
do $repair$
declare stuck record; av bigint; dv bigint; recovered_at timestamptz:=clock_timestamp();
begin
 perform pg_advisory_xact_lock(7283120);
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 for stuck in select td.* from wealth.tactical_duels td join wealth.military_battles mb on mb.id=td.battle_id
  where not td.finished and mb.status='preparing' and td.due<recovered_at-interval '60 seconds'
  for update of td,mb
 loop
  update wealth.tactical_balance set vitality=vitality-stuck.net where home_id=stuck.actor returning vitality into strict av;
  update wealth.tactical_balance set vitality=vitality+stuck.net where home_id=stuck.target returning vitality into strict dv;
  update wealth.military_battles set status='cancelled',ended_at=recovered_at,result=jsonb_build_object('reason','technical_timeout_072','outcome','cancelled','actor_vitality',av,'target_vitality',dv,'interrupted_history',stuck.history,'reversed_net',stuck.net) where id=stuck.battle_id;
  update wealth.tactical_duels set finished=true,net=0,actor_choice=null,target_choice=null,history='[]'::jsonb where battle_id=stuck.battle_id;
  update wealth.military_participants set active=false where battle_id=stuck.battle_id;
 end loop;
end
$repair$;
