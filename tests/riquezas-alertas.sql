\set ON_ERROR_STOP on
begin;
set local search_path=wealth,public;
update aeterna_private.vigil set mode='live';
select sync_homes((select current_era from aeterna_private.world));
do $$declare a homes;b homes;t timestamptz:=clock_timestamp();m bigint;
begin
 if current_setting('listen_addresses')<>'' or current_setting('cron.launch_active_jobs')<>'off' then raise exception 'Local';end if;
 select * into strict a from homes where owner_id is not null limit 1;
 select * into strict b from homes where owner_id is not null and id<>a.id limit 1;
 perform speak(a,'say',null,'Texto de teste',t);
 select id into m from messages where h=a.id and at=t;
 perform speak(b,'report',m,null,t);perform speak(b,'mute',m,null,t);
 assert exists(select from muted where h=b.id and other=a.id);
 assert exists(select from reports where h=b.id and msg=m);
 begin perform speak(b,'ban',m,null,t);raise exception 'acesso indevido' using errcode='XX000';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claims','{"app_metadata":{"aeterna_admin":true}}',true);
 perform speak(b,'ban',m,null,t);perform speak(b,'hide',m,null,t);
 assert (select hidden from messages where id=m);
 assert (select until_at>t from bans where h=a.id);
 perform scout(a,b,t);perform resolve(t+interval '11 seconds');
 perform scout(a,b,t+interval '12 seconds');
 assert (select count(*) from public.wealth_signal where recipient=b.owner_id and at>=t)=1,'limite de avisos';
 assert (select report ? 'exposto' from ravens where h=a.id and arrival=t+interval '10 seconds'),'relatório';
end$$;
rollback;
