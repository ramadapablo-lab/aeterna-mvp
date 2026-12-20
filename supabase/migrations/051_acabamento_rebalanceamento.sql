begin;
set local lock_timeout='5s';
-- Uma jornada de 8h por dia para cada Autônomo, distribuída ao longo do dia.
-- As rotas e produções já iniciadas continuam até o fim normal.
create function wealth.bot_active_at(agent_id int,t timestamptz) returns boolean
language sql immutable set search_path=pg_catalog,pg_temp as $$
 select mod(extract(hour from t at time zone 'UTC')::int+mod(agent_id*7,24)+24,24)<8
$$;
revoke all on function wealth.bot_active_at(integer,timestamptz) from public,anon,authenticated;

-- Contrapesos existentes continuam no inventário. Nova escolha usa somente
-- um espaço, sem impedir que estilos escolham qualquer contrapeso fabricado.
create or replace function wealth.place(w bigint,k text,pos text) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare a catalog;me homes;
begin
 select * into strict me from homes where id=w;
 if k is null then delete from places where h=w and slot=pos;return;end if;
 select * into strict a from catalog where id=k and (people is null or people=me.people);
 if a.kind='counter' then
   if pos not in ('natural','choice') then raise exception 'Espaço inválido';end if;
   delete from places where h=w and slot in ('natural','choice');
   pos:='choice';
 elsif a.kind='decor' then
   if pos !~ '^d[1-9][0-9]?$' or substr(pos,2)::int>(select slots[me.home] from rules) then raise exception 'Espaço inválido';end if;
 elsif a.kind='aspect' then
   if pos<>'aspect' then raise exception 'Espaço inválido';end if;
 elsif a.kind<>'gear' or pos is distinct from a.slot then raise exception 'Espaço inválido';end if;
 delete from places where h=w and slot=pos;
 if free_qty(w,k)<1 then raise exception 'Item indisponível';end if;
 insert into places values(w,pos,k);
end$$;
-- Custo proporcional à raridade, sem itens de contrapeso de valor insignificante.
update wealth.catalog set recipe=jsonb_build_object(
 'crystal',(array[200,450,1000,2000])[tier-2],
 'shard',(array[50,100,200,400])[tier-2])
 where kind='counter' and tier between 3 and 6;
create or replace function wealth.bot_economy(w bigint) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare a homes;r rules;target jsonb;action text;fort_no int:=0;k text;x record;free_carts int;space int;n int;needed int;shortage int;release int;
begin
 select h.* into a from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active and wealth.bot_active_at(b.id,clock_timestamp())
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
   if found then action:='craft';
   elsif a.depot<6 then action:='depot';target:=depot_recipes()->(a.depot+1)::text;end if;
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
 -- Recuperar carga já entregue antes de enviar novas carroças; só aceitar
 -- materiais necessários à meta atual quando o espaço for escasso.
 if action is not null and not exists(select from trips where h=w) then
  select coalesce(sum(greatest(0,value::int-free_qty(w,key))),0) into shortage from jsonb_each_text(target);
  release:=greatest(0,shortage-room(w));
  if release>0 then
   for x in select s.item,greatest(0,free_qty(w,s.item)-coalesce((target->>s.item)::int,0)) excess
    from stock s join catalog c on c.id=s.item where s.h=w and c.kind='material' order by s.item loop
    exit when release<=0;
    n:=least(release,x.excess);
    if n>0 then perform put(w,x.item,-n);release:=release-n;end if;
   end loop;
  end if;
 end if;
 for x in select s.item,least(s.waiting,greatest(0,coalesce((target->>s.item)::int,0)-free_qty(w,s.item))) take
  from stock s where s.h=w and s.waiting>0 order by s.item loop
   n:=least(room(w),x.take);
   if n>0 then update stock set qty=qty+n,waiting=waiting-n where h=w and item=x.item;end if;
 end loop;
 if action is not null and not exists(select from jsonb_each_text(target) t where free_qty(w,t.key)<t.value::int) then
  perform queue_production(w,action,k,coalesce(fort_no,0),clock_timestamp());
  update homes set revision=revision+1 where id=w;return;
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
-- A interface da Forja recebe os parâmetros no mesmo carregamento do catálogo.
do $$declare s text;begin
 s:=pg_get_functiondef('public.riches(jsonb)'::regprocedure);
 if strpos(s,$old$'depot_recipes',depot_recipes()$old$)=0 then raise exception 'Contrato de economia incompatível';end if;
 execute replace(s,$old$'depot_recipes',depot_recipes()$old$,$new$'depot_recipes',depot_recipes(),'military_rules',military_rules()$new$);
end$$;
commit;
