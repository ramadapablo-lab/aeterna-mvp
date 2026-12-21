-- Snapshot dos bônus por pedido; pedidos anteriores mantêm os termos originais.
alter table aeterna_private.mp_aureos_orders add column gifts text[] not null default '{}'::text[];
create function aeterna_private.mp_pack_gifts(pack_in text) returns text[]
language sql immutable set search_path to pg_catalog, pg_temp as $$
 select case pack_in when '1575' then array['small'] when '2750' then array['small','attack_2'] when '5750' then array['large','attack_3'] else array[]::text[] end
$$;
revoke all on function aeterna_private.mp_pack_gifts(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.mp_aureos_confirm(order_in uuid, payment_in text, status_in text, cents_in integer, currency_in text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
declare o aeterna_private.mp_aureos_orders%rowtype; h wealth.homes%rowtype; receipt aeterna_private.mp_aureos_receipts%rowtype; gift text;
begin
 if payment_in is null or payment_in !~ '^[0-9]{1,40}$' or status_in is null or cents_in is null or currency_in is null then raise exception 'Pagamento inválido'; end if;
 select * into o from aeterna_private.mp_aureos_orders where id=order_in for update;
 if not found then return jsonb_build_object('status','unknown_order'); end if;
 -- Serializa também notificações com o mesmo ID associadas a pedidos diferentes.
 perform pg_advisory_xact_lock(hashtextextended(payment_in,582));
 select * into receipt from aeterna_private.mp_aureos_receipts where payment_id=payment_in;
 if found and receipt.order_id<>o.id then return jsonb_build_object('status','payment_conflict'); end if;
 insert into aeterna_private.mp_aureos_receipts(payment_id,order_id,status,cents,currency)
 values(payment_in,o.id,status_in,cents_in,currency_in)
 on conflict(payment_id) do update set status=excluded.status,cents=excluded.cents,currency=excluded.currency,seen_at=now();
 if status_in in ('refunded','charged_back','in_mediation') then
   update aeterna_private.mp_aureos_orders set status='review',review_reason='Pagamento contestado ou estornado' where id=o.id;
   return jsonb_build_object('status','review');
 end if;
 if status_in<>'approved' then return jsonb_build_object('status',o.status); end if;
 if o.payment_id=payment_in and cents_in=o.cents and currency_in='BRL' then return jsonb_build_object('status',o.status,'duplicate',true); end if;
 if o.payment_id is not null or o.status='review' or cents_in<>o.cents or currency_in<>'BRL' then
   update aeterna_private.mp_aureos_orders set status='review',review_reason='Pagamento adicional ou divergência de valor/moeda' where id=o.id;
   return jsonb_build_object('status','review');
 end if;
 select z.* into h from wealth.homes z
 join public.chronicles c on c.owner_id=z.owner_id and c.chronicle_code=z.code
 join aeterna_private.world w on w.current_era=z.era
 where z.id=o.home_id and z.owner_id=o.owner_id and z.code=o.code and z.era=o.era for update of z;
 if not found then
   update aeterna_private.mp_aureos_orders set status='review',review_reason='Crônica ou Era mudou' where id=o.id;
   return jsonb_build_object('status','review');
 end if;
 foreach gift in array o.gifts loop
   perform wealth.put(h.id,gift,1);
 end loop;
 update wealth.homes set gold=gold+o.gold,revision=revision+1 where id=h.id;
 update aeterna_private.mp_aureos_orders set status='credited',payment_id=payment_in,credited_at=now() where id=o.id;
 return jsonb_build_object('status','credited','gold',o.gold,'gifts',o.gifts);
end$function$;

CREATE OR REPLACE FUNCTION public.mp_aureos_create(owner_in uuid, pack_in text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
declare h wealth.homes%rowtype; p record; o aeterna_private.mp_aureos_orders%rowtype;
begin
 if owner_in is null then raise exception 'Conta obrigatória'; end if;
 if not exists(select 1 from aeterna_private.vigil where mode='live') then raise exception 'Loja temporariamente indisponível'; end if;
 select * into p from (values
 ('250',250,500),('500',500,1000),('1050',1050,2000),('1575',1575,3000),('2750',2750,5000),('5750',5750,10000)
 ) t(pack,gold,cents) where pack=pack_in;
 if not found then raise exception 'Pacote indisponível'; end if;
 perform pg_advisory_xact_lock(hashtextextended(owner_in::text,581));
 if (select count(*) from aeterna_private.mp_aureos_orders where owner_id=owner_in and created_at>now()-interval '10 minutes')>=10 then raise exception 'Aguarde antes de tentar novamente'; end if;
 select z.* into strict h from wealth.homes z
 join public.chronicles c on c.owner_id=z.owner_id and c.chronicle_code=z.code
 join aeterna_private.world w on w.current_era=z.era
 where z.owner_id=owner_in;
 insert into aeterna_private.mp_aureos_orders(owner_id,home_id,code,era,pack,gold,cents,gifts)
 values(owner_in,h.id,h.code,h.era,p.pack,p.gold,p.cents,aeterna_private.mp_pack_gifts(p.pack)) returning * into o;
 return jsonb_build_object('id',o.id,'gold',o.gold,'cents',o.cents,'gifts',o.gifts);
end$function$;

CREATE OR REPLACE FUNCTION public.mp_aureos_notifications(owner_in uuid, order_in uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
declare notices jsonb;
begin
 if owner_in is null then raise exception 'Conta obrigatória'; end if;
 with candidates as (
  select id from aeterna_private.mp_aureos_orders
  where owner_id=owner_in and status='credited' and notified_at is null
  order by credited_at limit 20 for update skip locked
 ), touched as (
  update aeterna_private.mp_aureos_orders o set notified_at=now() from candidates c where o.id=c.id
  returning o.gold,o.id,o.gifts
 ) select coalesce(jsonb_agg(jsonb_build_object('id',id,'gold',gold,'gifts',gifts)),'[]'::jsonb) into notices from touched;
 return jsonb_build_object('credits',notices,'pending',exists(
  select 1 from aeterna_private.mp_aureos_orders where owner_id=owner_in and status='pending' and created_at>now()-interval '60 days' and (order_in is null or id=order_in)
 ));
end$function$;

CREATE OR REPLACE FUNCTION public.mp_aureos_status(owner_in uuid, order_in uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
 select jsonb_build_object('id',id,'status',status,'gold',gold,'cents',cents,'credited_at',credited_at,'gifts',gifts)
 from aeterna_private.mp_aureos_orders where id=order_in and owner_id=owner_in
$function$;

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
 perform aeterna_private.gate('wealth'); if act is distinct from 'read' then perform wealth.military_guard(); end if;
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict r from rules;
 if r.enabled is not true then raise exception 'Riquezas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 t:=clock_timestamp();
 select * into cal from aeterna_private.life_calendar_at(t);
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
   if n is null or n<1 or not exists(select from catalog where id=k and kind in ('decor','aspect','use')) or (k='seal' and a.seal) then raise exception 'Item não pode ser descartado';end if;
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
   if coalesce(wealth.home_life_day(b,t),64) not between 6 and 60 then raise exception 'Fase protegida';end if;
   if act='scout' then perform scout(a,b,t);else reply:=invade(a,b,t);end if;
 elsif act in ('say','report','mute','hide','ban') and r.chat and cal.day>5 then perform speak(a,act,i,req->>'body',t);
 elsif act='unmute' and r.chat then delete from muted where h=a.id and other=i;
 else raise exception 'Operação bloqueada';end if;
 perform flush(a.id);
 select * into a from homes where id=a.id;
 admin_ok:=coalesce(public.asc_admin(),false);
 return jsonb_build_object('me',to_jsonb(a)-'owner_id','day',cal.day,'room',room(a.id),'visual',habitat_visual(a.id,t),'result',reply,
 'rules',case when req->>'init'='yes' then (to_jsonb(r)-'words')||jsonb_build_object('home_recipes',home_recipes(),'depot_recipes',depot_recipes(),'military_rules',military_rules(),'production_times',production_times(),'aureos_packs',jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5,'bonus',0,'gifts',aeterna_private.mp_pack_gifts('250')),jsonb_build_object('name','Algibeira de Áureos','gold',500,'brl',10,'bonus',0,'gifts',aeterna_private.mp_pack_gifts('500')),jsonb_build_object('name','Baú de Áureos','gold',1050,'brl',20,'bonus',5,'gifts',aeterna_private.mp_pack_gifts('1050')),jsonb_build_object('name','Cofre de Áureos','gold',1575,'brl',30,'bonus',5,'gifts',aeterna_private.mp_pack_gifts('1575')),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',50,'bonus',10,'gifts',aeterna_private.mp_pack_gifts('2750')),jsonb_build_object('name','Tesouro de Amaravati','gold',5750,'brl',100,'bonus',15,'gifts',aeterna_private.mp_pack_gifts('5750')))) end,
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
end$function$;

