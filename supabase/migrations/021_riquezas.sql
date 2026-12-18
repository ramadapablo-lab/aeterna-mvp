begin;
create schema wealth;
revoke all on schema wealth from public,anon,authenticated;
set local search_path=wealth,pg_catalog;

-- Parâmetros de homologação. Liberações exigem decisão explícita fora do cliente.
create table rules(
 singleton boolean primary key default true check(singleton),
 enabled boolean default false, market boolean default false, shop boolean default false,
 war boolean default false, chat boolean default false, bots boolean default false,
 weakness jsonb not null default '{}', count_losses boolean default true, cancel_seal boolean default true,
 capacity int[] default '{500,1500,4000,10000}', carts int[] default '{4,5,6,6}',
 slots int[] default '{8,12,18,24}', listings int[] default '{5,10,15,20}',
 store_cost int[] default '{0,80,220,600}', home_cost int[] default '{0,60,160,400}',
 defense_cost int[] default '{20,50,100,200}', guard int[] default '{0,10,20,30,40}',
 reduction int[] default '{10,20,30,40}', tax numeric default .05, recycle numeric default .40,
 loot numeric default .90, skill int default 30, fort int default 4,
 exclusive_sources jsonb default '{}', victory_rewards jsonb default '{}', bot_price int default 1, words text[] default '{idiota,imbecil,otário,merda}'
);
insert into rules default values;
create table catalog(
 id text primary key, label text not null, kind text not null, minutes int, yield int,
 people text, slot text, tier int, effect text, value int, recipe jsonb, price int,
 tradable boolean not null default false
);
insert into catalog(id,label,kind,minutes,yield,tradable) values
 ('wood','Madeira ancestral','material',10,25,true),('rock','Pedra bruta','material',15,20,true),
 ('iron','Minério de ferro','material',20,15,true),('crystal','Cristal puro','material',25,12,true),
 ('dust','Pó de essência','material',30,8,true),('shard','Fragmento ancestral','material',40,4,true);
insert into catalog(id,label,kind,people,tradable)
select 'rare_'||p,name,'material',p,true from (values ('alvor','Opala Celestial'),('nyxel','Fragmento Estelar'),
 ('ametis','Ametista Primordial'),('solis','Núcleo Solar'),('zefiro','Cristal dos Ventos'),('florael','Semente Eterna'),
 ('coralim','Âmbar Incandescente'),('rosalia','Quartzo das Memórias'),('aquaris','Pérola Abissal'),('rubion','Obsidiana Rubra')) t(p,name);
insert into catalog(id,label,kind,slot,tier,effect,value,recipe,tradable,people)
select s||'_'||i||coalesce('_'||p,''),title||coalesce(' · '||initcap(p),''),'gear',s,i,s,i*3,
 jsonb_build_object('iron',4*i,'dust',2*i,'wood',6*i)||case when p is null then '{}'::jsonb else jsonb_build_object('rare_'||p,i) end,true,p
from (values('attack','Crista de impacto'),('defense','Placa de proteção'),('speed','Membrana de impulso'),('focus','Núcleo de concentração')) a(s,title)
cross join generate_series(1,6) i cross join (select people p from catalog where people is not null union all select null) b;
insert into catalog(id,label,kind,tier,effect,value,recipe,tradable)
select k||i,title,'counter',i+2,style,reduction[i],jsonb_build_object('crystal',4*i,'shard',2*i),true
from (values('silence','Égide do Silêncio','Arcanista'),('eye','Olho do Revelador','Sombra'),
 ('fracture','Fratura do Colosso','Bastião'),('veil','Véu da Imprecisão','Sentinela')) a(k,title,style)
cross join generate_series(1,4) i cross join rules;
insert into catalog(id,label,kind,recipe,tradable) values
 ('arch','Arco de pedra','decor','{"rock":10}',true),('garden','Jardim de cristais','decor','{"crystal":6,"wood":5}',true),
 ('relic','Relíquia','relic',null,false);
insert into catalog(id,label,kind,value,price,tradable) values
 ('small','Escudo Menor','use',6,20,false),('large','Escudo Maior','use',12,35,false),
 ('aegis','Égide da Preservação','use',12,30,false),('seal','Selo da Ruína','use',2,40,false),
 ('cloak','Manto do Ocultamento','use',12,25,false),('wind','Ventos da Pressa','use',25,10,false),
 ('breath','Sopro do Infinito','use',50,18,false),('fountain','Fonte de Amaravati','decor',0,80,true),
 ('aspect','Aspecto da Eternidade','aspect',0,100,false);
create table homes(
 id bigint generated always as identity primary key, era int not null, code text not null,
 owner_id uuid, unique(era,code),unique(era,owner_id),people text not null,style text not null,nickname text not null,
 depot int not null default 1 check(depot between 1 and 4), home int not null default 1 check(home between 1 and 4),
 gold numeric(18,2) not null default 0 check(gold>=0), forts int[] default '{0,0,0,0}',armed int[] default '{}',
 shield timestamptz, cloak timestamptz,aegis timestamptz,charges int default 0,seal boolean default false,
 alert timestamptz, revision bigint not null default 0
);
create table stock(h bigint references homes,item text references catalog,qty int not null check(qty>=0),
 waiting int not null default 0 check(waiting>=0),primary key(h,item));
create table places(h bigint references homes,slot text,item text not null references catalog,primary key(h,slot));
create table trips(id bigint generated always as identity primary key,h bigint references homes,item text references catalog,
 carts int not null check(carts>0),amount int not null check(amount>0),due timestamptz not null);
create index on trips(due);
create table notices(id bigint generated always as identity primary key,h bigint references homes,at timestamptz default now(),body text);
create table orders(id bigint generated always as identity primary key,h bigint references homes,item text references catalog,
 qty int not null check(qty>=0),price int not null check(price>0),expires timestamptz default now()+interval '48 hours');
create index on orders(h,item);
create table trades(id bigint generated always as identity primary key,at timestamptz default now(),listing bigint,buyer bigint,seller bigint,item text,qty int,total numeric,tax numeric);
create function room(w bigint) returns int language sql stable set search_path=wealth,pg_temp as $$
 select capacity[depot]-coalesce((select sum(qty) from stock join catalog on item=catalog.id where h=w and kind='material'),0)::int
 from homes cross join rules where homes.id=w
$$;
create function free_qty(w bigint,k text) returns int language sql stable set search_path=wealth,pg_temp as $$
 select coalesce((select qty from stock where h=w and item=k),0)
 -(select count(*)::int from places where h=w and item=k)
 -coalesce((select sum(qty)::int from orders where h=w and item=k and expires>now()),0)
$$;
create function put(w bigint,k text,n int) returns void language plpgsql set search_path=wealth,pg_temp as $$
begin
 if n<0 then
  if free_qty(w,k)< -n then raise exception 'Estoque livre insuficiente';end if;
  update stock set qty=qty+n where h=w and item=k;
 elsif n>0 then
  if (select kind='material' from catalog where id=k) and room(w)<n then raise exception 'Sem capacidade';end if;
  insert into stock(h,item,qty) values(w,k,n) on conflict(h,item) do update set qty=stock.qty+n;
 end if;
end$$;
create function flush(w bigint) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare x record;n int;
begin
 for x in select * from stock where h=w and waiting>0 order by item loop
   n:=least(room(w),x.waiting);
   exit when n<=0;
   update stock set qty=qty+n,waiting=waiting-n where h=w and item=x.item;
 end loop;
end$$;
create function deliver(t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare x record;n int;bonus record;extra int;
begin
 for x in select * from trips where due<=t order by due,id for update loop
  n:=least(room(x.h),x.amount);
  insert into stock(h,item,qty,waiting) values(x.h,x.item,n,x.amount-n)
    on conflict(h,item) do update set qty=stock.qty+n,waiting=stock.waiting+excluded.waiting;
  insert into notices(h,body) select x.h,label||' · +'||n||' · aguardando espaço '||(x.amount-n) from catalog where id=x.item;
  -- Nenhuma origem implícita. A direção pode vincular um material exclusivo
  -- a uma rota existente do próprio povo, em unidades por carroça.
  for bonus in select c.id,c.label,(r.exclusive_sources->c.id->>'units')::int units
    from rules r cross join catalog c join homes z on z.people=c.people
    where z.id=x.h and c.kind='material' and r.exclusive_sources->c.id->>'route'=x.item loop
    if bonus.units>0 then
      extra:=x.carts*bonus.units;
      n:=least(room(x.h),extra);
      insert into stock(h,item,qty,waiting) values(x.h,bonus.id,n,extra-n)
        on conflict(h,item) do update set qty=stock.qty+n,waiting=stock.waiting+excluded.waiting;
      insert into notices(h,body) values(x.h,bonus.label||' · +'||n||' · aguardando espaço '||(extra-n));
    end if;
  end loop;
  delete from trips where id=x.id;
 end loop;
end$$;
create function send_cart(w bigint,k text,n int,boost text) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare a catalog;rate int:=0;
begin
 select * into strict a from catalog where id=k and minutes>0;
 if n is null or n<1 or n>(select carts[depot] from homes cross join rules where id=w)-coalesce((select sum(carts) from trips where h=w),0) then raise exception 'Carroças indisponíveis';end if;
 if boost is not null then
   select value into strict rate from catalog where id=boost and id in ('wind','breath');
   perform put(w,boost,-1);
 end if;
 insert into trips(h,item,carts,amount,due) values(w,k,n,n*a.yield,clock_timestamp()+a.minutes*(100-rate)*interval '0.6 seconds');
end$$;
create function produce(w bigint,k text,undo boolean) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare a catalog;x record;
begin
 select * into strict a from catalog where id=k and recipe is not null and (people is null or people=(select homes.people from homes where id=w) or undo);
 if undo then perform put(w,k,-1);end if;
 for x in select * from jsonb_each_text(a.recipe) loop
  if not undo then perform put(w,x.key,-x.value::int);
  elsif a.kind='gear' and (select minutes is not null from catalog where id=x.key) then
   perform put(w,x.key,floor(x.value::int*(select recycle from rules))::int);
  end if;
 end loop;
 if not undo then perform put(w,k,1);
 elsif a.kind<>'gear' then raise exception 'Não desmontável';end if;
end$$;
create function place(w bigint,k text,pos text) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare a catalog;me homes;
begin
 select * into strict me from homes where id=w;
 delete from places where h=w and slot=pos;
 if k is null then return;end if;
 select * into strict a from catalog where id=k and (people is null or people=me.people);
 if a.kind='counter' then
   if pos not in ('natural','choice') or (select weakness->>me.style from rules) is null
     or (pos='natural')<>(a.effect=(select weakness->>me.style from rules))
     or exists(select from places join catalog on item=id where h=w and effect=a.effect)
     then raise exception 'Contrapeso incompatível ou matriz pendente';end if;
 elsif a.kind='decor' then
   if pos !~ '^d[1-9][0-9]?$' or substr(pos,2)::int>(select slots[me.home] from rules) then raise exception 'Espaço inválido';end if;
 elsif a.kind='aspect' then
   if pos<>'aspect' then raise exception 'Espaço inválido';end if;
 elsif a.kind<>'gear' or pos is distinct from a.slot then raise exception 'Espaço inválido';end if;
 if free_qty(w,k)<1 then raise exception 'Item indisponível';end if;
 insert into places values(w,pos,k);
end$$;
create function sell(w bigint,k text,n int,p int) returns void language plpgsql set search_path=wealth,pg_temp as $$
begin
 if n<1 or p<1 or not exists(select from catalog where id=k and tradable)
 or free_qty(w,k)<n or (select count(*) from orders where h=w and qty>0 and expires>now())>=(select listings[depot] from homes cross join rules where id=w) then raise exception 'Anúncio inválido';end if;
 insert into orders(h,item,qty,price) values(w,k,n,p);
end$$;
create function buy(w bigint,listing_id bigint,n int) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare o orders;cost numeric;fee numeric;
begin
 select * into strict o from orders where id=listing_id and expires>now() and qty>=n and h<>w for update;
 if n<=0 or not exists(select from homes a join homes b on b.era=a.era where a.id=w and b.id=o.h and a.owner_id is distinct from b.owner_id) then raise exception 'Compra inválida';end if;
 cost:=o.price::numeric*n;fee:=round(cost*(select tax from rules),2);
 update orders set qty=qty-n where id=o.id;
 perform put(o.h,o.item,-n);perform put(w,o.item,n);
 update homes set gold=gold-cost where id=w;
 update homes set gold=gold+cost-fee where id=o.h;
 insert into trades(listing,buyer,seller,item,qty,total,tax) values(o.id,w,o.h,o.item,n,cost,fee);
 perform flush(o.h);
end$$;
do $$declare x text;begin
 for x in select tablename from pg_tables where schemaname='wealth' loop execute format('alter table wealth.%I enable row level security',x);end loop;
end$$;
revoke all on all functions in schema wealth from public,anon,authenticated;
commit;
