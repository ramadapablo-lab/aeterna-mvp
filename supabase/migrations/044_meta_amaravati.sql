begin;
set local lock_timeout='5s';

-- Meta única; não vem do snapshot nem do cliente. O saldo atual (não Glória
-- nem recorde histórico) deve alcançar o marco de Guerreiro.
create function wealth.amaravati_insignias_goal() returns int language sql immutable set search_path='' as $$select 250$$;
create function aeterna_private.qualified(j jsonb,u uuid) returns boolean language sql stable set search_path='' as $$
 select coalesce(u is not null
 and (j->>'expeditionsTotal')::int>=350
 and jsonb_array_length(j->'completedRare')>=4
 and jsonb_array_length(j->'unlockedTitles')>=1
 and j->'raptureCompletedDays' @> '[1,2,3]'::jsonb
 and coalesce((select insignias from wealth.military_progress where owner_id=u),0)>=wealth.amaravati_insignias_goal(),false)
$$;
-- Interface legada somente pode verificar a crônica efetivamente persistida,
-- pertencente à sessão autenticada; jamais consagra usando JSON forjado.
create or replace function aeterna_private.qualified(j jsonb) returns boolean language sql stable set search_path='' as $$
 select coalesce((select aeterna_private.qualified(c.dados_json,c.owner_id)
 from public.chronicles c where c.owner_id=auth.uid() and c.dados_json=j),false)
$$;

-- Registro final é imutável: guarda a pontuação no momento do encerramento.
-- Mantém histórico anterior, critérios de expedição, raras, honra e provações.
do $$
declare s text;
begin
 s:=pg_get_functiondef('aeterna_private.roll_world()'::regprocedure);
 if strpos(s,'aeterna_private.qualified(dados_json)')=0 or strpos(s,'raids_won desc')=0 or strpos(s,'to_jsonb(c)||jsonb_build_object(''years'',73)')=0 then raise exception 'Encerramento da Era incompatível';end if;
 s:=replace(s,'aeterna_private.qualified(dados_json)','aeterna_private.qualified(c.dados_json,c.owner_id)');
 s:=replace(s,'raids_won desc','coalesce((select insignias from wealth.military_progress mp where mp.owner_id=c.owner_id),0) desc');
 s:=replace(s,'to_jsonb(c)||jsonb_build_object(''years'',73)','to_jsonb(c)||jsonb_build_object(''years'',73,''militaryRecognition'',jsonb_build_object(''insignias'',coalesce((select insignias from wealth.military_progress mp where mp.owner_id=c.owner_id),0),''goal'',wealth.amaravati_insignias_goal()))');
 execute s;
 s:=pg_get_functiondef('public.pulse(jsonb)'::regprocedure);
 if strpos(s,'aeterna_private.qualified(c.dados_json)')=0 then raise exception 'Pulso incompatível';end if;
 execute replace(s,'aeterna_private.qualified(c.dados_json)','aeterna_private.qualified(c.dados_json,c.owner_id)');
 s:=pg_get_functiondef('public.military_rewards_self()'::regprocedure);
 execute replace(s,'''insignias'',coalesce(p.insignias,0)','''goal'',wealth.amaravati_insignias_goal(),''insignias'',coalesce(p.insignias,0)');
end$$;

-- O relógio existente carrega a meta sem consulta periódica adicional.
-- O veredito histórico, quando houver, vem exclusivamente do servidor.
create function wealth.amaravati_status(u uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('goal',wealth.amaravati_insignias_goal(),
  'insignias',coalesce((select insignias from wealth.military_progress where owner_id=u),0),
  'active_code',(select chronicle_code from public.chronicles where owner_id=u),
  'qualified',coalesce((select aeterna_private.qualified(dados_json,u) from public.chronicles where owner_id=u),false),
  'finalized',(select jsonb_build_object('code',f.code,'divo',f.divo,'insignias',f.record#>'{militaryRecognition,insignias}','goal',f.record#>'{militaryRecognition,goal}')
    from aeterna_private.finalists f where f.owner_id=u order by f.era desc limit 1))
$$;
do $$
declare s text;
begin
 s:=pg_get_functiondef('public.world_clock()'::regprocedure);
 if strpos(s,'''vigil'',to_jsonb(v)')=0 then raise exception 'Relógio incompatível';end if;
 execute replace(s,'''vigil'',to_jsonb(v)','''amaravati'',wealth.amaravati_status(auth.uid()),''vigil'',to_jsonb(v)');
end$$;
revoke all on function wealth.amaravati_insignias_goal(),wealth.amaravati_status(uuid),aeterna_private.qualified(jsonb),aeterna_private.qualified(jsonb,uuid) from public,anon,authenticated;
commit;
