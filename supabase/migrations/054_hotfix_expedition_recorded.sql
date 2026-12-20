-- Hotfix v9: aeterna22.record() marca a rodada respondida com recorded=true.
-- Preserva o ID, a ordem, as perguntas, as alternativas e o limite de uma etapa.
-- Sem UPDATE em registros de jogadores, sem alteração de permissões ou protocolo.
do $fix$
declare
  source text := pg_get_functiondef('wealth.authoritative_runes(jsonb,jsonb,integer,boolean,bigint,bigint)'::regprocedure);
  target text := $old$new_id<>old_id or newe->'rounds' is distinct from olde->'rounds' or new_round not between old_round and old_round+1$old$;
  patch text := $new$new_id<>old_id or new_round not between old_round and old_round+1
         or (newe->'rounds' is distinct from olde->'rounds'
           and not (new_round=old_round+1 and newe->'rounds' is not distinct from
             jsonb_set(olde->'rounds',array[old_round::text,'recorded'],'true'::jsonb,true)))$new$;
begin
  if strpos(source,target)=0 then raise exception 'Definição de origem inesperada'; end if;
  if strpos(substr(source,strpos(source,target)+length(target)),target)>0 then raise exception 'Mais de uma ocorrência'; end if;
  execute replace(source,target,patch);
end $fix$;

-- Regressão transacional: nenhum personagem real, nenhum ganho de runa.
do $test$
declare
  prior jsonb := '{"chronicleCode":"AET-TEST","expeditionsTotal":0,"runeInventory":[],"equippedRunes":[],"farmSessionsToday":0,"expeditionActive":{"id":"exp-test","round":0,"answers":[],"rounds":[{"prompt":"A","choices":[{"label":"X","quality":1}]},{"prompt":"B","choices":[{"label":"Y","quality":2}]},{"prompt":"C","choices":[]},{"prompt":"D","choices":[]}]}}';
  draft jsonb;
  good jsonb;
  result jsonb;
  bad jsonb;
  rejected boolean;
begin
  result:=wealth.authoritative_runes(prior,prior,8,false,0,0);
  if result->'snapshot' is distinct from prior then raise exception 'Regressão: salvamento sem alteração'; end if;
  good:=jsonb_set(jsonb_set(jsonb_set(prior,'{expeditionActive,round}','1'),'{expeditionActive,answers}','[{"choice":"X","quality":1}]'),'{expeditionActive,rounds,0,recorded}','true');
  result:=wealth.authoritative_runes(prior,good,8,false,0,0);
  if result->'snapshot' is distinct from good then raise exception 'Regressão: marca válida não preservada'; end if;
  foreach bad in array array[
    jsonb_set(good,'{expeditionActive,rounds,0,prompt}','"alterada"'),
    jsonb_set(good,'{expeditionActive,rounds,0,choices,0,quality}','2'),
    jsonb_set(good,'{expeditionActive,rounds,1,recorded}','true'),
    jsonb_set(prior,'{expeditionActive,rounds,0,recorded}','true'),
    jsonb_set(good,'{expeditionActive,id}','"exp-outra"'),
    jsonb_set(jsonb_set(good,'{expeditionActive,round}','2'),'{expeditionActive,answers}','[{},{}]')
  ] loop
    rejected:=false;
    begin
      perform wealth.authoritative_runes(prior,bad,8,false,0,0);
    exception when raise_exception then
      if sqlerrm='Etapa de expedição inválida' then rejected:=true; else raise; end if;
    end;
    if not rejected then raise exception 'Regressão: transição indevida aceita'; end if;
  end loop;
  -- Segunda etapa consecutiva preserva a marca da etapa anterior.
  draft:=jsonb_set(jsonb_set(jsonb_set(good,'{expeditionActive,round}','2'),'{expeditionActive,answers}','[{"choice":"X","quality":1},{"choice":"Y","quality":2}]'),'{expeditionActive,rounds,1,recorded}','true');
  result:=wealth.authoritative_runes(good,draft,8,false,0,0);
  if result->'snapshot' is distinct from draft then raise exception 'Regressão: segunda etapa'; end if;
end $test$;
