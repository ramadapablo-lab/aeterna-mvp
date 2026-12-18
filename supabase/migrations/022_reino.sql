begin;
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
commit;
