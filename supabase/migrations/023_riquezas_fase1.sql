begin;
set local lock_timeout='3s';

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


set local search_path=wealth,pg_catalog;
create table public.wealth_signal(id bigint generated always as identity primary key,recipient uuid,at timestamptz default now());
alter table public.wealth_signal enable row level security;
revoke all on public.wealth_signal from public,anon,authenticated;
grant select on public.wealth_signal to authenticated;
create policy signal_only on public.wealth_signal for select to authenticated using
 ((recipient is null or recipient=(select auth.uid())) and (select public.pin_ready()));
do $$begin
 if exists(select from pg_publication where pubname='supabase_realtime' and not puballtables)
 then alter publication supabase_realtime add table public.wealth_signal;end if;
end$$;
create table ravens(id bigint generated always as identity primary key,h bigint references homes,target bigint references homes,
 bird int check(bird between 1 and 3),arrival timestamptz,ready timestamptz,report jsonb);
create index on ravens(arrival) where report is null;
create table battles(id bigint generated always as identity primary key,h bigint,target bigint,at timestamptz,win boolean,sealed boolean,result jsonb);
create function exposed(w bigint) returns table(k text,n int) language sql stable set search_path=wealth,pg_temp as $$
 select item,qty-qty*(case when 4=any(armed) then guard[1+forts[4]] else 0 end)/100
 from stock join catalog on item=catalog.id join homes on h=homes.id cross join rules
 where h=w and kind='material' and qty>0
$$;
create function protection(w bigint) returns timestamptz language sql stable set search_path=wealth,pg_temp as $$
 select greatest(shield,case when c.id is not null then aeterna_private.safe_until(c) end,
 (select max(protected_until) from aeterna_private.conflicts where target=code))
 from homes left join public.chronicles c on c.owner_id=homes.owner_id and c.chronicle_code=code where homes.id=w
$$;
create function resolve(t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare x ravens;b homes;
begin
 for x in select * from ravens where arrival<=t and report is null order by arrival,id for update loop
   perform deliver(x.arrival);
   select * into strict b from homes where id=x.target;
   update ravens set report=case when b.cloak>x.arrival then '{"oculto":true}'::jsonb else jsonb_build_object(
    'exposto',(select jsonb_object_agg(k,n) from exposed(b.id) where n>0),
    'equipado',(select jsonb_object_agg(slot,item) from places where h=b.id and slot!~'^d[0-9]'),
    'defesas',(select jsonb_object_agg(i,b.forts[i]) from unnest(b.armed) i),
    'escudo',protection(b.id),'égide',case when b.charges>0 then b.aegis end) end where id=x.id;
 end loop;
 perform deliver(t);
end$$;
create function scout(a homes,b homes,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare j int;
begin
 if exists(select from ravens where h=a.id and arrival>t) then raise exception 'Corvo em viagem';end if;
 select i into j from generate_series(1,3) i where not exists(select from ravens where h=a.id and bird=i and ready>t) limit 1;
 if j is null then raise exception 'Corvos em recarga';end if;
 insert into ravens(h,target,bird,arrival,ready) values(a.id,b.id,j,t+interval '10 seconds',t+interval '1210 seconds');
 update homes set alert=t where id=b.id and owner_id is not null and (alert is null or alert<=t-interval '5 min');
 if found then
   insert into public.wealth_signal(recipient,at) values(b.owner_id,t);
 end if;
end$$;
create function activate(a homes,k text,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare v int;
begin
 select value into strict v from catalog where id=k and kind='use';
 if k='seal' then
   if a.seal or free_qty(a.id,k)<1 then raise exception 'Selo indisponível';end if;
   update homes set seal=true,aegis=null,charges=0 where id=a.id;
   return;
 end if;
 perform put(a.id,k,-1);
 if k in ('small','large') then update homes set shield=greatest(shield,t+make_interval(hours=>v)) where id=a.id;
 elsif k='cloak' then update homes set cloak=t+make_interval(hours=>v) where id=a.id;
 elsif k='aegis' then
   if a.seal and not (select cancel_seal from rules) then raise exception 'Selo ativo';end if;
   update homes set aegis=t+make_interval(hours=>v),charges=6,seal=false where id=a.id;
 else raise exception 'Escolha o acelerador na rota';end if;
end$$;
create function score(a homes,b homes,offense boolean) returns numeric language plpgsql set search_path=wealth,pg_temp as $$
declare gear jsonb; bonus numeric;counter numeric;def numeric;r rules;years int;
begin
 select * into r from rules;
 if a.owner_id is null then select x.gear,x.day into gear,years from aeterna_private.autonomous_agents x where x.code=a.code and active;
 else select c.dados_json,c.years into gear,years from public.chronicles c where c.owner_id=a.owner_id;end if;
 if gear is null then raise exception 'Ausente';end if;
 select coalesce(sum(value),0) into bonus from places join catalog on item=id where h=a.id and kind='gear'
   and places.slot is not null and effect in (case when offense then 'attack' else 'defense' end,case when offense then 'speed' else 'focus' end);
 select coalesce(max(value),0) into counter from places join catalog on item=id where h=b.id and kind='counter' and effect=a.style;
 select coalesce(sum(a.forts[i]*r.fort),0) into def from unnest(a.armed) i where i<>4;
 return least(years,18)+bonus+case when offense then 0 else def end+
  aeterna_private.rune_bonus(gear,case when offense then 'Fúria' else 'Guardião' end)*3+
  (case when r.weakness->>b.style=a.style then r.skill else r.skill/2 end)*(1-counter/100.0);
end$$;
create function invade(a homes,b homes,t timestamptz) returns jsonb language plpgsql set search_path=wealth,pg_temp as $$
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
   take:=least(lost,room(a.id));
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
end$$;
create table messages(id bigint generated always as identity primary key,h bigint references homes,body text not null check(length(body) between 1 and 250),at timestamptz,hidden boolean default false);
create table reports(msg bigint references messages on delete cascade,h bigint,primary key(msg,h));
create table muted(h bigint,other bigint,primary key(h,other));
create table bans(h bigint primary key,until_at timestamptz);
create function speak(a homes,act text,msg bigint,body_text text,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare author bigint;
begin
 if act='say' then
  if a.owner_id is null or exists(select from bans where h=a.id and until_at>t)
    or exists(select from messages where h=a.id and at>t-interval '5 seconds') then raise exception 'Aguarde para enviar';end if;
  if length(trim(body_text)) not between 1 and 250 or body_text~*'([[:cntrl:]]|[/@]|[[:alnum:]]+[.。][[:alnum:]]|www|https?:|data:|[0-9]{7})'
  or regexp_replace(lower(body_text),'[[:space:]]','','g')~'([[:alnum:]]+[.。][[:alnum:]]|[0-9]{7})'
  or exists(select from rules,unnest(words) v where strpos(regexp_replace(lower(body_text),'[^[:alnum:]]','','g'),lower(v))>0) then raise exception 'Mensagem não permitida';end if;
  insert into messages(h,body,at) values(a.id,trim(body_text),t);
 else
  select m.h into strict author from messages m join homes z on m.h=z.id where m.id=msg and z.era=a.era;
  if act='report' then insert into reports values(msg,a.id) on conflict do nothing;return;
  elsif act='mute' then insert into muted values(a.id,author) on conflict do nothing;return;
  elsif public.asc_admin() is true then
   if act='hide' then update messages set hidden=true where id=msg;
   elsif act='ban' then insert into bans values(author,t+interval '24 hours') on conflict(h) do update set until_at=excluded.until_at;end if;
  else raise insufficient_privilege;end if;
 end if;
 insert into public.wealth_signal(at) values(t);
end$$;
do $$declare x text;begin
 for x in select tablename from pg_tables where schemaname='wealth' loop execute format('alter table wealth.%I enable row level security',x);end loop;
end$$;
revoke all on all functions in schema wealth from public,anon,authenticated;


set local search_path=wealth,pg_catalog;
-- Uma operação econômica curta de cada vez, inclusive entre compradores diferentes.
create function sync_homes(e int) returns void language plpgsql set search_path=wealth,pg_temp as $$
begin
 insert into homes(era,code,owner_id,people,style,nickname)
 select e,chronicle_code,owner_id,creature_id,style,player_name from public.chronicles where owner_id is not null
 on conflict do nothing;
 insert into homes(era,code,people,style,nickname)
 select e,code,persona,style,name from aeterna_private.autonomous_agents where active on conflict do nothing;
end$$;
create function upkeep() returns void language plpgsql set search_path=wealth,pg_temp as $$
declare e int;a homes;k text;
begin
 if (select mode from aeterna_private.vigil for share)<>'live' or not (select enabled from rules) then return;end if;
 select current_era into e from aeterna_private.world for share;
 if not pg_try_advisory_xact_lock(201955) then return;end if;
 perform resolve(clock_timestamp());
 delete from messages where at<now()-interval '7 days';
 delete from public.wealth_signal where at<now()-interval '1 day';
 delete from notices where at<now()-interval '7 days';
 delete from ravens where ready<now()-interval '7 days';
 if (select bots from rules) then
  perform sync_homes(e);
  for a in select h.* from homes h join aeterna_private.autonomous_agents x on x.code=h.code and x.active where h.era=e and h.owner_id is null loop
    if room(a.id)>0 and not exists(select from trips where h=a.id) then
     select id into k from catalog where minutes>0 order by random() limit 1;
     perform send_cart(a.id,k,4,null);
    end if;
    if (select market from rules) and not exists(select from orders where h=a.id and qty>0 and expires>now()) then
     select item into k from stock where h=a.id and qty>0 order by qty desc limit 1;
     if found then perform sell(a.id,k,free_qty(a.id,k),(select bot_price from rules));end if;
    end if;
  end loop;
 end if;
exception when others then raise warning 'Riquezas: %',sqlstate;
end$$;
-- Aproveitar a agenda de cinco minutos sem mudar o intervalo nem a ativação.
do $$declare j bigint;
begin
 select jobid into j from cron.job where jobname='aeterna-world' and trim(command)='select aeterna_private.roll_world()';
 if found then perform cron.alter_job(j,command:='select aeterna_private.roll_world(); select wealth.upkeep()');end if;
end$$;
create function public.riches(req jsonb) returns jsonb language plpgsql security definer set search_path=wealth,pg_temp as $$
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
   perform put(a.id,'rock',-r.home_cost[a.home+1]);update homes set home=home+1 where id=a.id;
 elsif act in ('craft','recycle') then perform produce(a.id,k,act='recycle');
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
   select c.price into strict price from catalog c where id=k and c.price>0;
   update homes set gold=gold-price where id=a.id;
   perform put(a.id,k,case when k='seal' then (select value from catalog where id=k) else 1 end);
 elsif act='use' and r.war then perform activate(a,k,t);
 elsif act='sell' and r.market then perform sell(a.id,k,n,(req->>'price')::int);
 elsif act='cancel' then update orders set qty=0 where id=i and h=a.id;
 elsif act='buy' and r.market then perform buy(a.id,i,n);
 elsif act in ('scout','invade') and r.war and cal.day between 6 and 59 then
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
 return jsonb_build_object('me',to_jsonb(a)-'owner_id','day',cal.day,'room',room(a.id),'result',reply,
 'rules',case when req->>'init'='yes' then to_jsonb(r)-'words' end,
 'catalog',case when req->>'init'='yes' then (select jsonb_object_agg(c.id,to_jsonb(c)) from catalog c) end,
 'stock',(select jsonb_object_agg(item,jsonb_build_array(qty,waiting,free_qty(h,item))) from stock where h=a.id),
 'places',(select jsonb_object_agg(slot,item) from places where h=a.id),
 'trips',(select jsonb_agg(x) from trips x where h=a.id),
 'notices',(select jsonb_agg(u) from (select at,body from notices where h=a.id order by id desc limit 6) u),
 'people',case when view_name='map' then (select jsonb_agg(jsonb_build_object('id',id,'name',nickname,'people',people,'home',home,'depot',depot,'armed',armed,'aura',aegis>t and charges>0,
 'places',(select jsonb_object_agg(slot,item) from places where h=z.id and (slot~'^d[0-9]' or slot='aspect' or slot in ('attack','defense','speed','focus'))))) from homes z where era=a.era) end,
 'birds',case when view_name='map' then (select jsonb_agg(u) from (select target,bird,arrival,ready,report from ravens where h=a.id order by id desc limit 10) u) end,
 'orders',case when view_name='market' and r.market then (select jsonb_agg(o order by o.id) from orders o join homes z on o.h=z.id where z.era=a.era and o.expires>t and o.qty>0) end,
 'admin',admin_ok,'muted',(select jsonb_agg(other) from muted where h=a.id),
 'messages',case when view_name='chat' and r.chat and cal.day>5 then (select jsonb_agg(u order by u.id) from
   (select m.id,z.nickname,m.body,m.at,case when admin_ok then (select count(*) from reports where msg=m.id) end flags
   from messages m join homes z on m.h=z.id where z.era=a.era and m.at>=t-interval '7 days' and not m.hidden
   and not exists(select from muted where h=a.id and other=m.h) order by m.id desc limit 50) u) end);
end$$;
revoke all on all functions in schema wealth from public,anon,authenticated;
revoke all on function public.riches(jsonb) from public,anon;
grant execute on function public.riches(jsonb) to authenticated;
-- Sinalização no relógio já existente. Sem varredura ou temporizador novo.
do $flags$
declare s text:=pg_get_functiondef('public.world_clock()'::regprocedure);
begin
 if strpos(s,'''vigil'',to_jsonb(v)')=0 then raise exception 'Relógio incompatível';end if;
 execute replace(s,'''vigil'',to_jsonb(v)',$fragment$
   'wealth',(select jsonb_build_object('war',enabled and war,'chat',enabled and chat) from wealth.rules),
   'vigil',to_jsonb(v)$fragment$);
end $flags$;
notify pgrst,'reload schema';

update wealth.rules set enabled=true,market=false,war=false,shop=false,chat=false,bots=false;
commit;
