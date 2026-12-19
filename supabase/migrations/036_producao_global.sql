begin;
set local lock_timeout='5s';

alter table wealth.homes add column production_boost_until timestamptz;
insert into wealth.catalog(id,label,kind,value,price,lot,tradable) values
 ('produce_10','Acelerador de Produção · 10 min','use',10,50,1,false),
 ('produce_30','Acelerador de Produção · 30 min','use',30,120,1,false),
 ('produce_60','Acelerador de Produção · 1 hora','use',60,200,1,false),
 ('produce_180','Acelerador de Produção · 3 horas','use',180,500,1,false);

-- Fila privada, sem workers por jogador. Um trabalho por item ou estrutura.
create table wealth.production_jobs(
 h bigint not null references wealth.homes(id) on delete cascade,
 kind text not null check(kind in ('craft','home','depot','fort')),
 job_key text not null,
 item text references wealth.catalog(id),
 target int not null check(target between 1 and 6),
 due timestamptz not null,
 primary key(h,kind,job_key),
 check((kind='craft' and item=job_key) or (kind<>'craft' and item is null))
);
create index production_jobs_due on wealth.production_jobs(due,h);
alter table wealth.production_jobs enable row level security;
revoke all on wealth.production_jobs from public,anon,authenticated;

-- Durações iniciais calibráveis, compartilhadas com a interface.
create function wealth.production_times() returns jsonb
language sql immutable set search_path=pg_catalog,pg_temp as $$
 select '{"craft":[5,10,15,20,25,30],"home":[0,60,120,240],"depot":[0,30,60,120],"fort":[10,20,30,40]}'::jsonb
$$;

create function wealth.queue_production(w bigint,action text,k text,fort_no int,t timestamptz)
returns void language plpgsql set search_path=wealth,pg_temp as $$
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
 elsif action='depot' and a.depot<4 then
   level:=a.depot+1;jkey:='depot';costs:=jsonb_build_object('wood',r.store_cost[level]);
 elsif action='fort' and fort_no between 1 and 4 and a.forts[fort_no]<4 then
   level:=a.forts[fort_no]+1;jkey:=fort_no::text;costs:=jsonb_build_object('rock',r.defense_cost[level]);
 else raise exception 'Produção inválida ou nível máximo';end if;
 if exists(select from production_jobs where h=w and kind=action and job_key=jkey) then raise exception 'Produção já em andamento';end if;
 mins:=(production_times()->action->>(level-1))::int;
 if mins is null or mins<=0 or costs is null then raise exception 'Receita indisponível';end if;
 for x in select key,value from jsonb_each_text(costs) order by key loop
   perform put(w,x.key,-x.value::int);
 end loop;
 insert into production_jobs(h,kind,job_key,item,target,due)
 values(w,action,jkey,case when action='craft' then k end,level,
   accelerated_due(t+make_interval(mins=>mins),t,a.production_boost_until));
end$$;

create function wealth.production_boost_add(w bigint,k text,n int,t timestamptz)
returns void language plpgsql set search_path=wealth,pg_temp as $$
declare duration int;start_at timestamptz;end_at timestamptz;
begin
 if k is null or k not in ('produce_10','produce_30','produce_60','produce_180') or n is null or n not between 1 and 100 then raise exception 'Acelerador ou quantidade inválida';end if;
 select value into strict duration from catalog where id=k and kind='use';
 select greatest(t,coalesce(production_boost_until,t)) into strict start_at from homes where id=w for update;
 perform put(w,k,-n);end_at:=start_at+make_interval(mins=>duration*n);
 update production_jobs set due=accelerated_due(due,start_at,end_at) where h=w and due>start_at;
 update homes set production_boost_until=end_at where id=w;
end$$;

-- Chamado pelo resolve existente (rotas/Corvo/cron). Entrega exatamente uma vez.
create function wealth.finish_production(t timestamptz) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare x production_jobs;a homes;slot_name text;i int;msg text;
begin
 for x in select j.* from production_jobs j join homes z on z.id=j.h
   where j.due<=t and z.era=(select current_era from aeterna_private.world)
   order by j.due,j.h,j.kind,j.job_key for update of j loop
   select * into strict a from homes where id=x.h for update;
   if x.kind='craft' then
     perform put(x.h,x.item,1);
     select 'Fabricação concluída: '||label,slot into msg,slot_name from catalog where id=x.item;
     if a.owner_id is null and slot_name is not null and not exists(select from places where h=x.h and slot=slot_name)
       then perform place(x.h,x.item,slot_name);end if;
   elsif x.kind='home' then
     update homes set home=greatest(home,x.target) where id=x.h;
     msg:='Habitat evoluído ao nível '||x.target;
   elsif x.kind='depot' then
     update homes set depot=greatest(depot,x.target) where id=x.h;
     msg:='Armazém ampliado ao nível '||x.target;
     perform flush(x.h);
   elsif x.kind='fort' then
     i:=x.job_key::int;
     update homes set forts[i]=greatest(forts[i],x.target) where id=x.h;
     if a.owner_id is null and not (i=any(a.armed)) and cardinality(a.armed)<2 then
       update homes set armed=array_append(armed,i) where id=x.h;
     end if;
     msg:='Defesa '||i||' concluída no nível '||x.target;
   end if;
   update homes set revision=revision+1 where id=x.h;
   insert into notices(h,at,body) values(x.h,t,msg);
   delete from production_jobs where h=x.h and kind=x.kind and job_key=x.job_key;
 end loop;
end$$;
revoke all on function wealth.production_times(),wealth.queue_production(bigint,text,text,int,timestamptz),wealth.production_boost_add(bigint,text,int,timestamptz),wealth.finish_production(timestamptz) from public,anon,authenticated;

create or replace function wealth.resolve(t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare x ravens;b homes;
begin
 for x in select * from ravens where arrival<=t and report is null order by arrival,id for update loop
   perform finish_production(x.arrival);
   perform deliver(x.arrival);
   select * into strict b from homes where id=x.target;
   update ravens set report=case when b.cloak>x.arrival then '{"oculto":true}'::jsonb else jsonb_build_object(
    'exposto',(select jsonb_object_agg(k,n) from exposed(b.id) where n>0),
    'equipado',(select jsonb_object_agg(slot,item) from places where h=b.id and slot!~'^d[0-9]'),
    'defesas',(select jsonb_object_agg(i,b.forts[i]) from unnest(b.armed) i),
    'escudo',protection(b.id),'égide',case when b.charges>0 then b.aegis end) end where id=x.id;
 end loop;
 perform finish_production(t);
 perform deliver(t);
end$$;

create or replace function wealth.bot_economy(w bigint) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare a homes; r rules; target jsonb; x record; free_carts int; space int;
  n int; i int; k text; changed boolean:=false; recipe_sum int;
begin
 select h.* into a from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active
 where h.id=w and h.owner_id is null and h.era=(select current_era from aeterna_private.world);
 if not found then return; end if;
 select * into strict r from rules;
 if not coalesce(r.enabled and r.bots,false) then return;end if;
 perform flush(w);
 -- Autônomos usam as mesmas receitas e tempos, sem aceleradores.
 if a.home<4 then
   target:=home_recipes()->(a.home+1)::text;
   select sum(value::int) into recipe_sum from jsonb_each_text(target);
   if a.depot<4 and (r.capacity[a.depot]<recipe_sum or room(w)<100)
      and free_qty(w,'wood')>=r.store_cost[a.depot+1]
      and not exists(select from production_jobs where h=w and kind='depot') then
     perform queue_production(w,'depot',null,0,clock_timestamp());changed:=true;
   end if;
   if r.capacity[a.depot]>=recipe_sum and not exists(
      select from jsonb_each_text(target) t where free_qty(w,t.key)<t.value::int)
      and not exists(select from production_jobs where h=w and kind='home') then
     perform queue_production(w,'home',null,0,clock_timestamp());changed:=true;
   end if;
 end if;
 if a.home<4 then
   target:=home_recipes()->(a.home+1)::text;
   select sum(value::int) into recipe_sum from jsonb_each_text(target);
   if r.capacity[a.depot]<recipe_sum then
     target:=jsonb_build_object('wood',r.store_cost[a.depot+1]);
   end if;
 else
   -- Defesas passivas: até duas armadas, tal como para jogadores.
   for i in 1..2 loop
     if a.forts[i]<4 and free_qty(w,'rock')>=r.defense_cost[a.forts[i]+1]
       and not exists(select from production_jobs where h=w and kind='fort' and job_key=i::text) then
       perform queue_production(w,'fort',null,i,clock_timestamp());changed:=true;
     end if;
   end loop;
   -- Equipamento comum inicial: somente se a receita completa estiver no estoque.
   select c.id into k from catalog c where c.kind='gear' and c.people is null and c.tier=1
      and not exists(select from places p where p.h=w and p.slot=c.slot)
      and not exists(select from production_jobs j join catalog q on q.id=j.item where j.h=w and j.kind='craft' and q.slot=c.slot)
      and not exists(select from jsonb_each_text(c.recipe) t where free_qty(w,t.key)<t.value::int)
      order by case c.slot when 'defense' then 0 else 1 end,c.id limit 1;
   if found then
     perform queue_production(w,'craft',k,0,clock_timestamp());
     changed:=true;
   end if;
   -- Estoque diversificado e pilhável, sem criar ordens de mercado automaticamente.
   select jsonb_object_agg(id,r.capacity[a.depot]/6) into target from catalog where minutes>0;
 end if;
 perform flush(w);
 if changed then update homes set revision=revision+1 where id=w; end if;
 select greatest(0,r.carts[a.depot]-coalesce(sum(carts),0)::int),
        greatest(0,room(w)-coalesce(sum(amount),0)::int
          -coalesce((select sum(waiting) from stock where h=w),0)::int)
 into free_carts,space from trips where h=w;
 -- Reservar espaço e descontar as rotas já em andamento para não encher o armazém em excesso.
 for x in select c.id,c.yield,
    greatest(0,t.value::int-free_qty(w,c.id)-coalesce((select sum(amount) from trips where h=w and item=c.id),0)::int) deficit
    from jsonb_each_text(target) t join catalog c on c.id=t.key
    where c.minutes>0 order by 3 desc,c.id
 loop
   exit when free_carts<=0 or space<=0;
   n:=least(free_carts,ceil(x.deficit::numeric/x.yield)::int,space/x.yield);
   if n>0 then
     perform send_cart(w,x.id,n,null);
     free_carts:=free_carts-n; space:=space-n*x.yield;
   end if;
 end loop;
end$$;
revoke all on function wealth.bot_economy(bigint) from public,anon,authenticated;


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
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict r from rules;
 if r.enabled is not true then raise exception 'Riquezas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 t:=clock_timestamp();
 select * into cal from aeterna_private.calendar_at(t);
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
   if act='scout' then perform scout(a,b,t);else reply:=invade(a,b,t);end if;
 elsif act in ('say','report','mute','hide','ban') and r.chat and cal.day>5 then perform speak(a,act,i,req->>'body',t);
 elsif act='unmute' and r.chat then delete from muted where h=a.id and other=i;
 else raise exception 'Operação bloqueada';end if;
 perform flush(a.id);
 select * into a from homes where id=a.id;
 admin_ok:=coalesce(public.asc_admin(),false);
 return jsonb_build_object('me',to_jsonb(a)-'owner_id','day',cal.day,'room',room(a.id),'visual',habitat_visual(a.id,t),'result',reply,
 'rules',case when req->>'init'='yes' then (to_jsonb(r)-'words')||jsonb_build_object('home_recipes',home_recipes(),'production_times',production_times(),'aureos_packs',jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5,'bonus',0),jsonb_build_object('name','Algibeira de Áureos','gold',500,'brl',10,'bonus',0),jsonb_build_object('name','Baú de Áureos','gold',1050,'brl',20,'bonus',5),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',50,'bonus',10),jsonb_build_object('name','Tesouro de Amaravati','gold',5750,'brl',100,'bonus',15),jsonb_build_object('name','Tesouro Ancestral','gold',12000,'brl',200,'bonus',20))) end,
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
end$function$
;
revoke all on function public.riches(jsonb) from public,anon;
grant execute on function public.riches(jsonb) to authenticated;

-- Um único prêmio por expedição validada, sem aumentar as chances de escudos.
-- Faixas provisórias: 3% / 0,5% / 0,1% para recargas de 1 / 2 / 5.
create function wealth.expedition_bonus_for_roll(p double precision) returns text
language sql immutable set search_path=pg_catalog,pg_temp as $$
 select coalesce(wealth.expedition_shield_for_roll(p),
   case when p>=0.10 and p<0.13 then 'recharge_1'
        when p>=0.13 and p<0.135 then 'recharge_2'
        when p>=0.135 and p<0.136 then 'recharge_5' end)
$$;
revoke all on function wealth.expedition_bonus_for_roll(double precision) from public,anon,authenticated;

create or replace function wealth.reward_expedition_shield()
returns trigger language plpgsql set search_path=wealth,pg_temp as $$
declare prize text;
begin
 if new.event !~ '^exp:[0-9]+$' then return new;end if;
 if not exists(select from homes where id=new.h and owner_id is not null) then return new;end if;
 prize:=expedition_bonus_for_roll(random());
 if prize is not null then
   perform put(new.h,prize,1);
   update reward_grants set bonus_item=prize where h=new.h and event=new.event;
   insert into notices(h,body) select new.h,'Recompensa de expedição: '||label||' encontrado.' from catalog where id=prize;
 end if;
 return new;
end$$;

commit;
