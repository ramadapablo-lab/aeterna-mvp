begin;
-- Separar presença da versão do salvamento em chronicles.last_seen.
alter table aeterna_private.unlocked add column game_seen_at timestamptz;

create function public.game_heartbeat() returns void
language sql security definer set search_path='' as $$
  update aeterna_private.unlocked set game_seen_at=now()
  where owner_id=auth.uid() and sid=(auth.jwt()->>'session_id')::uuid
    and (game_seen_at is null or game_seen_at<now()-interval '15 seconds')
$$;

create function public.admin_players() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if (public.asc_admin() and public.pin_ready()) is not true then
    raise insufficient_privilege;
  end if;
  return (
    select jsonb_build_object('checked_at',now(),'players',
      coalesce(jsonb_agg(jsonb_build_object(
        'registered_at',u.created_at,'player_name',c.player_name,
        'chronicle_code',c.chronicle_code,'creature_id',c.creature_id,
        'real_day',c.real_day,'steps',c.steps,
        'online',coalesce(s.seen>now()-interval '90 seconds',false)
      ) order by s.seen desc nulls last,u.created_at desc,u.id),'[]'::jsonb))
    from auth.users u
    left join public.chronicles c on c.owner_id=u.id
    left join (select owner_id,max(game_seen_at) seen
               from aeterna_private.unlocked group by owner_id) s on s.owner_id=u.id
    where u.deleted_at is null and u.email_confirmed_at is not null
  );
end $$;
revoke all on function public.game_heartbeat(),public.admin_players() from public,anon;
grant execute on function public.game_heartbeat(),public.admin_players() to authenticated;
commit;
