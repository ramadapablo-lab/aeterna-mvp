begin;
set local lock_timeout='5s';

-- Etapa A1: catálogo oficial e escudos acumuláveis. Não libera guerra nem pagamentos.
update wealth.catalog set price=null where price<=0;
update wealth.catalog set price=50 where price between 1 and 49;
update wealth.catalog set label='Escudo Comum',value=6,price=150 where id='small';
update wealth.catalog set label='Escudo Raro',value=12,price=250 where id='large';
insert into wealth.catalog(id,label,kind,value,price,lot,tradable)
values ('shield_24h','Escudo Ancestral','use',24,400,1,false),
       ('shield_48h','Escudo Lendário','use',48,650,1,false)
on conflict(id) do update set label=excluded.label,kind=excluded.kind,value=excluded.value,price=excluded.price,lot=excluded.lot,tradable=false;
alter table wealth.catalog add constraint catalog_minimum_aureos check(price is null or price>=50);

-- Caller holds the existing riches transaction lock and verified ownership.
-- No public grant: this function lives in the private wealth schema.
create or replace function wealth.shield_add(w bigint,k text,n integer,t timestamptz)
returns void language plpgsql set search_path=wealth,pg_temp as $$
declare hours int; until_at timestamptz;
begin
 if k is null or k not in ('small','large','shield_24h','shield_48h') or n is null or n not between 1 and 100 then
   raise exception 'Escudo ou quantidade inválida';
 end if;
 select value into strict hours from catalog where id=k and kind='use';
 select shield into until_at from homes where id=w for update;
 if not found then raise exception 'Habitat não encontrado';end if;
 perform put(w,k,-n);
 update homes set shield=greatest(t,coalesce(until_at,t))+make_interval(hours=>hours*n) where id=w;
end$$;
revoke all on function wealth.shield_add(bigint,text,integer,timestamptz) from public,anon,authenticated;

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
 select * into strict r from rules;
 if r.enabled is not true then raise exception 'Riquezas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 t:=clock_timestamp();
 select * into cal from aeterna_private.calendar_at(t);
 if cal.era<>(select current_era from aeterna_private.world) then raise exception 'Troca de Era';end if;
 if not exists(select from homes where era=cal.era and owner_id=auth.uid()) or view_name='map' then perform sync_homes(cal.era);end if;
 select z.* into strict a from homes z join public.chronicles c on z.owner_id=c.owner_id and z.code=c.chronicle_code where z.owner_id=auth.uid() and z.era=cal.era for update of z;
 perform resolve(t);
 if act is distinct from 'read' then
   if (req->>'home')::bigint is distinct from a.id or (req->>'rev')::bigint is distinct from a.revision then raise exception 'Estado desatualizado';end if;
   update homes set revision=revision+1 where id=a.id;
 end if;
 if act='read' then null;
 elsif act='collect' then perform send_cart(a.id,k,n,req->>'boost');
 elsif act='depot' and a.depot<4 then
   perform put(a.id,'wood',-r.store_cost[a.depot+1]);update homes set depot=depot+1 where id=a.id;
 elsif act='home' and a.home<4 then
   declare cost record; begin
 if r.capacity[a.depot] < (select sum(value::int) from jsonb_each_text(home_recipes()->(a.home+1)::text)) then raise exception 'Amplie o Armazém primeiro'; end if;
 for cost in select key,value from jsonb_each_text(home_recipes()->(a.home+1)::text) order by key loop perform put(a.id,cost.key,-cost.value::int); end loop;
 update homes set home=home+1 where id=a.id; end;
 elsif act in ('craft','recycle') then perform produce(a.id,k,act='recycle');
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
 elsif act='fort' and n between 1 and 4 and a.forts[n]<4 then
   perform put(a.id,'rock',-r.defense_cost[a.forts[n]+1]);update homes set forts[n]=forts[n]+1 where id=a.id;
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
 'rules',case when req->>'init'='yes' then (to_jsonb(r)-'words')||jsonb_build_object('home_recipes',home_recipes(),'aureos_packs',jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5,'bonus',0),jsonb_build_object('name','Algibeira de Áureos','gold',500,'brl',10,'bonus',0),jsonb_build_object('name','Baú de Áureos','gold',1050,'brl',20,'bonus',5),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',50,'bonus',10),jsonb_build_object('name','Tesouro de Amaravati','gold',5750,'brl',100,'bonus',15),jsonb_build_object('name','Tesouro Ancestral','gold',12000,'brl',200,'bonus',20))) end,
 'catalog',case when req->>'init'='yes' then (select jsonb_object_agg(c.id,to_jsonb(c)) from catalog c) end,
 'stock',(select jsonb_object_agg(item,jsonb_build_array(qty,waiting,free_qty(h,item))) from stock where h=a.id),
 'places',(select jsonb_object_agg(slot,item) from places where h=a.id),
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
commit;
