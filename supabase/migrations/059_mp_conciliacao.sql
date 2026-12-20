-- Recuperação limitada de notificações ausentes e confirmação visual em cada conta.
alter table aeterna_private.mp_aureos_orders add column last_checked_at timestamptz, add column notified_at timestamptz;
create index mp_aureos_pending_check_idx on aeterna_private.mp_aureos_orders (last_checked_at,created_at) where status='pending';
create function public.mp_aureos_candidates(owner_in uuid, order_in uuid default null) returns jsonb
language plpgsql security definer set search_path=pg_catalog,pg_temp as $$
declare result jsonb;
begin
 with candidates as (
  select id from aeterna_private.mp_aureos_orders
  where status='pending' and (owner_in is null or owner_id=owner_in)
  and (order_in is null or id=order_in)
  and created_at>now()-interval '60 days'
  and (last_checked_at is null or last_checked_at<now()-interval '1 minute')
  order by last_checked_at nulls first,created_at
  limit case when owner_in is null then 25 else 3 end
  for update skip locked
 ), touched as (
  update aeterna_private.mp_aureos_orders o set last_checked_at=now() from candidates c where o.id=c.id returning o.id
 ) select coalesce(jsonb_agg(id),'[]'::jsonb) into result from touched;
 return result;
end$$;

create function public.mp_aureos_notifications(owner_in uuid,order_in uuid default null) returns jsonb
language plpgsql security definer set search_path=pg_catalog,pg_temp as $$
declare notices jsonb;
begin
 if owner_in is null then raise exception 'Conta obrigatória'; end if;
 with candidates as (
  select id from aeterna_private.mp_aureos_orders
  where owner_id=owner_in and status='credited' and notified_at is null
  order by credited_at limit 20 for update skip locked
 ), touched as (
  update aeterna_private.mp_aureos_orders o set notified_at=now() from candidates c where o.id=c.id
  returning o.gold,o.id
 ) select coalesce(jsonb_agg(jsonb_build_object('id',id,'gold',gold)),'[]'::jsonb) into notices from touched;
 return jsonb_build_object('credits',notices,'pending',exists(
  select 1 from aeterna_private.mp_aureos_orders where owner_id=owner_in and status='pending' and created_at>now()-interval '60 days' and (order_in is null or id=order_in)
 ));
end$$;
revoke all on function public.mp_aureos_candidates(uuid,uuid),public.mp_aureos_notifications(uuid,uuid) from public,anon,authenticated;
grant execute on function public.mp_aureos_candidates(uuid,uuid),public.mp_aureos_notifications(uuid,uuid) to service_role;
