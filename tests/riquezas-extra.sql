\set ON_ERROR_STOP on
begin;
set local search_path=wealth,public;
do $$declare a bigint;b bigint;agent bigint;
begin
 if current_setting('listen_addresses')<>'' or current_setting('cron.launch_active_jobs')<>'off' then raise exception 'Somente laboratório';end if;
 update aeterna_private.vigil set mode='live';
 update rules set enabled=true,bots=true,market=true,shop=true,war=true,exclusive_sources='{"rare_alvor":{"route":"wood","units":1}}';
 perform sync_homes((select current_era from aeterna_private.world));
 select id into strict a from homes where owner_id is not null and people='alvor' and not exists(select from stock where h=homes.id) limit 1;
 select id into strict agent from homes where owner_id is null limit 1;
 perform send_cart(a,'wood',2,null);
 perform upkeep();
 assert not exists(select from orders where h=agent);
 update trips set due=now()-interval '1 min' where h in (agent,a);
 perform upkeep();
 assert free_qty(a,'wood')=50 and free_qty(a,'rare_alvor')=2;
 assert exists(select from orders o join stock s using(h,item) where s.h=agent and o.qty=s.qty and s.qty>0);
 assert (select gold from homes where id=agent)=0;
 assert not exists(select from battles where h=agent);
 assert not exists(select from messages where h=agent);
end$$;
rollback;
