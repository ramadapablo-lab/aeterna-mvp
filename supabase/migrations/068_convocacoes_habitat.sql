-- 068: Convocações consistentes, recuperação única e novos tempos de Habitat.
-- Não modifica crônicas, tentativas, recursos, receitas ou trabalhos já iniciados.
begin;
set local lock_timeout='5s';
alter table aeterna_private.rare_release add column if not exists recovery_started_at timestamptz;
CREATE OR REPLACE FUNCTION aeterna_rare_api.rare_trial(req jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); c public.chronicles; a aeterna_private.rare_attempts;
 m int; d int; due int; dur int; release timestamptz; t timestamptz; ms bigint; op text;
 status text; idx int; tries jsonb:='[]';
begin
 if u is null or req is null or jsonb_typeof(req)<>'object' or octet_length(req::text)>4096 then raise insufficient_privilege;end if;
 op:=req->>'op';
 if op not in ('list','start','status','act','claim') or op is null then raise exception 'Operação inválida';end if;
 perform aeterna_private.gate(case when op='start' then 'rare' else 'status' end,null);
 if op in ('start','act','claim') then perform wealth.military_guard();end if;
 perform aeterna_private.roll_world();
 perform 1 from aeterna_private.world for share;
 select * into c from public.chronicles where owner_id=u;
 if not found or c.is_divo or c.is_eternal then raise exception 'Crônica indisponível';end if;
 t:=clock_timestamp();ms:=floor(extract(epoch from t)*1000)::bigint;
 select case when activated_at is null then null else coalesce(recovery_started_at,activated_at) end into release from aeterna_private.rare_release where singleton;
 if release is null then return jsonb_build_object('enabled',false);end if;
 d:=aeterna_private.life_day(c.chronicle_code,t);
 if d is null then raise exception 'Calendário indisponível';end if;
 if op='list' then
   for idx in 1..6 loop
     due:=(array[10,18,28,40,48,56])[idx];
     select * into a from aeterna_private.rare_attempts where owner_id=u and code=c.chronicle_code and mission=idx;
     status:=case when coalesce(c.dados_json->'completedRare','[]') ? ('r'||idx) then 'claimed'
      when found then case when a.outcome='active' and t>=a.deadline then 'active' else a.outcome end
      when d<due then 'future'
      when d=due or (d>due and d<=60 and t>=release and t<release+interval '24 hours' and aeterna_private.life_day(c.chronicle_code,release)>=due) then 'available' else 'expired' end;
     tries:=tries||jsonb_build_array(jsonb_build_object('mission',idx,'status',status,'reward',coalesce(a.reward,0),'narrative_choice',a.narrative_choice,'available_until',case when status='available' then case when d=due then (select born_at+make_interval(days=>due) from aeterna_private.chronicle_life where code=c.chronicle_code) else release+interval '24 hours' end else null end));
   end loop;
   return jsonb_build_object('enabled',true,'lifeDay',d,'now',ms,'missions',tries);
 end if;
 if coalesce(req->>'mission','') !~ '^[1-6]$' then raise exception 'Prova inválida';end if;
 m:=(req->>'mission')::int;due:=(array[10,18,28,40,48,56])[m];dur:=(array[30,60,60,75,90,120])[m];
 -- Serialize starts and all subsequent actions, including simultaneous devices.
 perform pg_advisory_xact_lock(hashtextextended(u::text||':'||c.chronicle_code||':'||m,0));
 t:=clock_timestamp();ms:=floor(extract(epoch from t)*1000)::bigint;d:=aeterna_private.life_day(c.chronicle_code,t);
 select * into a from aeterna_private.rare_attempts where owner_id=u and code=c.chronicle_code and mission=m for update;
 if not found then
   if op<>'start' then raise exception 'Tentativa ainda não iniciada';end if;
   if coalesce(c.dados_json->'completedRare','[]') ? ('r'||m) or d>60 or not(d=due or (d>due and t>=release and t<release+interval '24 hours' and aeterna_private.life_day(c.chronicle_code,release)>=due)) then raise exception 'Missão indisponível';end if;
   insert into aeterna_private.rare_attempts(owner_id,code,mission,started_at,deadline,last_action,game)
     values(u,c.chronicle_code,m,t,t+make_interval(secs=>dur),t,aeterna_private.rare_init(m,ms)) returning * into a;
   return aeterna_private.rare_view(a,ms);
 end if;
 if op='claim' then
   if a.outcome not in ('complete','excellent','triumph') then raise exception 'Conquista indisponível';end if;
   if coalesce(req->>'choice','') !~ '^[01]$' then raise exception 'Escolha narrativa inválida';end if;
   if a.narrative_choice is null then a.narrative_choice:=(req->>'choice')::int;
     update aeterna_private.rare_attempts set narrative_choice=a.narrative_choice where owner_id=u and code=c.chronicle_code and mission=m;
   end if;
   return aeterna_private.rare_view(a,ms);
 end if;
 a:=aeterna_private.rare_step(a,req,t,d);
 update aeterna_private.rare_attempts set deadline=a.deadline,last_action=a.last_action,turn=a.turn,score=a.score,outcome=a.outcome,game=a.game,reward=a.reward where owner_id=u and code=c.chronicle_code and mission=m;
 return aeterna_private.rare_view(a,ms);
end $function$;
CREATE OR REPLACE FUNCTION wealth.production_times()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
 select '{"craft":[10,20,40,60,120,240],"home":[0,1440,4320,10080],"depot":[0,60,240,600,1440,4320],"equipment":[60,120,240,480,720,1440],"fort":[15,30,60,120]}'::jsonb
$function$;
commit;
-- Ativar a janela extraordinária de 24h somente DEPOIS de verificar a publicação:
-- update aeterna_private.rare_release set recovery_started_at=clock_timestamp()
-- where singleton and activated_at is not null and recovery_started_at is null;
