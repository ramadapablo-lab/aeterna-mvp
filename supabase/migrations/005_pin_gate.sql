-- Aplicar depois de confirmar a nova versão na Vercel.
begin;
-- Janela para concluir partidas já abertas. A página nova sempre exige pin_ready.
create table aeterna_private.legacy_sessions(
  sid uuid primary key references auth.sessions(id) on delete cascade,
  expires timestamptz not null
);
insert into aeterna_private.legacy_sessions
  select id,now()+interval '2 hours' from auth.sessions where created_at<now();

create function public.pin_game_access() returns boolean language sql stable security definer set search_path='' as $$
  select public.pin_ready() or (
    exists(select from aeterna_private.legacy_sessions l join auth.sessions s on s.id=l.sid
           where l.sid=(auth.jwt()->>'session_id')::uuid and s.user_id=auth.uid() and l.expires>now())
    and not exists(select from aeterna_private.pins where owner_id=auth.uid())
  )
$$;
revoke all on function public.pin_game_access() from public,anon;
grant execute on function public.pin_game_access() to authenticated;

create policy pin_read on public.chronicles as restrictive for select to authenticated using((select public.pin_game_access()));
create policy pin_logs on public.reino_logs as restrictive to authenticated
  using((select public.pin_game_access())) with check((select public.pin_game_access()));
create policy pin_alerts on public.aeterna_security_alerts as restrictive for select to authenticated using((select public.pin_ready()));

-- A RPC original é SECURITY DEFINER. Proteger também a escrita sem duplicar seu corpo.
alter function public.save_chronicle(jsonb,timestamptz) set schema aeterna_private;
revoke all on function aeterna_private.save_chronicle(jsonb,timestamptz) from public,authenticated,anon;
create function public.save_chronicle(snapshot jsonb,expected timestamptz) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  if not public.pin_game_access() then raise insufficient_privilege; end if;
  return aeterna_private.save_chronicle(snapshot,expected);
end $$;
revoke all on function public.save_chronicle(jsonb,timestamptz) from public,anon;
grant execute on function public.save_chronicle(jsonb,timestamptz) to authenticated;
commit;
