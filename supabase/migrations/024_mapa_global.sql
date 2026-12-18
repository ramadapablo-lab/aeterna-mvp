begin;
set local lock_timeout='3s';
alter table wealth.rules add column scouting boolean not null default true;
alter table wealth.ravens add column snapshot jsonb;
alter table public.wealth_signal add column scout_name text;

create function wealth.map_profile(z wealth.homes,a wealth.homes,d int) returns jsonb
language sql stable set search_path=wealth,pg_temp as $$
 select jsonb_build_object('id',z.id,'code',z.code,'name',coalesce(c.player_name,bot.name,z.nickname),'people',coalesce(c.creature_id,bot.persona,z.people),
 'style',coalesce(c.style,bot.style,z.style),'power',coalesce((select power from public.world_profiles() where code=z.code),(select (j->>'power')::int from aeterna_private.agent_profiles() j where j->>'code'=z.code),0),
 'phase',case when c.is_divo then 'Divo' when c.is_eternal then 'Etéreo' when d<=5 then 'Infância' when d<=20 then 'Juventude' when d<=44 then 'Maioridade' when d<=59 then 'Limiar' else 'Arrebatamento' end,
 'titles',coalesce(c.dados_json->'unlockedTitles','[]'::jsonb),'alliance',exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=z.code and p.era=z.era),
 'relation',case when z.id=a.id then 'self' when d<=5 then 'protected' when exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=z.code and p.era=z.era) then 'ally' when exists(select from aeterna_private.conflicts f where f.era=z.era and ((f.actor=a.code and f.target=z.code) or (f.actor=z.code and f.target=a.code))) then 'rival' else 'neutral' end)
 from (select 1) seed left join public.chronicles c on c.owner_id=z.owner_id and c.chronicle_code=z.code
 left join aeterna_private.autonomous_agents bot on bot.code=z.code and bot.active
$$;
create or replace function wealth.scout(a wealth.homes,b wealth.homes,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare snap jsonb; d int;
begin
 if exists(select from ravens where h=a.id and ready>t) then raise exception 'Corvo em recarga';end if;
 select day into d from aeterna_private.calendar_at(t);
 select map_profile(b,a,d)||jsonb_build_object('at',t,'home',b.home,'armazem',b.depot,'places',coalesce((select jsonb_object_agg(slot,item) from places where h=b.id),'{}'),
 'resources',coalesce((select jsonb_object_agg(item,qty) from stock where h=b.id),'{}'),
 'forts',to_jsonb(b.forts),'armed',to_jsonb(b.armed),'escudo',protection(b.id),'egide',case when b.charges>0 then b.aegis end,
 'years',coalesce(c.years,(j->>'years')::int),'level',coalesce(c.level,greatest(1,(j->>'years')::int+(j->>'steps')::int/1231)),
 'steps',coalesce(c.steps,(j->>'steps')::int),'runes',coalesce(c.dados_json->'equippedRunes',j->'runes'),'attributes',coalesce(c.dados_json->'attributes','{}'))
 into snap from (select 1) seed left join public.chronicles c on c.owner_id=b.owner_id and c.chronicle_code=b.code
 left join lateral (select x j from aeterna_private.agent_profiles() x where x->>'code'=b.code) bot on true;
 insert into ravens(h,target,bird,arrival,ready,snapshot) values(a.id,b.id,1,t+interval '10 seconds',t+interval '10 minutes',snap);
 if b.owner_id is not null then
   insert into public.wealth_signal(recipient,at,scout_name) values(b.owner_id,t,coalesce((select player_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code),a.nickname));
 end if;
end$$;
create or replace function wealth.resolve(t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare x ravens;b homes;
begin
 for x in select * from ravens where arrival<=t and report is null order by arrival,id for update loop
   perform deliver(x.arrival);
   select * into strict b from homes where id=x.target;
   update ravens set report=case when x.snapshot is not null then x.snapshot when b.cloak>x.arrival then '{"oculto":true}'::jsonb else jsonb_build_object(
    'exposto',(select jsonb_object_agg(k,n) from exposed(b.id) where n>0),
    'equipado',(select jsonb_object_agg(slot,item) from places where h=b.id and slot!~'^d[0-9]'),
    'defesas',(select jsonb_object_agg(i,b.forts[i]) from unnest(b.armed) i),
    'escudo',protection(b.id),'égide',case when b.charges>0 then b.aegis end) end where id=x.id;
 end loop;
 perform deliver(t);
end$$;
create or replace function public.riches(req jsonb) returns jsonb language plpgsql security definer set search_path=wealth,pg_temp as $$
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
 elsif ((act='scout' and r.scouting) or (act='invade' and r.war)) and cal.day between 6 and 59 then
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
 'people',case when view_name='map' then (select jsonb_agg(wealth.map_profile(z,a,cal.day)) from homes z where z.era=a.era and (exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code) or exists(select from aeterna_private.autonomous_agents bot where bot.code=z.code and bot.active))) end,
 'birds',case when view_name='map' then (select jsonb_agg(u) from (select id,target,bird,arrival,ready,report from ravens where h=a.id order by id desc limit 10) u) end,
 'orders',case when view_name='market' and r.market then (select jsonb_agg(o order by o.id) from orders o join homes z on o.h=z.id where z.era=a.era and o.expires>t and o.qty>0) end,
 'admin',admin_ok,'muted',(select jsonb_agg(other) from muted where h=a.id),
 'messages',case when view_name='chat' and r.chat and cal.day>5 then (select jsonb_agg(u order by u.id) from
   (select m.id,z.nickname,m.body,m.at,case when admin_ok then (select count(*) from reports where msg=m.id) end flags
   from messages m join homes z on m.h=z.id where z.era=a.era and m.at>=t-interval '7 days' and not m.hidden
   and not exists(select from muted where h=a.id and other=m.h) order by m.id desc limit 50) u) end);
end$$;

revoke all on function wealth.map_profile(wealth.homes,wealth.homes,int) from public,anon,authenticated;
revoke all on function public.riches(jsonb) from public,anon;
grant execute on function public.riches(jsonb) to authenticated;
do $flags$
declare s text:=pg_get_functiondef('public.world_clock()'::regprocedure);
begin
 if strpos(s,'''war'',enabled and war')=0 then raise exception 'Relógio incompatível';end if;
 execute replace(s,'''war'',enabled and war','''scouting'',enabled and scouting,''war'',enabled and war');
end $flags$;
notify pgrst,'reload schema';
commit;
