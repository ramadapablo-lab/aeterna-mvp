-- Preserva contratos, permissões e dados; nomes públicos e bloqueio de duelo entre aliados.
CREATE OR REPLACE FUNCTION wealth.map_profile(z wealth.homes, a wealth.homes, d integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select map_profile_pre_duel(z,a,d)||jsonb_build_object('alliance_name',(select g.name from aeterna_private.named_alliance_members n join aeterna_private.named_alliances g on g.id=n.alliance_id and g.era=n.era where n.code=z.code and n.era=z.era limit 1),'portrait_variant',wealth.portrait_variant(z),'portrait_tier',case when exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and (c.is_eternal or c.is_divo)) then 4 else wealth.portrait_tier(wealth.home_life_day(z,now())) end,'coward_until',case when z.military_coward_until>now() then z.military_coward_until end,'power', (wealth.military_snapshot(z.id)->>'power')::bigint,'shield_active',coalesce(wealth.military_protected(z.id)>now(),false),'generation',z.generation,'duel_blocked',z.duel_blocked,
 'duel_eligible',not (exists(select 1 from aeterna_private.named_alliance_members am join aeterna_private.named_alliance_members bm on bm.alliance_id=am.alliance_id and bm.era=am.era where am.code=a.code and bm.code=z.code and am.era=z.era) or exists(select 1 from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=z.code and p.era=z.era)) and wealth.home_life_day(z,now()) between 6 and 63 and wealth.home_life_day(a,now()) between 6 and 63 and z.owner_id is not null and exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and not c.is_eternal and not c.is_divo))
$function$;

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
   if (exists(select 1 from aeterna_private.named_alliance_members am join aeterna_private.named_alliance_members bm on bm.alliance_id=am.alliance_id and bm.era=am.era where am.code=a.code and bm.code=b.code and am.era=b.era) or exists(select 1 from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=b.code and p.era=b.era)) then raise exception 'Aliados não podem duelar entre si';end if;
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
