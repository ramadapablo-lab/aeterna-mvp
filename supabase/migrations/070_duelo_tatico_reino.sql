-- AETERNA 070. No public table access; server owns selections and settlement.
create table wealth.tactical_balance (
 home_id bigint primary key references wealth.homes(id) on delete cascade,
 cycle date not null, vitality bigint not null default 1000 check(vitality>=0),
 ranking bigint not null default 0 check(ranking>=0), wins bigint not null default 0, losses bigint not null default 0
);
create table wealth.tactical_duels (
 battle_id uuid primary key references wealth.military_battles(id) on delete cascade,
 actor bigint not null references wealth.homes(id) on delete cascade,
 target bigint not null references wealth.homes(id) on delete cascade,
 round_no int not null default 1 check(round_no between 1 and 7),
 due timestamptz not null, actor_energy int not null default 3, target_energy int not null default 3,
 actor_choice text, target_choice text, actor_guard int not null default 0, target_guard int not null default 0,
 net bigint not null default 0, history jsonb not null default '[]', finished boolean not null default false
);
create index tactical_active_due on wealth.tactical_duels(due) where not finished;
alter table wealth.tactical_balance enable row level security;
alter table wealth.tactical_duels enable row level security;
revoke all on wealth.tactical_balance,wealth.tactical_duels from public,anon,authenticated;
create function wealth.tactical_day(t timestamptz) returns date language sql immutable set search_path='' as $$
 select ((t at time zone 'America/Fortaleza')-interval '7 hours')::date
$$;
create function wealth.tactical_open_balance(w bigint,t timestamptz) returns bigint language plpgsql set search_path=wealth,pg_temp as $$
declare v bigint;
begin
 insert into tactical_balance(home_id,cycle) values(w,tactical_day(t)) on conflict do nothing;
 update tactical_balance set ranking=ranking+greatest(0,vitality-1000),vitality=1000,cycle=tactical_day(t)
 where home_id=w and cycle<tactical_day(t) and not exists(select from tactical_duels where not finished and w in(actor,target));
 select vitality into strict v from tactical_balance where home_id=w;
 return v;
end$$;
create function wealth.tactical_cost(k text) returns int language sql immutable set search_path='' as $$
 select case k when 'attack' then -1 when 'defend' then -1 when 'dodge' then 1 when 'counter' then 2 when 'focus' then -2 when 'special' then 3 end
$$;
create function wealth.tactical_points(a text,b text) returns int language sql immutable set search_path='' as $$
 select (array[
 array[0,-20,-25,-30,25,25],array[20,0,0,20,-15,-35],
 array[25,0,0,-30,-15,25],array[30,-20,30,0,30,-35],
 array[-25,15,15,-30,0,-35],array[-25,35,-25,35,35,0]
 ])[array_position(array['attack','defend','dodge','counter','focus','special'],a)][array_position(array['attack','defend','dodge','counter','focus','special'],b)]
$$;
create function wealth.tactical_bot_choice(e int,opp_e int,style_name text,history jsonb,side_name text) returns text language sql volatile set search_path=wealth,pg_temp as $$
 with options as (select unnest(array['attack','defend','dodge','counter','focus','special']) k),
 possible as (select k from options where tactical_cost(k)<=opp_e),
 past as (select x->>side_name k,count(*) n from jsonb_array_elements(history) x group by 1)
 select o.k from options o where tactical_cost(o.k)<=e
 order by (select sum(tactical_points(o.k,p.k)*(1+coalesce(past.n,0)))::numeric/nullif(sum(1+coalesce(past.n,0)),0) from possible p left join past on past.k=p.k)
  +case when o.k='special' and style_name in('Sombra','Arcanista') then 3 when o.k='focus' and e<=1 then 5 else 0 end
  - case when e<3 then tactical_cost(o.k)*2 else 0 end +random()*14 desc limit 1
$$;
-- caller holds the same global battle advisory locks as the existing resolver.
create function wealth.tactical_advance(bid uuid,t timestamptz) returns boolean language plpgsql set search_path=wealth,pg_temp as $$
declare q tactical_duels; b military_battles; av bigint; dv bigint; ac text; dc text; ae int; de int; p int; delta bigint; as_ text; ds_ text; abot boolean; dbot boolean; ag int:=0; dg int:=0; done boolean; outcome text; h jsonb;
begin
 select * into q from tactical_duels where battle_id=bid for update;
 if not found or q.finished then return false;end if;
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
 h:=q.history||jsonb_build_array(jsonb_build_object('round',q.round_no,'actor',ac,'target',dc,'delta',delta,'actor_energy',ae,'target_energy',de,'actor_vitality',av,'target_vitality',dv));
 done:=q.round_no=7 or av=0 or dv=0;
 update tactical_duels set actor_choice=null,target_choice=null,actor_energy=ae,target_energy=de,actor_guard=ag,target_guard=dg,net=q.net,history=h,finished=done,
 round_no=case when done then q.round_no else q.round_no+1 end,due=t+interval '15 seconds' where battle_id=bid;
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
  update military_battles set deadline=t+interval '15 seconds' where id=bid;
 end if;
 return true;
end$$;
create function wealth.tactical_worker(t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare q record;
begin
 if not exists(select from tactical_duels where not finished) and not exists(select from tactical_balance where cycle<tactical_day(t)) then return;end if;
 if not pg_try_advisory_xact_lock(7283120) then return;end if;
 perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 for q in select battle_id from tactical_duels where not finished order by due limit 25 loop
  perform tactical_advance(q.battle_id,t);
 end loop;
 update tactical_balance b set ranking=ranking+greatest(0,vitality-1000),vitality=1000,cycle=tactical_day(t)
 where b.cycle<tactical_day(t) and not exists(select from tactical_duels q where not q.finished and b.home_id in(q.actor,q.target));
end$$;
create function wealth.tactical_state(bid uuid,w bigint) returns jsonb language sql stable set search_path=wealth,pg_temp as $$
 select jsonb_build_object('id',q.battle_id,'round',q.round_no,'due',q.due,'finished',q.finished,'history',q.history,'net',q.net,
 'my_side',case when w=q.actor then 'actor' else 'target' end,
 'selected',case when w=q.actor then q.actor_choice is not null else q.target_choice is not null end,
 'actor',jsonb_build_object('name',b.actor_name,'style',a.style,'people',a.people,'energy',q.actor_energy,'vitality',case when q.finished then (b.result->>'actor_vitality')::bigint else x.vitality end,'guard',q.actor_guard),
 'target',jsonb_build_object('name',b.target_name,'style',d.style,'people',d.people,'energy',q.target_energy,'vitality',case when q.finished then (b.result->>'target_vitality')::bigint else y.vitality end,'guard',q.target_guard),
 'outcome',b.result->>'outcome')
 from tactical_duels q join military_battles b on b.id=q.battle_id join homes a on a.id=q.actor join homes d on d.id=q.target join tactical_balance x on x.home_id=q.actor join tactical_balance y on y.home_id=q.target
 where q.battle_id=bid and w in(q.actor,q.target)
$$;
-- RLS and private schema prevent direct choice reads. Only the caller's ready flag leaves the server.
create function public.tactical_duel(req jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare w bigint;bid uuid; q wealth.tactical_duels;k text;op text:=req->>'op';t timestamptz:=clock_timestamp();r jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select h.id into strict w from wealth.homes h join public.chronicles c on c.owner_id=h.owner_id and c.chronicle_code=h.code where h.owner_id=auth.uid() and h.era=(select current_era from aeterna_private.world);
 if op='ranking' then
  perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
  perform wealth.tactical_open_balance(w,t);
  return jsonb_build_object('me',(select jsonb_build_object('vitality',vitality,'ranking',ranking,'wins',wins,'losses',losses) from wealth.tactical_balance where home_id=w),'rows',(select coalesce(jsonb_agg(to_jsonb(v)),'[]') from (select coalesce(c.player_name,h.nickname) name,h.people,h.style,b.ranking+case when b.cycle<wealth.tactical_day(t) and not exists(select from wealth.tactical_duels td where not td.finished and b.home_id in(td.actor,td.target)) then greatest(0,b.vitality-1000) else 0 end ranking,b.wins,b.losses from wealth.tactical_balance b join wealth.homes h on h.id=b.home_id left join public.chronicles c on c.owner_id=h.owner_id and c.chronicle_code=h.code where h.era=(select current_era from aeterna_private.world) order by 4 desc,b.wins desc,h.id limit 100)v));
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
end$$;
revoke all on function public.tactical_duel(jsonb) from public,anon;
grant execute on function public.tactical_duel(jsonb) to authenticated;

CREATE OR REPLACE FUNCTION wealth.military_resolve_due(t timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare b military_battles; r jsonb; cfg jsonb:=military_rules(); a jsonb; d jsonb;
 ap bigint; dp bigint; fraction numeric; cap numeric; protection int; x record; share record;
 exposed int; n int; deposited int; supports int; loot_report jsonb; distribution jsonb; done int:=0;
begin
 if not (select military_enabled from rules) then return 0;end if;
 if not exists(select from military_battles where status='preparing' and deadline<=t and not exists(select from tactical_duels q where q.battle_id=military_battles.id)) then return 0;end if;
 if not pg_try_advisory_xact_lock(7283120) then return 0;end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 for b in select * from military_battles where status='preparing' and deadline<=t and not exists(select from tactical_duels q where q.battle_id=military_battles.id) order by deadline,id limit 25 for update loop
   if b.era<>(select current_era from aeterna_private.world) then
     update military_battles set status='cancelled',ended_at=t where id=b.id;
     update military_participants set active=false where battle_id=b.id;
     continue;
   end if;
   if b.mode in ('duel','alliance_duel') and b.accepted_at is null then
 update military_battles set status='cancelled',ended_at=t where id=b.id;
 update military_participants set active=false where battle_id=b.id;
 perform military_notify(b.id,t);done:=done+1;continue;end if;
 select jsonb_agg(snapshot order by principal desc,code) into a from military_participants where battle_id=b.id and side='attack';
   select jsonb_agg(snapshot order by principal desc,code) into d from military_participants where battle_id=b.id and side='defense';
   r:=military_result(b.mode,a,d); ap:=(r->>'attack_points')::bigint;dp:=(r->>'defense_points')::bigint;
   fraction:=0;loot_report:='{}';
   if b.mode='raid' then
     cap:=(cfg->>'normal_loot_pct')::numeric/100;
     fraction:=case when dp=0 then case when ap>0 then cap else 0 end else military_curve(cfg->'loot_curve',ap::numeric*100/dp)/100 end;
     if b.mode not in ('duel','alliance_duel') and not (r->>'honorable')::boolean then fraction:=least(fraction,(cfg->>'dishonorable_loot_pct')::numeric/100);end if;
     select (cfg->'warehouse_protection'->>(depot-1))::int into protection from homes where id=b.target;
     select count(*)-1 into supports from military_participants where battle_id=b.id and side='attack';
     for x in select e.key item,c.kind,least(greatest(0,(e.value->>'free')::int),greatest(0,free_qty(b.target,e.key))) eligible
       from jsonb_each(b.target_stock) e join catalog c on c.id=e.key
       where c.kind='material' or (c.kind='decor' and c.recipe is not null and c.price is null) order by e.key
     loop
       exposed:=greatest(0,x.eligible-ceil(x.eligible::numeric*protection/100)::int);
       n:=floor(exposed*fraction)::int;distribution:='{}';
       if n>0 then
         perform put(b.target,x.item,-n);
         -- Maior resto fracionário; em empate principal primeiro, depois código.
         for share in with weighted as (
           select home_id,code,principal,case when supports=0 then 100 when principal then (cfg->>'attack_leader_share')::int*supports else 100-(cfg->>'attack_leader_share')::int end weight
           from military_participants where battle_id=b.id and side='attack'
         ), shares as (
           select *,n::bigint*weight/(100*greatest(supports,1)) base,n::bigint*weight%(100*greatest(supports,1)) remainder from weighted
         ) select *, (base+case when row_number() over(order by remainder desc,principal desc,code)<=n-sum(base) over() then 1 else 0 end)::int amount from shares
         loop
           deposited:=share.amount;
           perform put(share.home_id,x.item,deposited);
                   distribution:=distribution||jsonb_build_object(share.code,jsonb_build_object('amount',share.amount,'waiting',share.amount-deposited));
         end loop;
       end if;
       loot_report:=loot_report||jsonb_build_object(x.item,jsonb_build_object('eligible',x.eligible,'protected',x.eligible-exposed,'exposed',exposed,'taken',n,'distribution',distribution));
     end loop;
     r:=r||jsonb_build_object('warehouse_protection',protection);
   end if;
   if b.mode not in ('duel','alliance_duel') and not (r->>'honorable')::boolean then
     update homes set military_coward_until=t+make_interval(secs=>(cfg->>'cowardice_seconds')::int),revision=revision+1
     where id in(select home_id from military_participants where battle_id=b.id and side='attack');
   end if;
   if b.mode not in ('duel','alliance_duel') and r->>'outcome'='attack' then update homes set shield=greatest(shield,t+make_interval(secs=>(cfg->>'post_attack_seconds')::int)),revision=revision+1 where id=b.target;end if;
   update military_battles set status='resolved',ended_at=t,result=r||jsonb_build_object('loot_fraction',fraction),loot=loot_report where id=b.id; perform military_recognize(b.id,t);
   update military_participants set active=false where battle_id=b.id;
   perform military_notify(b.id,t);done:=done+1;
 end loop;
 return done;
end$function$;

CREATE OR REPLACE FUNCTION wealth.send_cart(w bigint, k text, n integer, boost text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a catalog;normal_free int;extra_free int;fast int;active_until timestamptz;ts timestamptz:=clock_timestamp();utility numeric:=0;home_level int;
begin
 select * into strict a from catalog where id=k and minutes>0;
 select greatest(0,r.carts[h.depot]-coalesce((select sum(carts-extra_carts) from trips where trips.h=w),0)),
   case when h.caravan_until>ts then greatest(0,2-coalesce((select sum(extra_carts) from trips where trips.h=w),0)) else 0 end,
   h.collection_boost_until
 into normal_free,extra_free,active_until from homes h cross join rules r where h.id=w;
 if n is null or n<1 or n>normal_free+extra_free then raise exception 'Carroças indisponíveis';end if;
 if nullif(boost,'') is not null then raise exception 'Aceleração agora é global. Atualize a página';end if;
 select coalesce(wealth.rune_utility(coalesce(c.dados_json,(select gear from aeterna_private.autonomous_agents where code=z.code and active)),'Abissal'),0) into utility from homes z left join public.chronicles c on c.owner_id=z.owner_id where z.id=w; fast:=least(n,extra_free);select home into strict home_level from homes where id=w;
 if fast>0 then insert into trips(h,item,carts,amount,due,extra_carts)
   values(w,k,fast,floor(fast*round(a.yield*(home_level+1)::numeric/2)*(100+utility)/100)::int,accelerated_due(ts+a.minutes*interval '40 seconds',ts,active_until),fast);end if;
 if n>fast then insert into trips(h,item,carts,amount,due)
   values(w,k,n-fast,floor((n-fast)*round(a.yield*(home_level+1)::numeric/2)*(100+utility)/100)::int,accelerated_due(ts+a.minutes*interval '60 seconds',ts,active_until));end if;
end$function$;

CREATE OR REPLACE FUNCTION wealth.bot_economy(w bigint)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes;r rules;target jsonb;action text;fort_no int:=0;k text;x record;free_carts int;n int;
begin
 select h.* into a from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active and aeterna_private.agent_life_day(b.id,clock_timestamp())<=60
 where h.id=w and h.owner_id is null and h.era=(select current_era from aeterna_private.world) for update of h;
 if not found then return;end if;
 select * into strict r from rules;
 if not (r.enabled and r.bots) or exists(select from production_jobs where h=w) then return;end if;
 if a.home<4 then
  target:=home_recipes()->(a.home+1)::text;action:='home';
 else
  select i into fort_no from generate_series(1,5) i where a.forts[i]<4 order by i limit 1;
  if found then action:='fort';target:=jsonb_build_object('rock',r.defense_cost[a.forts[fort_no]+1]);
  else
   select c.id,c.recipe into k,target from catalog c where c.kind='gear' and c.people is null and c.tier=1
    and not exists(select from places p where p.h=w and p.slot=c.slot) order by c.id limit 1;
   if found then action:='craft';
   elsif a.depot<6 then action:='depot';target:=depot_recipes()->(a.depot+1)::text;end if;
  end if;
 end if;
 if action is null then
  select jsonb_object_agg(id,r.capacity[a.depot]/6) into target from catalog where minutes>0;

 end if;
 perform flush(w);
 if action is not null and not exists(select from jsonb_each_text(target) t where free_qty(w,t.key)<t.value::int) then
  perform queue_production(w,action,k,coalesce(fort_no,0),clock_timestamp());
  update homes set revision=revision+1 where id=w;return;
 end if;
 select greatest(0,r.carts[a.depot]-coalesce(sum(carts),0)::int) into free_carts from trips where h=w;
 for x in select c.id,c.yield,greatest(0,t.value::int-free_qty(w,c.id)-coalesce((select sum(amount) from trips where h=w and item=c.id),0)::int) deficit
 from jsonb_each_text(target) t join catalog c on c.id=t.key where c.minutes>0 order by 3 desc,c.id loop
  exit when free_carts<=0;
  if x.deficit<=0 then continue;end if;
  n:=least(free_carts,ceil(x.deficit::numeric/round(x.yield*(a.home+1)::numeric/2))::int);
  if n>0 then begin perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;exception when sqlstate 'AET08' then null;end;end if;
 end loop;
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
   if exists(select from military_battles where era=cal.era and mode=kind and actor=a.id and target=b.id and status='cancelled'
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
  insert into tactical_duels(battle_id,actor,target,due) values(bid,b.actor,b.target,t+interval '15 seconds');
  update military_battles set deadline=t+interval '15 seconds' where id=bid;
 end if;
 perform military_notify(bid,t);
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
 if ((op='declare' and req->>'target' is not null) or (op='join' and exists(select from wealth.military_battles where id=(req->>'battle_id')::uuid and mode='duel'))) and req->>'tactical_version' is distinct from '1' then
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

CREATE OR REPLACE FUNCTION wealth.map_profile(z wealth.homes, a wealth.homes, d integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select map_profile_pre_duel(z,a,d)||jsonb_build_object('alliance_name',(select g.name from aeterna_private.named_alliance_members n join aeterna_private.named_alliances g on g.id=n.alliance_id and g.era=n.era where n.code=z.code and n.era=z.era limit 1),'portrait_variant',wealth.portrait_variant(z),'portrait_tier',case when exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and (c.is_eternal or c.is_divo)) then 4 else wealth.portrait_tier(wealth.home_life_day(z,now())) end,'coward_until',case when z.military_coward_until>now() then z.military_coward_until end,'power', (wealth.military_snapshot(z.id)->>'power')::bigint,'shield_active',coalesce(wealth.military_protected(z.id)>now(),false),'online',case when z.owner_id is not null then exists(select from aeterna_private.unlocked u where u.owner_id=z.owner_id and u.game_seen_at>now()-interval '3 minutes') else exists(select from aeterna_private.autonomous_agents aa where aa.code=z.code and aa.active and aa.last_at>now()-interval '20 minutes' and aa.activity not in ('descanso','repouso')) end,'generation',z.generation,'duel_blocked',z.duel_blocked,
 'duel_eligible',not (exists(select 1 from aeterna_private.named_alliance_members am join aeterna_private.named_alliance_members bm on bm.alliance_id=am.alliance_id and bm.era=am.era where am.code=a.code and bm.code=z.code and am.era=z.era) or exists(select 1 from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=z.code and p.era=z.era)) and wealth.home_life_day(z,now()) between 1 and 63 and wealth.home_life_day(a,now()) between 1 and 63 and ((z.owner_id is not null and exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and not c.is_eternal and not c.is_divo)) or (z.owner_id is null and exists(select from aeterna_private.autonomous_agents x where x.code=z.code and x.active))))
$function$;

CREATE OR REPLACE FUNCTION wealth.autonomous_combat(t timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a record; z record; n int:=0; own_power bigint; cfg jsonb:=military_rules(); choice numeric; slot_at timestamptz:=date_bin('10 minutes',t,'2000-01-01');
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
 and not exists(select from military_battles m where m.actor=h.id and m.declared_at>t-interval '4 hours')
 order by state.evaluated_at nulls first,random() limit 4 loop
   insert into aeterna_private.autonomous_combat_state values(a.agent_id,t) on conflict(agent) do update set evaluated_at=excluded.evaluated_at;
   if random()>least(.85,greatest(.35,a.weights[1]::numeric/100+.15)) then continue;end if;
   own_power:=(military_snapshot(a.id)->>'power')::bigint;
   choice:=random();
   select h.id,h.code into z from homes h
   where h.id<>a.id and h.era=a.era and wealth.home_life_day(h,t) between 6 and 60
     and (h.owner_id is not null or exists(select from aeterna_private.autonomous_agents b where b.code=h.code and b.active))
     and not military_locked(h.code) and (choice>=.10 or (h.owner_id is not null and exists(select from aeterna_private.unlocked u where u.owner_id=h.owner_id and u.game_seen_at>t-interval '3 minutes')) or (h.owner_id is null and exists(select from aeterna_private.autonomous_agents ag where ag.code=h.code and ag.active and bot_active_at(ag.id,t)))) and coalesce(military_protected(h.id),'-infinity')<=t
     and ((military_snapshot(h.id)->>'power')::bigint+case when choice>=.10 and choice<.75 then (military_snapshot(h.id)->>'territorial')::bigint+((coalesce((military_snapshot(h.id)->>'raid_fort_attack')::int,0)+coalesce((military_snapshot(h.id)->>'raid_fort_defense')::int,0))/2) else 0 end)*100>=own_power*(cfg->>'honor_pct')::int
     and (military_snapshot(h.id)->>'power')::bigint<=own_power*1.35
     and not exists(select from military_battles m where m.actor=a.id and m.target=h.id and m.declared_at>t-interval '12 hours')
   order by exists(select from military_battles m where m.actor=h.id and m.target=a.id and m.status='resolved' and m.ended_at>t-interval '7 days') desc,
    random()+case when h.owner_id is not null then -0.20 else 0 end limit 1;
   if not found then continue;end if;
   begin
    if choice<.10 then perform duel_declare(a.id,z.id,null,t);
    else perform military_declare(a.id,z.id,case when choice<.75 then 'raid' else 'attack' end,false,t);end if;n:=n+1;
   exception when others then raise warning 'Combate autônomo: %',sqlstate;end;
 end loop;
 return n;
end$function$;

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
 and bot_active_at(a.id,t)
 order by b.deadline limit 10 loop
   begin perform duel_join(q.bid,q.target,t);n:=n+1;
   exception when others then raise warning 'Aceite autônomo: %',sqlstate;end;
 end loop;
 return n;
end$function$;

CREATE OR REPLACE FUNCTION wealth.military_worker()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare t timestamptz:=clock_timestamp(); n int;
begin
 if (select mode from aeterna_private.vigil for share) is distinct from 'live' then return 0;end if;
 perform tactical_worker(t);
 n:=military_resolve_due(t);
 perform autonomous_duel_accept(t);
 perform autonomous_combat(t);
 return n;
end$function$;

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
 -- Keep economic and civil jobs from locking homes/agents in opposite order.
 perform pg_advisory_xact_lock(7283120);
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 select * into s from aeterna_private.autonomous_settings for update;
 if not s.enabled or s.maintenance or s.last_slot>=bucket then return 0; end if;
 select * into cal from aeterna_private.agent_calendar_at(t);
 -- A virada e a recuperação continuam sob responsabilidade do cron da 008/011.
 if cal.era<>(select current_era from aeterna_private.world) then return 0; end if;
 if s.cycle is distinct from cycle_date then s.processed:=0; end if;
 if cal.day<=60 and s.processed<s.quota then
   for a in select * from aeterna_private.autonomous_agents where active and due<=t and aeterna_private.agent_life_day(id,t)<=60
     order by due,id limit least(s.batch,s.quota-s.processed) for update skip locked loop
     begin
       if aeterna_private.agent_turn(a,aeterna_private.agent_life_day(a.id,t),t) then qty:=qty+1; end if;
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

revoke execute on function wealth.tactical_day(timestamptz),wealth.tactical_open_balance(bigint,timestamptz),wealth.tactical_cost(text),wealth.tactical_points(text,text),wealth.tactical_bot_choice(int,int,text,jsonb,text),wealth.tactical_advance(uuid,timestamptz),wealth.tactical_worker(timestamptz),wealth.tactical_state(uuid,bigint) from public,anon,authenticated;