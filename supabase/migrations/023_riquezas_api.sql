begin;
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
commit;
