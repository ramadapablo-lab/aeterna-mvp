begin;
set local lock_timeout='5s';
update wealth.rules set carts=array[4,5,6,7,8,10],store_cost=array[0,300,1200,2500,5000,10000],
 home_cost=array[0,1000,2500,5000],defense_cost=array[300,800,2000,5000] where singleton;
create or replace function wealth.home_recipes() returns jsonb language sql immutable set search_path=pg_catalog,pg_temp as $$
 select '{"2":{"wood":1000,"rock":900,"iron":600},"3":{"wood":2500,"rock":2000,"iron":1500,"crystal":1000},"4":{"wood":5000,"rock":4500,"iron":3500,"crystal":2500,"dust":1500,"shard":1000}}'::jsonb
$$;
-- Decorações de defesa fabricáveis, não vendidas por Áureos.
insert into wealth.catalog(id,label,kind,tier,recipe,tradable,lot,military_defense_points)
select 'ward_'||i,'Totem de defesa · '||(array['Comum','Incomum','Raro','Épico','Lendário','Ancestral'])[i],
 'decor',i,jsonb_build_object('rock',(array[150,350,800,1800,4000,8000])[i],
 'iron',(array[100,250,600,1200,3000,6000])[i],'dust',(array[20,40,80,160,350,700])[i]),
 true,1,(array[25,50,75,100,150,200])[i] from generate_series(1,6) i;
create function wealth.depot_recipes() returns jsonb language sql immutable set search_path=pg_catalog,pg_temp as $$
 select '{"2":{"wood":300,"rock":100,"iron":100},"3":{"wood":1200,"rock":800,"iron":500},"4":{"wood":2500,"rock":2000,"iron":1500},"5":{"wood":5000,"rock":4000,"iron":2500},"6":{"wood":10000,"rock":8000,"iron":6000}}'::jsonb
$$;
create or replace function wealth.production_times() returns jsonb language sql immutable set search_path=pg_catalog,pg_temp as $$
 select '{"craft":[10,20,40,60,120,240],"home":[0,60,180,360],"depot":[0,30,60,120,240,480],"fort":[15,30,60,120]}'::jsonb
$$;
create function wealth.rune_utility(j jsonb,kind text) returns numeric language sql immutable set search_path=pg_catalog,pg_temp as $$
 select least(case when kind='Fortuna' then 10 else 40 end,coalesce(sum(case when kind='Fortuna' then (array[0.5,1,2,3,4,5])[(r->>'rarity')::int+1] else (array[2,4,6,10,15,20])[(r->>'rarity')::int+1] end),0))
 from jsonb_array_elements(coalesce(j->'runeInventory','[]')) r
 where r->>'type'=kind and r->>'rarity' ~ '^[0-5]$' and r->>'instanceId' in
 (select value from jsonb_array_elements_text(coalesce(j->'equippedRunes','[]')) limit 2)
$$;
revoke all on function wealth.depot_recipes(),wealth.rune_utility(jsonb,text) from public,anon,authenticated;
-- Aplicar Fortuna apenas à emissão autoritativa de runas.
do $$declare s text;begin
 s:=pg_get_functiondef('wealth.authoritative_runes(jsonb,jsonb,integer,boolean,bigint,bigint)'::regprocedure);
 if strpos(s,'coalesce(aeterna_private.rune_bonus(prior,''Fortuna''),0)*.005')=0 then raise exception 'Versão incompatível de runas';end if;
 execute replace(s,'coalesce(aeterna_private.rune_bonus(prior,''Fortuna''),0)*.005','wealth.rune_utility(prior,''Fortuna'')/100');
 s:=pg_get_functiondef('public.riches(jsonb)'::regprocedure);
 if strpos(s,'''home_recipes'',home_recipes()')=0 then raise exception 'Contrato econômico incompatível';end if;
 execute replace(s,'''home_recipes'',home_recipes()','''home_recipes'',home_recipes(),''depot_recipes'',depot_recipes()');
end$$;
CREATE OR REPLACE FUNCTION wealth.queue_production(w bigint, action text, k text, fort_no integer, t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes;r rules;c catalog;x record;costs jsonb;level int;jkey text;mins int;
begin
 select * into strict a from homes where id=w for update;
 select * into strict r from rules;
 if action='craft' then
   select * into strict c from catalog where id=k and recipe is not null
    and kind in ('gear','counter','decor','aspect','relic') and (people is null or people=a.people);
   level:=greatest(1,least(6,coalesce(c.tier,1)));jkey:=k;costs:=c.recipe;
 elsif action='home' and a.home<4 then
   level:=a.home+1;jkey:='home';costs:=home_recipes()->level::text;
   if r.capacity[a.depot]<(select sum(value::int) from jsonb_each_text(costs)) then raise exception 'Amplie o Armazém primeiro';end if;
 elsif action='depot' and a.depot<6 then
   level:=a.depot+1;jkey:='depot';costs:=depot_recipes()->level::text;
 elsif action='fort' and fort_no between 1 and 4 and a.forts[fort_no]<4 then
   level:=a.forts[fort_no]+1;jkey:=fort_no::text;costs:=jsonb_build_object('rock',r.defense_cost[level]);
 else raise exception 'Produção inválida ou nível máximo';end if;
 if exists(select from production_jobs where h=w and kind=action and job_key=jkey) then raise exception 'Produção já em andamento';end if;
 mins:=(production_times()->action->>(level-1))::int;
 if action='craft' and a.owner_id is not null then
   mins:=ceil(mins*(100-coalesce((select wealth.rune_utility(dados_json,'Sabedoria') from public.chronicles where owner_id=a.owner_id),0))/100.0);
 end if;
 if mins is null or mins<=0 or costs is null then raise exception 'Receita indisponível';end if;
 for x in select key,value from jsonb_each_text(costs) order by key loop
   perform put(w,x.key,-x.value::int);
 end loop;
 insert into production_jobs(h,kind,job_key,item,target,due)
 values(w,action,jkey,case when action='craft' then k end,level,
   accelerated_due(t+make_interval(mins=>mins),t,a.production_boost_until));
end$function$
;
create or replace function wealth.bot_economy(w bigint) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare a homes;r rules;target jsonb;action text;fort_no int:=0;k text;x record;free_carts int;space int;n int;needed int;
begin
 select h.* into a from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active
 where h.id=w and h.owner_id is null and h.era=(select current_era from aeterna_private.world) for update of h;
 if not found then return;end if;
 select * into strict r from rules;
 if not (r.enabled and r.bots) or exists(select from production_jobs where h=w) then return;end if;
 if a.home<4 then
  target:=home_recipes()->(a.home+1)::text;action:='home';
 else
  select i into fort_no from generate_series(1,2) i where a.forts[i]<4 order by i limit 1;
  if found then action:='fort';target:=jsonb_build_object('rock',r.defense_cost[a.forts[fort_no]+1]);
  else
   select c.id,c.recipe into k,target from catalog c where c.kind='gear' and c.people is null and c.tier=1
    and not exists(select from places p where p.h=w and p.slot=c.slot) order by c.id limit 1;
   if found then action:='craft';end if;
  end if;
 end if;
 if action is null then
  select jsonb_object_agg(id,r.capacity[a.depot]/6) into target from catalog where minutes>0;
 else
  select sum(value::int) into needed from jsonb_each_text(target);
  if needed>r.capacity[a.depot] and a.depot<6 then target:=depot_recipes()->(a.depot+1)::text;action:='depot';end if;
 end if;
 if action is not null and not exists(select from jsonb_each_text(target) t where free_qty(w,t.key)<t.value::int) then
  perform queue_production(w,action,k,coalesce(fort_no,0),clock_timestamp());
  update homes set revision=revision+1 where id=w;return;
 end if;
 -- Não descartar enquanto há carga a caminho. Ao ficar sem espaço, Autônomos
 -- descartam somente matérias-primas excedentes à receita, como um jogador.
 if not exists(select from trips where h=w) and action is not null and room(w)<(select coalesce(sum(greatest(0,value::int-free_qty(w,key))),0) from jsonb_each_text(target)) then
  for x in select s.item,greatest(0,free_qty(w,s.item)-coalesce((target->>s.item)::int,0)) excess
   from stock s join catalog c on c.id=s.item where s.h=w and c.kind='material' loop
   if x.excess>0 then perform put(w,x.item,-x.excess);end if;
  end loop;
 end if;
 select greatest(0,r.carts[a.depot]-coalesce(sum(carts),0)::int),
 greatest(0,room(w)-coalesce(sum(amount),0)::int) into free_carts,space from trips where h=w;
 for x in select c.id,c.yield,greatest(0,t.value::int-free_qty(w,c.id)-coalesce((select sum(amount) from trips where h=w and item=c.id),0)::int) deficit
 from jsonb_each_text(target) t join catalog c on c.id=t.key where c.minutes>0 order by 3 desc,c.id loop
  exit when free_carts<=0 or space<=0;
  if x.deficit<=0 then continue;end if;
  n:=least(free_carts,ceil(x.deficit::numeric/x.yield)::int,ceil(space::numeric/x.yield)::int);
  if n>0 then perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;space:=space-n*x.yield;end if;
 end loop;
end$$;
-- Vitalidade: mesmo intervalo no servidor e no cliente. Relógio em curso
-- conserva a primeira data já adquirida; o novo intervalo vale nas recargas seguintes.
do $$declare s text;begin
 s:=pg_get_functiondef('public.save_world(jsonb,timestamp with time zone,integer)'::regprocedure);
 s:=regexp_replace(s,'select 600000-30000\*least\(5,[^;]+;','regen:=floor(600000*(100-wealth.rune_utility(j,''Vitalidade''))/100);');
 execute s;
 s:=pg_get_functiondef('public.recharge_activity(jsonb)'::regprocedure);
 s:=regexp_replace(s,'select 600000-30000\*least\(5,[^;]+;','regen:=floor(600000*(100-wealth.rune_utility(j,''Vitalidade''))/100);');
 execute s;
 s:=pg_get_functiondef('aeterna_private.agent_turn(aeterna_private.autonomous_agents,integer,timestamp with time zone)'::regprocedure);
 execute replace(s,'600-30*aeterna_private.rune_bonus(a.gear,''Vitalidade'')','600*(100-wealth.rune_utility(a.gear,''Vitalidade''))/100');
 s:=pg_get_functiondef('wealth.chronicle_rewards()'::regprocedure);
 execute replace(s,'if aeterna_private.rune_bonus(o,''Sabedoria'')>0 then p:=p+10;end if;','-- Sabedoria agora reduz fabricação, não concede Áureos.');
 s:=pg_get_functiondef('wealth.send_cart(bigint,text,integer,text)'::regprocedure);
 s:=replace(s,'fast:=least(n,extra_free);','fast:=least(n,extra_free);');
 s:=replace(s,'ts timestamptz:=clock_timestamp();','ts timestamptz:=clock_timestamp();utility numeric:=0;');
 s:=replace(s,'fast:=least(n,extra_free);','select coalesce(wealth.rune_utility(c.dados_json,''Abissal''),0) into utility from homes z left join public.chronicles c on c.owner_id=z.owner_id where z.id=w; fast:=least(n,extra_free);');
 s:=replace(s,'fast*a.yield,','floor(fast*a.yield*(100+utility)/100)::int,');
 s:=replace(s,'(n-fast)*a.yield,','floor((n-fast)*a.yield*(100+utility)/100)::int,');
 execute s;
end$$;
create function public.rune_converge(ids text[],expected timestamptz) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.chronicles;inv jsonb;selected jsonb;new_rune jsonb;typ text;tier int;stamp timestamptz;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 perform wealth.military_guard();
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 select * into strict c from public.chronicles where owner_id=auth.uid() for update;
 if expected is null or c.last_seen is distinct from expected then raise serialization_failure;end if;
 if coalesce(cardinality(ids),0)<>4 or (select count(distinct x) from unnest(ids) x)<>4 then raise exception 'Selecione quatro runas diferentes';end if;
 inv:=coalesce(c.dados_json->'runeInventory','[]');
 select jsonb_agg(r) into selected from jsonb_array_elements(inv) r where r->>'instanceId'=any(ids);
 if coalesce(jsonb_array_length(selected),0)<>4 then raise exception 'Runas não encontradas';end if;
 typ:=selected->0->>'type';tier:=(selected->0->>'rarity')::int;
 if typ is null or typ not in ('Fúria','Guardião','Fortuna','Sabedoria','Vitalidade','Abissal','Divindade') or tier not between 0 and 4
 or exists(select from jsonb_array_elements(selected) r where r->>'type' is distinct from typ or (r->>'rarity')::int is distinct from tier)
 or exists(select from unnest(ids) i where c.dados_json->'equippedRunes' ? i) then raise exception 'Quatro runas iguais, desequipadas e abaixo de Ancestral';end if;
 stamp:=greatest(clock_timestamp(),c.last_seen+interval '1 millisecond');
 new_rune:=jsonb_build_object('id','runa_'||typ,'name','Runa de '||typ,'type',typ,'rarity',tier+1,'instanceId','r-srv-'||gen_random_uuid()::text,'obtainedAt',floor(extract(epoch from stamp)*1000)::bigint);
 select coalesce(jsonb_agg(r),'[]')||jsonb_build_array(new_rune) into inv from jsonb_array_elements(inv) r where not (r->>'instanceId'=any(ids));
 update public.chronicles set dados_json=jsonb_set(c.dados_json,'{runeInventory}',inv),last_seen=stamp where owner_id=c.owner_id;
 return jsonb_build_object('last_seen',stamp,'runeInventory',inv,'rune',new_rune);
end$$;
revoke all on function public.rune_converge(text[],timestamptz) from public,anon;
grant execute on function public.rune_converge(text[],timestamptz) to authenticated;
commit;
