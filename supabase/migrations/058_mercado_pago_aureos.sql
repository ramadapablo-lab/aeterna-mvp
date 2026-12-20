-- Reimplantação: catálogo fixo, pedidos vinculados à conta e concessão atômica.
-- Não modifica o histórico de public.mp_payments (compras antigas).
create table aeterna_private.mp_aureos_orders (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null,
 home_id bigint not null,
 code text not null,
 era integer not null,
 pack text not null,
 gold integer not null check(gold>0),
 cents integer not null check(cents>0),
 created_at timestamptz not null default now(),
 status text not null default 'pending' check(status in ('pending','credited','review')),
 payment_id text unique,
 credited_at timestamptz,
 review_reason text
);
create index mp_aureos_orders_owner_idx on aeterna_private.mp_aureos_orders(owner_id,created_at desc);
create table aeterna_private.mp_aureos_receipts (
 payment_id text primary key, order_id uuid not null references aeterna_private.mp_aureos_orders(id),
 status text not null, cents integer not null, currency text not null,
 seen_at timestamptz not null default now()
);
alter table aeterna_private.mp_aureos_orders enable row level security;
alter table aeterna_private.mp_aureos_receipts enable row level security;
revoke all on aeterna_private.mp_aureos_orders,aeterna_private.mp_aureos_receipts from public,anon,authenticated,service_role;

create function public.mp_aureos_create(owner_in uuid,pack_in text) returns jsonb
language plpgsql security definer set search_path=pg_catalog,pg_temp as $$
declare h wealth.homes%rowtype; p record; o aeterna_private.mp_aureos_orders%rowtype;
begin
 if owner_in is null then raise exception 'Conta obrigatória'; end if;
 if not exists(select 1 from aeterna_private.vigil where mode='live') then raise exception 'Loja temporariamente indisponível'; end if;
 select * into p from (values
 ('250',250,500),('500',500,1000),('1050',1050,2000),('2750',2750,5000),('5750',5750,10000)
 ) t(pack,gold,cents) where pack=pack_in;
 if not found then raise exception 'Pacote indisponível'; end if;
 perform pg_advisory_xact_lock(hashtextextended(owner_in::text,581));
 if (select count(*) from aeterna_private.mp_aureos_orders where owner_id=owner_in and created_at>now()-interval '10 minutes')>=10 then raise exception 'Aguarde antes de tentar novamente'; end if;
 select z.* into strict h from wealth.homes z
 join public.chronicles c on c.owner_id=z.owner_id and c.chronicle_code=z.code
 join aeterna_private.world w on w.current_era=z.era
 where z.owner_id=owner_in;
 insert into aeterna_private.mp_aureos_orders(owner_id,home_id,code,era,pack,gold,cents)
 values(owner_in,h.id,h.code,h.era,p.pack,p.gold,p.cents) returning * into o;
 return jsonb_build_object('id',o.id,'gold',o.gold,'cents',o.cents);
end$$;

create function public.mp_aureos_status(owner_in uuid,order_in uuid) returns jsonb
language sql security definer set search_path=pg_catalog,pg_temp as $$
 select jsonb_build_object('id',id,'status',status,'gold',gold,'cents',cents,'credited_at',credited_at)
 from aeterna_private.mp_aureos_orders where id=order_in and owner_id=owner_in
$$;

create function public.mp_aureos_confirm(order_in uuid,payment_in text,status_in text,cents_in integer,currency_in text) returns jsonb
language plpgsql security definer set search_path=pg_catalog,pg_temp as $$
declare o aeterna_private.mp_aureos_orders%rowtype; h wealth.homes%rowtype; receipt aeterna_private.mp_aureos_receipts%rowtype;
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
 update wealth.homes set gold=gold+o.gold,revision=revision+1 where id=h.id;
 update aeterna_private.mp_aureos_orders set status='credited',payment_id=payment_in,credited_at=now() where id=o.id;
 return jsonb_build_object('status','credited','gold',o.gold);
end$$;
revoke all on function public.mp_aureos_create(uuid,text),public.mp_aureos_status(uuid,uuid),public.mp_aureos_confirm(uuid,text,text,integer,text) from public,anon,authenticated;
grant execute on function public.mp_aureos_create(uuid,text),public.mp_aureos_status(uuid,uuid),public.mp_aureos_confirm(uuid,text,text,integer,text) to service_role;
