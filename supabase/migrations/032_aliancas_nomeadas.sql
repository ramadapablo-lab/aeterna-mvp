-- 2026.19.12.02: grupo único por crônica/Era, vínculos de combate preservados.
begin;
set local lock_timeout='5s';
create table aeterna_private.named_alliances (
  id uuid primary key default gen_random_uuid(),
  era integer not null,
  name text not null check (char_length(name) between 1 and 40),
  leader_code text not null,
  unique(id,era)
);
create table aeterna_private.named_alliance_members (
  alliance_id uuid not null, era integer not null, code text not null,
  primary key(era,code),
  foreign key(alliance_id,era) references aeterna_private.named_alliances(id,era) on delete cascade
);
create index named_alliance_members_group on aeterna_private.named_alliance_members(alliance_id);
create table aeterna_private.named_alliance_invites (
  alliance_id uuid not null, era integer not null, target_code text not null,
  primary key(alliance_id,target_code),
  foreign key(alliance_id,era) references aeterna_private.named_alliances(id,era) on delete cascade
);
create index named_alliance_invites_target on aeterna_private.named_alliance_invites(era,target_code);
revoke all on aeterna_private.named_alliances,aeterna_private.named_alliance_members,aeterna_private.named_alliance_invites from public,anon,authenticated;

-- Dados de chat expostos somente para leitura com RLS individual, inclusive Realtime.
create table public.named_alliance_chat (
  id bigint generated always as identity primary key,
  alliance_id uuid not null references aeterna_private.named_alliances(id) on delete cascade,
  sender_code text not null, sender_name text not null,
  body text not null check (char_length(body) between 1 and 300),
  created_at timestamptz not null default now()
);
create index named_alliance_chat_latest on public.named_alliance_chat(alliance_id,id desc);
create index named_alliance_chat_sender on public.named_alliance_chat(alliance_id,sender_code,created_at desc);
alter table public.named_alliance_chat enable row level security;
revoke all on public.named_alliance_chat from public,anon,authenticated;
grant select on public.named_alliance_chat to authenticated;

create function public.named_alliance_chat_access(group_id uuid)
returns boolean language sql stable security definer set search_path='' as $fn$
  select coalesce(public.pin_ready(),false) and exists(
    select 1 from aeterna_private.named_alliance_members m
    join public.chronicles c on c.chronicle_code=m.code
    cross join aeterna_private.calendar_at(now()) cal
    where m.alliance_id=group_id and m.era=cal.era and cal.day between 6 and 60
      and m.era=(select current_era from aeterna_private.world)
      and c.owner_id=auth.uid() and not c.is_eternal and not c.is_divo
  )
$fn$;
revoke all on function public.named_alliance_chat_access(uuid) from public,anon,authenticated;
grant execute on function public.named_alliance_chat_access(uuid) to authenticated;
create policy named_alliance_chat_read on public.named_alliance_chat for select to authenticated
 using (public.named_alliance_chat_access(alliance_id));
do $fn$
begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime' and not puballtables)
    and not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='named_alliance_chat')
 then execute 'alter publication supabase_realtime add table public.named_alliance_chat'; end if;
end $fn$;

-- Migra apenas o vínculo de teste confirmado; não muda a proteção de combate.
-- Falha fechada se novos vínculos aparecerem antes da publicação.
do $fn$
declare e int; a text; b text; n text; gid uuid; total int;
begin
 select current_era into e from aeterna_private.world;
 perform pg_advisory_xact_lock(7283103);
 select count(*) into total from aeterna_private.partners where era=e;
 if total=0 then return; end if;
 if total<>2 then raise exception 'ALLIANCE_MIGRATION_REVIEW'; end if;
 select p.actor,p.target,c.player_name into a,b,n
 from aeterna_private.partners p join public.chronicles c on c.chronicle_code=p.actor
 join public.chronicles d on d.chronicle_code=p.target
 where p.era=e and c.owner_id is not null and d.owner_id is not null
 and not c.is_eternal and not d.is_eternal and not c.is_divo and not d.is_divo
 and exists(select 1 from aeterna_private.partners q where q.era=e and q.actor=p.target and q.target=p.actor)
 order by c.created_at,p.actor limit 1;
 if not found then raise exception 'ALLIANCE_MIGRATION_REVIEW'; end if;
 insert into aeterna_private.named_alliances(era,name,leader_code)
 values(e,left('Aliança de '||coalesce(n,a),40),a) returning id into gid;
 insert into aeterna_private.named_alliance_members values(gid,e,a),(gid,e,b);
end $fn$;

-- Versões antigas não podem modificar os vínculos à margem do grupo.
create or replace function public.realm_partner(my_code text,other_code text,enabled boolean)
returns void language plpgsql security definer set search_path='' as $fn$
begin
 raise exception 'UPDATE_REQUIRED';
end $fn$;

-- Uma única RPC. Operações de escrita serializadas com os vínculos de combate.
create function public.named_alliance_room(req jsonb)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare
 cal record; me public.chronicles; g aeterna_private.named_alliances;
 op text:=coalesce(req->>'op','read'); target_player text; title text; msg text; gid uuid;
begin
 if public.pin_ready() is not true or auth.uid() is null then raise insufficient_privilege; end if;
 if op<>'read' then
   perform aeterna_private.gate('partner');
   perform aeterna_private.roll_world();
   perform 1 from aeterna_private.world for share;
   perform pg_advisory_xact_lock(7283103);
 end if;
 select * into me from public.chronicles where owner_id=auth.uid() and not is_eternal and not is_divo;
 select * into cal from aeterna_private.calendar_at(now());
 if me.chronicle_code is null or cal.day not between 6 and 60 or cal.era is distinct from (select current_era from aeterna_private.world) then
   if op='read' then return jsonb_build_object('eligible',false); end if;
   raise insufficient_privilege;
 end if;
 select a.* into g from aeterna_private.named_alliance_members m join aeterna_private.named_alliances a on a.id=m.alliance_id where m.era=cal.era and m.code=me.chronicle_code;
 target_player:=req->>'target';
 if op='create' then
   if g.id is not null then raise exception 'ALREADY_MEMBER'; end if;
   title:=btrim(coalesce(req->>'name',''));
   if char_length(title) not between 1 and 40 or title ~ '[[:cntrl:]]' then raise exception 'INVALID_NAME'; end if;
   insert into aeterna_private.named_alliances(era,name,leader_code) values(cal.era,title,me.chronicle_code) returning * into g;
   insert into aeterna_private.named_alliance_members values(g.id,cal.era,me.chronicle_code);
   delete from aeterna_private.named_alliance_invites where era=cal.era and target_code=me.chronicle_code;
 elsif op='rename' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   title:=btrim(coalesce(req->>'name',''));
   if char_length(title) not between 1 and 40 or title ~ '[[:cntrl:]]' then raise exception 'INVALID_NAME'; end if;
   update aeterna_private.named_alliances set name=title where id=g.id returning * into g;
 elsif op='invite' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   if target_player is null or target_player=me.chronicle_code or not exists(select 1 from public.chronicles where chronicle_code=target_player and owner_id is not null and not is_eternal and not is_divo) then raise insufficient_privilege; end if;
   if exists(select 1 from aeterna_private.named_alliance_members where era=cal.era and code=target_player) then raise exception 'ALREADY_MEMBER'; end if;
   if exists(select 1 from aeterna_private.named_alliance_invites where alliance_id=g.id and target_code=target_player) then null;
   elsif (select count(*) from aeterna_private.named_alliance_members where alliance_id=g.id)+(select count(*) from aeterna_private.named_alliance_invites where alliance_id=g.id)>=4 then raise exception 'TEAM_FULL';
   else insert into aeterna_private.named_alliance_invites values(g.id,cal.era,target_player);
   end if;
 elsif op='cancel' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   delete from aeterna_private.named_alliance_invites where alliance_id=g.id and target_code=target_player;
 elsif op in ('accept','decline') then
   gid:=(req->>'alliance_id')::uuid;
   if not exists(select 1 from aeterna_private.named_alliance_invites where alliance_id=gid and era=cal.era and target_code=me.chronicle_code) then raise insufficient_privilege; end if;
   if op='accept' then
     if g.id is not null then raise exception 'ALREADY_MEMBER'; end if;
     if (select count(*) from aeterna_private.named_alliance_members where alliance_id=gid)>=4 then raise exception 'TEAM_FULL'; end if;
     insert into aeterna_private.partners(era,actor,target)
       select cal.era,me.chronicle_code,m.code from aeterna_private.named_alliance_members m where m.alliance_id=gid
       union all select cal.era,m.code,me.chronicle_code from aeterna_private.named_alliance_members m where m.alliance_id=gid
       on conflict do nothing;
     insert into aeterna_private.named_alliance_members values(gid,cal.era,me.chronicle_code);
     delete from aeterna_private.named_alliance_invites where era=cal.era and target_code=me.chronicle_code;
     select * into g from aeterna_private.named_alliances where id=gid;
   else delete from aeterna_private.named_alliance_invites where alliance_id=gid and target_code=me.chronicle_code;
   end if;
 elsif op in ('leave','remove') then
   if g.id is null then raise insufficient_privilege; end if;
   if op='remove' and g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   if op='leave' then target_player:=me.chronicle_code; end if;
   if target_player is null or target_player=g.leader_code or not exists(select 1 from aeterna_private.named_alliance_members where alliance_id=g.id and code=target_player) then raise insufficient_privilege; end if;
   delete from aeterna_private.partners p where p.era=cal.era and ((p.actor=target_player and p.target in (select code from aeterna_private.named_alliance_members where alliance_id=g.id)) or (p.target=target_player and p.actor in (select code from aeterna_private.named_alliance_members where alliance_id=g.id)));
   delete from aeterna_private.named_alliance_members where alliance_id=g.id and code=target_player;
   if op='leave' then g:=null; end if;
 elsif op='dissolve' then
   if g.id is null or g.leader_code<>me.chronicle_code then raise insufficient_privilege; end if;
   delete from aeterna_private.partners p where p.era=cal.era and p.actor in (select code from aeterna_private.named_alliance_members where alliance_id=g.id) and p.target in (select code from aeterna_private.named_alliance_members where alliance_id=g.id);
   delete from aeterna_private.named_alliances where id=g.id;
   g:=null;
 elsif op='send' then
   if g.id is null then raise insufficient_privilege; end if;
   msg:=btrim(coalesce(req->>'body',''));
   if char_length(msg) not between 1 and 300 then raise exception 'INVALID_MESSAGE'; end if;
   if exists(select 1 from public.named_alliance_chat where alliance_id=g.id and sender_code=me.chronicle_code and created_at>now()-interval '3 seconds') then raise exception 'CHAT_RATE_LIMIT'; end if;
   insert into public.named_alliance_chat(alliance_id,sender_code,sender_name,body) values(g.id,me.chronicle_code,coalesce(me.player_name,me.chronicle_code),msg);
   delete from public.named_alliance_chat where alliance_id=g.id and id in (select id from public.named_alliance_chat where alliance_id=g.id order by id desc offset 100);
 elsif op<>'read' then raise exception 'INVALID_ACTION';
 end if;
 return jsonb_build_object('eligible',true,'me',me.chronicle_code,
  'group',case when g.id is not null then jsonb_build_object('id',g.id,'name',g.name,'leader',g.leader_code,
  'members',coalesce((select jsonb_agg(jsonb_build_object('code',m.code,'name',c.player_name) order by (m.code=g.leader_code) desc,m.code) from aeterna_private.named_alliance_members m join public.chronicles c on c.chronicle_code=m.code where m.alliance_id=g.id),'[]'::jsonb),
  'pending',case when g.leader_code=me.chronicle_code then coalesce((select jsonb_agg(jsonb_build_object('code',i.target_code,'name',c.player_name)) from aeterna_private.named_alliance_invites i join public.chronicles c on c.chronicle_code=i.target_code where i.alliance_id=g.id),'[]'::jsonb) else '[]'::jsonb end,
  'messages',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'sender',x.sender_name,'body',x.body,'created_at',x.created_at) order by x.id) from (select * from public.named_alliance_chat where alliance_id=g.id order by id desc limit 100) x),'[]'::jsonb)
  ) else null end,
  'invites',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'name',a.name,'leader',c.player_name)) from aeterna_private.named_alliance_invites i join aeterna_private.named_alliances a on a.id=i.alliance_id join public.chronicles c on c.chronicle_code=a.leader_code where i.era=cal.era and i.target_code=me.chronicle_code),'[]'::jsonb));
end $fn$;
revoke all on function public.named_alliance_room(jsonb) from public,anon,authenticated;
grant execute on function public.named_alliance_room(jsonb) to authenticated;
CREATE OR REPLACE FUNCTION public.conflict_book()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.chronicles; cal record;
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  select * into a from public.chronicles where owner_id=auth.uid();
  select * into cal from aeterna_private.calendar_at(now());
  return (with mine as (select *,actor=a.chronicle_code as sent from aeterna_private.conflicts
      where actor=a.chronicle_code or target=a.chronicle_code)
    select jsonb_build_object(
      'last_defense',(select jsonb_build_object('before',previous_target_version,'after',resolved,'steps',a.steps,'defenses',a.defenses_won)
          from mine where not sent and resolved=a.last_seen limit 1),
      'ready',exists(select from aeterna_private.partners p join aeterna_private.partners q
        on p.actor=q.target and p.target=q.actor and p.era=q.era
        join public.chronicles c on c.chronicle_code=p.target
        join aeterna_private.unlocked u on c.owner_id=u.owner_id
        where p.actor=a.chronicle_code and p.era=cal.era and u.game_seen_at>now()-interval '5 minutes'),
      'sent',count(*) filter(where sent),'wins',a.raids_won,'received',count(*) filter(where not sent),
      'gain',coalesce(sum(greatest(0,case when sent then amount else -amount end)),0),
      'loss',coalesce(sum(greatest(0,case when sent then -amount else amount end)),0),
      'legacy',exists(select from aeterna_private.presence_rules where code=a.chronicle_code and legacy_until>now()),
      'attacked',array_agg(case when sent then target else actor end) filter(where day=cal.day),
      'shield',max(protected_until) filter(where not sent),'safe',aeterna_private.safe_until(a),
      'solo',count(*) filter(where sent and day=cal.day and not team),
      'team',count(*) filter(where sent and day=cal.day and team),
      'offers',(select array_agg(target) from aeterna_private.partners where actor=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'invites',(select array_agg(actor) from aeterna_private.partners where target=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'alliance_name',(select g.name from aeterna_private.named_alliance_members m join aeterna_private.named_alliances g on g.id=m.alliance_id where m.code=a.chronicle_code and m.era=cal.era and cal.day between 6 and 60),
      'recent',(select jsonb_agg(x) from (select actor,target,amount,won,resolved,team from mine order by resolved desc limit 20)x))
    from mine);
end $function$
;
commit;
