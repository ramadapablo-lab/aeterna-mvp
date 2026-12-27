BEGIN;
-- Armazém sem limite de armazenamento: mantém os percentuais militares existentes.
-- Snapshot privado dos registros afetados e definições anteriores, na mesma transação.
SET LOCAL lock_timeout = '10s';
SELECT 1 FROM aeterna_private.world FOR SHARE;
SELECT pg_advisory_xact_lock(201955);
LOCK TABLE wealth.stock IN SHARE ROW EXCLUSIVE MODE;
CREATE TABLE aeterna_private.warehouse_release_066_backup (
 h bigint, item text, qty integer, waiting integer, PRIMARY KEY(h,item)
);
ALTER TABLE aeterna_private.warehouse_release_066_backup ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON aeterna_private.warehouse_release_066_backup FROM PUBLIC, anon, authenticated;
INSERT INTO aeterna_private.warehouse_release_066_backup SELECT h,item,qty,waiting FROM wealth.stock;
CREATE TABLE aeterna_private.warehouse_release_066_functions (name text PRIMARY KEY, definition text NOT NULL);
ALTER TABLE aeterna_private.warehouse_release_066_functions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON aeterna_private.warehouse_release_066_functions FROM PUBLIC, anon, authenticated;
INSERT INTO aeterna_private.warehouse_release_066_functions
SELECT p.proname,pg_get_functiondef(p.oid) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='wealth' AND p.proname IN ('put','flush','deliver','queue_production','invade','military_resolve_due','bot_economy');
CREATE OR REPLACE FUNCTION wealth.put(w bigint, k text, n integer)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
begin
 if n<0 then
  if free_qty(w,k)< -n then raise exception 'Estoque livre insuficiente';end if;
  update stock set qty=qty+n where h=w and item=k;
 elsif n>0 then
  insert into stock(h,item,qty) values(w,k,n) on conflict(h,item) do update set qty=stock.qty+n;
 end if;
end$function$;

CREATE OR REPLACE FUNCTION wealth.flush(w bigint)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
begin
 update stock set qty=qty+waiting,waiting=0 where h=w and waiting>0;
end$function$;

CREATE OR REPLACE FUNCTION wealth.deliver(t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare x record;n int;bonus record;extra int;
begin
 for x in select * from trips where due<=t order by due,id for update loop
  n:=x.amount;
  insert into stock(h,item,qty,waiting) values(x.h,x.item,n,x.amount-n)
    on conflict(h,item) do update set qty=stock.qty+n,waiting=stock.waiting+excluded.waiting;
  insert into notices(h,body) select x.h,label||' · +'||n from catalog where id=x.item;
  -- Nenhuma origem implícita. A direção pode vincular um material exclusivo
  -- a uma rota existente do próprio povo, em unidades por carroça.
  for bonus in select c.id,c.label,(r.exclusive_sources->c.id->>'units')::int units
    from rules r cross join catalog c join homes z on z.people=c.people
    where z.id=x.h and c.kind='material' and r.exclusive_sources->c.id->>'route'=x.item loop
    if bonus.units>0 then
      extra:=x.carts*bonus.units;
      n:=extra;
      insert into stock(h,item,qty,waiting) values(x.h,bonus.id,n,extra-n)
        on conflict(h,item) do update set qty=stock.qty+n,waiting=stock.waiting+excluded.waiting;
      insert into notices(h,body) values(x.h,bonus.label||' · +'||n);
    end if;
  end loop;
  delete from trips where id=x.id;
 end loop;
end$function$;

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
 elsif action='depot' and a.depot<6 then
   level:=a.depot+1;jkey:='depot';costs:=depot_recipes()->level::text;
 elsif action='fort' and fort_no between 1 and 4 and a.forts[fort_no]<4 then
   level:=a.forts[fort_no]+1;jkey:=fort_no::text;costs:=jsonb_build_object('rock',r.defense_cost[level]);
 else raise exception 'Produção inválida ou nível máximo';end if;
 if exists(select from production_jobs where h=w and kind=action and job_key=jkey) then raise exception 'Produção já em andamento';end if;
 mins:=(production_times()->(case when action='craft' and c.kind in ('gear','counter') then 'equipment' else action end)->>(level-1))::int;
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
end$function$;

CREATE OR REPLACE FUNCTION wealth.invade(a wealth.homes, b wealth.homes, t timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare ok boolean;preserved boolean;x record;y orders;take int;lost int;cut int;debt int;res jsonb:='{}';r rules;
begin
 select * into r from rules;
 if a.owner_id is null or protection(b.id)>t or not (r.weakness ?& array['Sombra','Arcanista','Bastião','Sentinela']) then raise exception 'Proteção ou matriz pendente';end if;
 if a.seal then
   if exists(select from battles where h=a.id and target=b.id and sealed and at>t-interval '24 hours') then raise exception 'Selo em espera';end if;
   perform put(a.id,'seal',-1);
   update homes set seal=false where id=a.id;
 end if;
 ok:=score(a,b,true)>score(b,a,false);
 preserved:=coalesce(b.aegis>t and b.charges>0,false);
 if preserved and (ok or r.count_losses) then update homes set charges=charges-1 where id=b.id;end if;
 if ok then
  for x in select * from exposed(b.id) order by k loop
   lost:=floor(x.n*r.loot);
   take:=lost;
   if not a.seal or preserved then lost:=take;end if;
   if lost<=0 then continue;end if;
   debt:=lost-free_qty(b.id,x.k);
   for y in select * from orders where h=b.id and item=x.k and qty>0 and expires>t order by id desc loop
    exit when debt<=0;
    cut:=least(debt,y.qty);debt:=debt-cut;
    update orders set qty=qty-cut where id=y.id;
   end loop;
   perform put(b.id,x.k,-lost);perform put(a.id,x.k,take);
   res:=res||jsonb_build_object(x.k,jsonb_build_object('saque',take,'ruína',lost-take));
  end loop;
  -- Só recompensas não armazenáveis aprovadas explicitamente. Por padrão, nenhuma.
  for x in select e.key,e.value from jsonb_each_text(r.victory_rewards) e join catalog c on c.id=e.key where c.kind in ('decor','use') loop
    perform put(a.id,x.key,x.value::int);
    res:=res||jsonb_build_object(x.key,x.value::int);
  end loop;
  perform flush(b.id);
  update homes set shield=greatest(shield,t+interval '2 hours') where id=b.id;
 end if;
 insert into battles(h,target,at,win,sealed,result) values(a.id,b.id,t,ok,a.seal,res);
 insert into notices(h,body) values(b.id,case when ok then 'Invasão · '||res::text else 'Invasão repelida' end);
 return jsonb_build_object('vitória',ok,'materiais',res);
end$function$;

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
 if not exists(select from military_battles where status='preparing' and deadline<=t) then return 0;end if;
 if not pg_try_advisory_xact_lock(7283120) then return 0;end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 for b in select * from military_battles where status='preparing' and deadline<=t order by deadline,id limit 25 for update loop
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
   if b.mode not in ('duel','alliance_duel') then update homes set shield=greatest(shield,t+make_interval(secs=>(cfg->>'post_attack_seconds')::int)),revision=revision+1 where id=b.target;end if;
   update military_battles set status='resolved',ended_at=t,result=r||jsonb_build_object('loot_fraction',fraction),loot=loot_report where id=b.id; perform military_recognize(b.id,t);
   update military_participants set active=false where battle_id=b.id;
   perform military_notify(b.id,t);done:=done+1;
 end loop;
 return done;
end$function$;

CREATE OR REPLACE FUNCTION wealth.bot_economy(w bigint)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes;r rules;target jsonb;action text;fort_no int:=0;k text;x record;free_carts int;n int;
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
  n:=least(free_carts,ceil(x.deficit::numeric/x.yield)::int);
  if n>0 then perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;end if;
 end loop;
end$function$;

UPDATE wealth.stock SET qty=qty+waiting,waiting=0 WHERE waiting>0;
DO $$ BEGIN
 IF EXISTS (SELECT 1 FROM aeterna_private.warehouse_release_066_backup b FULL JOIN wealth.stock s USING(h,item)
 WHERE b.h IS NULL OR s.h IS NULL OR s.qty::bigint+s.waiting<>b.qty::bigint+b.waiting OR s.waiting<>0) THEN
  RAISE EXCEPTION 'Falha de conservação do estoque: migração revertida';
 END IF;
END $$;

COMMIT;
