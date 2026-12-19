-- Executar apenas dentro de uma transação descartável após a migração 032.
do $test$
declare
 ca jsonb; cb jsonb; r jsonb; gid uuid; test_group uuid; e int;
 a_count int; b_count int;
begin
 select jsonb_build_object('sub',c.owner_id,'session_id',u.sid) into ca
 from public.chronicles c join aeterna_private.unlocked u on c.owner_id=u.owner_id
 where c.chronicle_code='AET-MPMS' order by u.game_seen_at desc nulls last limit 1;
 select jsonb_build_object('sub',c.owner_id,'session_id',u.sid) into cb
 from public.chronicles c join aeterna_private.unlocked u on c.owner_id=u.owner_id
 where c.chronicle_code='AET-QU94' order by u.game_seen_at desc nulls last limit 1;
 if ca is null or cb is null then raise exception 'Smoke: sessões de teste indisponíveis'; end if;
 update aeterna_private.vigil set minimum=6,maximum=6;
 perform set_config('request.headers','{"x-client-info":"aeterna/6"}',true);
 perform set_config('request.jwt.claims',ca::text,true);
 select current_era into e from aeterna_private.world;
 r:=public.named_alliance_room('{"op":"read"}');
 if r#>>'{group,leader}'<>'AET-MPMS' or jsonb_array_length(r#>'{group,members}')<>2 then raise exception 'Smoke: migração bilateral'; end if;
 gid:=(r#>>'{group,id}')::uuid;
 if public.conflict_book()->>'alliance_name' is distinct from r#>>'{group,name}' then raise exception 'Smoke: nome no Reino'; end if;
 if not public.named_alliance_chat_access(gid) then raise exception 'Smoke: membro sem acesso'; end if;
 perform public.named_alliance_room('{"op":"dissolve"}');
 if exists(select 1 from aeterna_private.partners where era=e) then raise exception 'Smoke: dissolução de vínculos'; end if;
 r:=public.named_alliance_room('{"op":"create","name":"Teste transacional"}');
 gid:=(r#>>'{group,id}')::uuid;
 perform public.named_alliance_room('{"op":"invite","target":"AET-QU94"}');
 perform public.named_alliance_room('{"op":"send","body":"Mensagem temporária"}');
 begin
   perform public.named_alliance_room('{"op":"send","body":"Spam"}'); raise exception 'Smoke: spam não bloqueado';
 exception when raise_exception then
   if sqlerrm<>'CHAT_RATE_LIMIT' then raise; end if;
 end;
 perform set_config('request.jwt.claims',cb::text,true);
 r:=public.named_alliance_room('{"op":"read"}');
 if r->'group' is distinct from 'null'::jsonb or jsonb_array_length(r->'invites')<>1 then raise exception 'Smoke: convite/privacidade'; end if;
 if public.named_alliance_chat_access(gid) then raise exception 'Smoke: convidado teve acesso'; end if;
 execute 'set local role authenticated';
 select count(*) into b_count from public.named_alliance_chat where alliance_id=gid;
 execute 'reset role';
 if b_count<>0 then raise exception 'Smoke: RLS permitiu convidado'; end if;
 r:=public.named_alliance_room(jsonb_build_object('op','accept','alliance_id',gid));
 if jsonb_array_length(r#>'{group,members}')<>2 or jsonb_array_length(r#>'{group,messages}')<>1 then raise exception 'Smoke: aceite'; end if;
 if (select count(*) from aeterna_private.partners where era=e)<>2 then raise exception 'Smoke: proteção bilateral não recriada'; end if;
 execute 'set local role authenticated';
 select count(*) into a_count from public.named_alliance_chat where alliance_id=gid;
 execute 'reset role';
 if a_count<>1 then raise exception 'Smoke: RLS bloqueou membro'; end if;
 begin
   perform public.named_alliance_room('{"op":"invite","target":"AET-MPMS"}'); raise exception 'Smoke: membro convidou';
 exception when insufficient_privilege then null;
 end;
 begin
   perform public.named_alliance_room(jsonb_build_object('op','send','body',repeat('x',301))); raise exception 'Smoke: limite falhou';
 exception when raise_exception then
   if sqlerrm<>'INVALID_MESSAGE' then raise; end if;
 end;
 insert into public.named_alliance_chat(alliance_id,sender_code,sender_name,body,created_at)
 select gid,'AET-MPMS','Teste','temporário',now()-interval '1 minute' from generate_series(1,101);
 r:=public.named_alliance_room('{"op":"send","body":"Teste de retenção"}');
 if jsonb_array_length(r#>'{group,messages}')<>100 or (select count(*) from public.named_alliance_chat where alliance_id=gid)<>100 then raise exception 'Smoke: retenção falhou'; end if;
 perform public.named_alliance_room('{"op":"leave"}');
 if public.named_alliance_chat_access(gid) or exists(select 1 from aeterna_private.partners where era=e) then raise exception 'Smoke: saída/proteção'; end if;
end $test$;
