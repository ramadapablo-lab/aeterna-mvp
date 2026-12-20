-- Protótipo integrado: depende de relogio-individual.sql. Não publicar isoladamente.
begin;
create function aeterna_private.life_calendar_at(t timestamptz) returns table(era int,day int)
language sql stable set search_path='' as $$
 select w.current_era,coalesce((select least(63,aeterna_private.life_day(c.chronicle_code,t))
 from public.chronicles c where c.owner_id=auth.uid()),1)
 from aeterna_private.world w
$$;
create function aeterna_private.life_clock(t timestamptz) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('worldEra',g.era,'worldDay',g.day,
 'lifeDay',least(63,coalesce(aeterna_private.life_day(c.chronicle_code,t),1)),
 'lifeCode',c.chronicle_code,
 'nextBirthday',case when l.born_at is not null then floor(extract(epoch from
   (l.born_at+least(63,greatest(1,aeterna_private.life_day(c.chronicle_code,t)))*interval '24 hours'))*1000)::bigint end)
 from aeterna_private.calendar_at(t) g
 left join public.chronicles c on c.owner_id=auth.uid()
 left join aeterna_private.chronicle_life l on l.code=c.chronicle_code
$$;
revoke all on function aeterna_private.life_calendar_at(timestamptz),aeterna_private.life_clock(timestamptz) from public,anon,authenticated;

do $$
declare s text; t text; sig text;
begin
 -- A idade é do autor autenticado; o realm operacional continua estável.
 -- Estes pontos não consultam a idade do adversário.
 foreach sig in array array[
  'public.save_world(jsonb,timestamptz,integer)',
  'public.world_clock()',
  'public.recharge_activity(jsonb)',
  'public.pulse(jsonb)',
  'public.legacy_play(jsonb)'
 ] loop
  s:=pg_get_functiondef(sig::regprocedure);
  t:=replace(s,'aeterna_private.calendar_at(','aeterna_private.life_calendar_at(');
  if s=t then raise exception 'Calendário incompatível: %',sig;end if;
  if sig='public.world_clock()' then
   t:=replace(t,'''amaravati'',wealth.amaravati_status(auth.uid()),','''amaravati'',wealth.amaravati_status(auth.uid()),''life'',aeterna_private.life_clock(now()),');
   if strpos(t,'''life'',aeterna_private.life_clock(now())')=0 then raise exception 'Relógio incompatível';end if;
  end if;
  -- A troca do dia pessoal das provações não depende mais do reset às 07h.
  if sig='public.save_world(jsonb,timestamptz,integer)' then
   -- Horário da provação deve caber inteiramente no ano individual de vida.
   t:=replace(t,'if snapshot->''raptureTrial''->>''start'' is not null then','if trial>0 and coalesce((snapshot->>''raptureHourLocked'')::boolean,false) and (coalesce((snapshot->>''raptureScheduleAt'')::bigint,0) < (aeterna_private.life_clock(now())->>''nextBirthday'')::bigint-86400000 or coalesce((snapshot->>''raptureScheduleAt'')::bigint,0)+420000+(trial-1)*30000 > (aeterna_private.life_clock(now())->>''nextBirthday'')::bigint) then raise exception ''trial schedule outside life day'';end if;
 if snapshot->''raptureTrial''->>''start'' is not null then');
   t:=replace(t,'or (snapshot->''raptureTrial''->>''start'')::bigint>server_ms+1000','or (snapshot->''raptureTrial''->>''end'')::bigint>(aeterna_private.life_clock(now())->>''nextBirthday'')::bigint or (snapshot->''raptureTrial''->>''start'')::bigint>server_ms+1000');
   t:=replace(t,'(not fresh and j->''raptureTrial''->>''start'' is not null','(coalesce((j->>''raptureDay'')::int,0)=trial and j->''raptureTrial''->>''start'' is not null');
  end if;
  execute t;
 end loop;

 -- O validador de snapshot precisa aceitar a aparência nula das crônicas antigas
 -- e m/f das novas, sem abrir uma lista genérica de chaves arbitrárias.
 s:=pg_get_functiondef('aeterna_private.save_chronicle(jsonb,timestamptz)'::regprocedure);
 t:=replace(s,'when k=any(strings) then','when k=''portraitVariant'' then jsonb_typeof(v)=''null'' or (jsonb_typeof(v)=''string'' and v#>>''{}'' in (''m'',''f'')) when k=any(strings) then');
 if t=s then raise exception 'Validador de aparência incompatível';end if;
 -- Bloqueio do horário da provação acompanha a data de vida, não o dia civil.
 t:=replace(t,'(previous_version at time zone ''UTC'' - interval ''10 hours'')::date=today','coalesce((prior->>''raptureDay'')::int,0)=coalesce((snapshot->>''raptureDay'')::int,0)');
 execute t;

 -- Recompensas por idade: usar a crônica da linha, mesmo em trabalhos do servidor.
 -- Crônicas antigas preservam as mesmas chaves das recompensas já recebidas.
 s:=pg_get_functiondef('wealth.chronicle_rewards()'::regprocedure);
 t:=replace(s,'select day into d from aeterna_private.calendar_at(now());','d:=least(63,coalesce(aeterna_private.life_day(new.chronicle_code,now()),1));');
 if s=t then raise exception 'Recompensas incompatíveis';end if;
 t:=replace(t,'daykey:=d::text||'':'';','daykey:=case when coalesce((select legacy_anchor from aeterna_private.chronicle_life where code=new.chronicle_code),false) then d::text else ''civil:''||((now() at time zone ''UTC''-interval ''10 hours'')::date)::text end||'':'';');
 -- Atividades exclusivas do arrebatamento são identificadas pela provação pessoal.
 t:=replace(t,'daykey||''eternal:','d::text||'':eternal:');
 t:=replace(t,'daykey||''daily:''||k','daykey||''daily:style''');
 t:=replace(t,'(((d-1)%2)+1)','((((select day from aeterna_private.calendar_at(now()))-1)%2)+1)');
 execute t;


end$$;
commit;
