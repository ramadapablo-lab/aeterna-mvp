\set ON_ERROR_STOP on
begin;
do $$declare u record;m uuid:=gen_random_uuid();n uuid:=gen_random_uuid();result jsonb;
begin
 if current_setting('listen_addresses')<>'' or current_setting('cron.launch_active_jobs')<>'off' then raise exception 'Somente laboratório';end if;
 select owner_id,sid into strict u from aeterna_private.unlocked join chronicles using(owner_id) limit 1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u.owner_id,'session_id',u.sid)::text,true);
 perform set_config('request.headers','{"x-client-info":"aeterna/5"}',true);
 assert public.world_clock() ? 'wealth';
 insert into public.reino_logs(id,action_type,target_code) values(m,'admin_broadcast','ALL'),(n,'admin_broadcast','TODOS');
 result:=public.inbox_filter(array[m::text]);
 assert result ? m::text and not result ? n::text;
 assert public.inbox_filter(array['*']) ? n::text;
 assert (select count(*) from public.reino_logs where id in (m,n))=2;
 select owner_id,sid into strict u from aeterna_private.unlocked join chronicles using(owner_id) where owner_id<>auth.uid() limit 1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u.owner_id,'session_id',u.sid)::text,true);
 assert not public.inbox_filter() ? m::text;
end$$;
rollback;
