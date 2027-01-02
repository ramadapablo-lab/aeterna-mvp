-- 071: convite individual de 15s; ranking apenas participantes de duelos concluídos;
-- aceite dos Autônomos sorteado uma vez por convite, respeitando as demais condições.
CREATE OR REPLACE FUNCTION wealth.military_rules()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
 select '{
  "version":"B2-1","combat_formula":"100+30","age_curve":[[1,100],[10,250],[15,400],[20,500],[30,600],[40,550],[50,450],[60,350]],"loot_curve":[[50,0],[60,2],[70,5],[80,10],[90,15],[100,20],[110,30],[125,45],[150,60],[175,75],[200,90]],
  "attack_weights":[3,2,1],"defense_weights":[1,2,3],
  "style_attack":{"Sombra":20,"Arcanista":15},"style_defense":{"Bastião":20,"Arcanista":5},"gear_multiplier":1,"speed_multiplier":1,
  "gear_attack_pct":{"generic":{"attack":100,"defense":0,"speed":70,"focus":30},"racial":{"attack":90,"defense":10,"speed":60,"focus":40}},
  "gear_revision":2,"counter_multiplier":1,"rune_points":[50,100,200,400,800,1600],
  "habitat_points":[100,250,500,1000],"sentinel_points":[40,100,200,400],
  "fort_points":[50,100,200,400],"fort_specializations":[[50,100,200,400],[50,100,200,400],[25,50,100,200],[30,60,120,240],[40,80,160,320]],"fort_revision":1,"rune_convergence_values":{"Fortuna":10,"Sabedoria":20,"Vitalidade":30,"Abissal":40,"Guardião":50,"Fúria":60,"Divindade":70},"decor_points":[25,50,75,100,150,200],
  "support_pct":15,"honor_pct":55,"max_members":4,
  "attack_seconds":30,"duel_seconds":15,"alliance_duel_seconds":120,
  "post_attack_seconds":900,"cancel_attack_seconds":900,"duel_retry_seconds":600,
  "ranking_window_seconds":21600,"cowardice_seconds":86400,
  "normal_loot_pct":90,"dishonorable_loot_pct":20,
  "warehouse_protection":[10,20,35,50,65,80],"attack_leader_share":70,
  "inherit_attack_pct":50,"inherit_defense_pct":60
 }'::jsonb
$function$;

CREATE OR REPLACE FUNCTION wealth.autonomous_duel_accept(t timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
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
 and wealth.home_life_day(h,t) between 1 and 63
 and mod(abs(hashtext(b.id::text)::bigint),100) < case when bot_active_at(a.id,t) or (a.last_at>t-interval '20 minutes' and a.activity not in ('descanso','repouso')) then 95 else 75 end
 order by b.deadline limit 10 loop
   begin perform duel_join(q.bid,q.target,clock_timestamp());n:=n+1;
   exception when others then raise warning 'Aceite autônomo: %',sqlstate;end;
 end loop;
 return n;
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
  if q.finished or q.round_no is distinct from (req->>'round')::int or q.due<=t then return wealth.tactical_state(bid,w);end if;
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

