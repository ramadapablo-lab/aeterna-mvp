begin;
do $$
declare s text;
begin
 s:=pg_get_functiondef('public.save_world(jsonb,timestamptz,integer)'::regprocedure);
 if strpos(s,'300000-30000*least(5')=0 then raise exception 'save_world incompatível';end if;
 execute replace(s,'300000-30000*least(5','600000-30000*least(6');
 s:=pg_get_functiondef('public.legacy_play(jsonb)'::regprocedure);
 if strpos(s,'case when g=3 then 135')=0 then raise exception 'legacy_play incompatível';end if;
 execute replace(replace(s,'l not between 1 and 5','l not between 1 and 5 or (g=2 and l>4)'), 'case when g=3 then 135','case when g=2 then 60 when g=3 then 135');
 s:=pg_get_functiondef('aeterna_private.legacy_board(integer,integer)'::regprocedure);
 s:=replace(replace(s,'(array[3,5,8,12,18])[l]','3+l'),'array[7,8,9,10,12]','array[6,7,8,8]');
 execute replace(s,'return jsonb_build_object(''cells'',gems','if cardinality(pits)<=amount then return aeterna_private.legacy_board(g,l);end if; return jsonb_build_object(''cells'',gems');
 s:=pg_get_functiondef('aeterna_private.legacy_win(integer,integer,jsonb,jsonb,integer)'::regprocedure);
 execute replace(replace(s,'array[49,64,81,100,144]','array[36,49,64,64]'),'miss>=2','miss>=2+l');
end$$;
create table aeterna_private.inbox_hidden(owner_id uuid not null, message text not null, primary key(owner_id,message));
alter table aeterna_private.inbox_hidden enable row level security;
create function public.inbox_filter(ids text[] default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
begin
 perform aeterna_private.gate(case when cardinality(ids)>0 then 'inbox' else 'status' end);
 insert into aeterna_private.inbox_hidden select auth.uid(),r.id::text from public.reino_logs r join public.chronicles c on c.owner_id=auth.uid()
 where (r.id::text=any(ids) or '*'=any(ids)) and r.action_type in ('admin_broadcast','support_reply')
 and upper(trim(coalesce(r.target_code,''))) in ('','ALL','TODOS',upper(c.chronicle_code),upper(c.player_name)) on conflict do nothing;
 return coalesce((select jsonb_agg(message) from aeterna_private.inbox_hidden where owner_id=auth.uid()),'[]');
end$$;
revoke all on function public.inbox_filter(text[]) from public,anon;
grant execute on function public.inbox_filter(text[]) to authenticated;
update aeterna_private.vigil set minimum=5,maximum=5,revision=revision+1;
notify pgrst,'reload schema';
commit;
