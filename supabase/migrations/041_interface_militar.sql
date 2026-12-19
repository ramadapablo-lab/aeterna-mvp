begin;
set local lock_timeout='5s';
-- Estado de interface sem expor o estoque, os atributos de terceiros ou a força dos aliados.
create function public.military_context() returns jsonb language plpgsql security definer set search_path='' as $$
declare battles jsonb; h wealth.homes;
begin
 battles:=public.military_status();
 select x.* into h from wealth.homes x join public.chronicles c on c.owner_id=x.owner_id and c.chronicle_code=x.code
 where x.owner_id=auth.uid() and x.era=(select current_era from aeterna_private.world);
 return jsonb_build_object('enabled',(select enabled and military_enabled from wealth.rules),
 'battles',battles,'alliance',exists(select from aeterna_private.named_alliance_members m where m.era=h.era and m.code=h.code),'shield_until',wealth.military_protected(h.id),'coward_until',h.military_coward_until);
end$$;
revoke all on function public.military_context() from public,anon;
grant execute on function public.military_context() to authenticated;
do $$
declare s text;
begin
 s:=pg_get_functiondef('public.military_self()'::regprocedure);
 if strpos(s,'''war_enabled'',false')=0 then raise exception 'military_self incompatível';end if;
 execute replace(s,'''war_enabled'',false','''war_enabled'',(select enabled and military_enabled from wealth.rules)');
 s:=pg_get_functiondef('public.military_action(jsonb)'::regprocedure);
 if strpos(s,'select military_enabled from wealth.rules')=0 then raise exception 'military_action incompatível';end if;
 execute replace(s,'select military_enabled from wealth.rules','select enabled and military_enabled from wealth.rules');
 s:=pg_get_functiondef('public.military_reports()'::regprocedure);
 if strpos(s,'b.result,b.loot,p.side')=0 then raise exception 'military_reports incompatível';end if;
 execute replace(s,'b.result,b.loot,p.side','b.result,b.loot,p.side,p.code as participant_code,(select coalesce(jsonb_object_agg(cat.id,cat.label),''{}''::jsonb) from wealth.catalog cat where b.loot ? cat.id) as labels');
end$$;
commit;
