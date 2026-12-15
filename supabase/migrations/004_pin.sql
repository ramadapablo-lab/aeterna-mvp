-- Aplicar junto com a interface de acesso. Não modifica nenhuma crônica.
begin;
create schema if not exists aeterna_private;
revoke all on schema aeterna_private from public,anon,authenticated;

create table aeterna_private.pins(
  owner_id uuid primary key references auth.users(id) on delete cascade,
  verifier text not null,
  changed_at timestamptz not null default now(),
  failures int not null default 0,
  blocked_until timestamptz
);
create table aeterna_private.devices(
  digest text primary key,
  owner_id uuid not null references aeterna_private.pins on delete cascade,
  email text not null,
  expires timestamptz not null,
  ticket text,
  ticket_expiry timestamptz
);
create index pin_devices_owner on aeterna_private.devices(owner_id);
create table aeterna_private.unlocked(
  sid uuid primary key references auth.sessions(id) on delete cascade,
  owner_id uuid not null references aeterna_private.pins on delete cascade
);
create index pin_sessions_owner on aeterna_private.unlocked(owner_id);

create function public.pin_ready() returns boolean language sql stable security definer set search_path='' as $$
  select exists(select from aeterna_private.unlocked
    where owner_id=auth.uid() and sid=(auth.jwt()->>'session_id')::uuid)
$$;
revoke all on function public.pin_ready() from public,anon;
grant execute on function public.pin_ready() to authenticated;

-- Chamado exclusivamente pelo servidor. A consulta de dispositivo nunca recebe um e-mail do navegador.
create function public.pin_access(op text,device text,account uuid default null,
  session_key uuid default null,proof text default null,nonce text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  u uuid:=account;
  mail text;
  issued timestamptz;
  p aeterna_private.pins%rowtype;
  d aeterna_private.devices%rowtype;
  denied constant jsonb:='{"mode":"email"}';
begin
  if op in ('device','check','finish') then
    select owner_id into u from aeterna_private.devices where digest=device;
  end if;
  if u is null then return denied; end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,37));
  select email into mail from auth.users where id=u and email_confirmed_at is not null
    and deleted_at is null and (banned_until is null or banned_until<=now());
  if mail is null then return denied; end if;
  select * into p from aeterna_private.pins where owner_id=u;
  if op in ('device','check','finish') then
    select * into d from aeterna_private.devices where digest=device and owner_id=u
      and email=mail and expires>now();
    if not found then return denied; end if;
    if op='device' then return jsonb_build_object('mode','pin','uid',u,'email',mail); end if;
  end if;
  if op in ('status','create','reset','finish') then
    select created_at into issued from auth.sessions where id=session_key and user_id=u;
    if issued is null or (account is distinct from u) then return denied; end if;
    if op='finish' then
      if d.ticket is null or d.ticket is distinct from nonce or d.ticket_expiry<=now() then return denied; end if;
      update aeterna_private.devices set ticket=null,ticket_expiry=null where digest=device;
    else
      if exists(select from aeterna_private.unlocked where sid=session_key) then
        if op='status' then return '{"mode":"ready"}'; end if;
        return denied;
      end if;
      if issued<now()-interval '10 minutes' or issued<=p.changed_at then return denied; end if;
      if op='status' then
        return jsonb_build_object('mode',case when p.owner_id is null then 'create' else 'confirm' end,'email',mail);
      end if;
      if op='create' and p.owner_id is not null then return denied; end if;
      if op='reset' and p.owner_id is null then return denied; end if;
      if proof is null or length(proof)<>64 or device is null then return denied; end if;
      insert into aeterna_private.pins(owner_id,verifier) values(u,proof)
        on conflict(owner_id) do update set verifier=excluded.verifier,changed_at=now(),failures=0,blocked_until=null;
      delete from aeterna_private.devices where owner_id=u;
      delete from aeterna_private.unlocked where owner_id=u;
    end if;
  elsif op not in ('check','confirm') or op is null then return denied;
  end if;
  if op in ('confirm','check') then
    if p.owner_id is null then return denied; end if;
    if p.blocked_until>now() then return '{"mode":"blocked"}'; end if;
    if proof is distinct from p.verifier then
      if p.failures>=4 then
        update aeterna_private.pins set failures=0,blocked_until=now()+interval '15 minutes' where owner_id=u;
        return '{"mode":"blocked"}';
      end if;
      update aeterna_private.pins set failures=failures+1 where owner_id=u;
      return '{"mode":"wrong"}';
    end if;
    update aeterna_private.pins set failures=0,blocked_until=null where owner_id=u;
    if op='check' then
      update aeterna_private.devices set ticket=nonce,ticket_expiry=now()+interval '60 seconds' where digest=device;
      return jsonb_build_object('mode','issue','email',mail,'uid',u);
    end if;
    if not exists(select from auth.sessions where id=session_key and user_id=u
      and created_at>greatest(p.changed_at,now()-interval '10 minutes')) then return denied; end if;
  end if;
  if op<>'finish' then
    delete from aeterna_private.devices where owner_id=u and expires<=now();
    insert into aeterna_private.devices(digest,owner_id,email,expires) values(device,u,mail,now()+interval '90 days');
  end if;
  insert into aeterna_private.unlocked(sid,owner_id) values(session_key,u);
  return '{"mode":"ready"}';
end $$;
revoke all on function public.pin_access(text,text,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.pin_access(text,text,uuid,uuid,text,text) to service_role;

commit;
