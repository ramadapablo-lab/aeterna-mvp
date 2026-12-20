-- Hotfix 055 — sincroniza conclusão de coleta seguida de início não confirmado.
-- Nenhuma alteração direta nas crônicas. Mantém limite, prazo, versão, autenticação e unicidade.
do $patch$
declare
 a text:=pg_get_functiondef('wealth.authoritative_runes(jsonb,jsonb,integer,boolean,bigint,bigint)'::regprocedure);
 b text:=pg_get_functiondef('wealth.chronicle_rewards()'::regprocedure);
 old_a text:=$a$   elsif new_count<>farm_count then raise exception 'Contador de coleta inválido';$a$;
 new_a text:=$a$   elsif old_start is not null and new_start is not null and new_start<>old_start then
     -- Recupera duas transições válidas acumuladas: recolher e iniciar outra coleta.
     -- Somente no mesmo dia civil e sem saltar sessões.
     if fresh or new_count<>farm_count+1 or new_count>4 or farm_count<1
       or (oldf->>'endsAt') is null
       or new_start<(oldf->>'endsAt')::bigint
       or new_start>server_ms+3000 or new_start<coalesce(previous_ms,new_start)-30000
       or (newf->>'endsAt')::bigint-new_start is distinct from 150000
       or coalesce((draft->>'farmStepsToday')::int,0)<>coalesce((prior->>'farmStepsToday')::int,0)+10
       then raise exception 'Transição de coleta inválida';end if;
     r:=issue_rune(code_name,'farm:'||old_start,.08+luck,server_ms);
     if r is not null and jsonb_array_length(inv)<1024 then inv:=inv||jsonb_build_array(r);give:=give||jsonb_build_array(r);end if;
   elsif new_count<>farm_count then raise exception 'Contador de coleta inválido';$a$;
 old_b text:=$b$o#>>'{farmActive,startedAt}' is not null and j#>>'{farmActive,startedAt}' is null$b$;
 new_b text:=$b$o#>>'{farmActive,startedAt}' is not null and
     (j#>>'{farmActive,startedAt}' is null or (
       j#>>'{farmActive,startedAt}' is distinct from o#>>'{farmActive,startedAt}'
       and j->>'dailyResetKey'=o->>'dailyResetKey'
       and (j->>'farmSessionsToday')::int=(o->>'farmSessionsToday')::int+1
       and (j->>'farmSessionsToday')::int<=4
       and (j#>>'{farmActive,startedAt}')::bigint >= (o#>>'{farmActive,endsAt}')::bigint
       and (j#>>'{farmActive,startedAt}')::bigint<=extract(epoch from clock_timestamp())*1000+3000
       and (j#>>'{farmActive,endsAt}')::bigint-(j#>>'{farmActive,startedAt}')::bigint=150000
       and (j->>'farmStepsToday')::int=(o->>'farmStepsToday')::int+10))$b$;
begin
 if strpos(a,old_a)=0 or strpos(b,old_b)=0 then raise exception 'Definição de origem inesperada';end if;
 if strpos(substr(a,strpos(a,old_a)+length(old_a)),old_a)>0 or strpos(substr(b,strpos(b,old_b)+length(old_b)),old_b)>0 then raise exception 'Mais de uma ocorrência';end if;
 execute replace(a,old_a,new_a);
 execute replace(b,old_b,new_b);
end $patch$;

-- Testes sem gravar ganhos ou crônicas: a subtransação de sucesso é revertida.
do $test$
declare
 prior jsonb:='{"chronicleCode":"AET-TEST055","expeditionsTotal":0,"runeInventory":[],"equippedRunes":[],"farmSessionsToday":2,"farmStepsToday":10,"farmActive":{"startedAt":1000000,"endsAt":1150000}}';
 good jsonb:='{"chronicleCode":"AET-TEST055","expeditionsTotal":0,"runeInventory":[],"equippedRunes":[],"farmSessionsToday":3,"farmStepsToday":20,"farmActive":{"startedAt":1200000,"endsAt":1350000}}';
 bad jsonb; r jsonb; rejected boolean;
begin
 begin
   r:=wealth.authoritative_runes(prior,good,8,false,1400000,1100000);
   if r#>'{snapshot,farmActive}' is distinct from good->'farmActive' or r#>'{snapshot,farmSessionsToday}' is distinct from '3'::jsonb then raise exception 'Coleta legítima não preservada';end if;
   if not exists(select 1 from wealth.rune_issuance where code='AET-TEST055' and event='farm:1000000') then raise exception 'Evento de runa não registrado';end if;
   perform wealth.authoritative_runes(prior,good,8,false,1400000,1100000);
   if (select count(*) from wealth.rune_issuance where code='AET-TEST055' and event='farm:1000000')<>1 then raise exception 'Evento duplicado';end if;
   raise sqlstate 'ZX055' using message='rollback teste positivo';
 exception when sqlstate 'ZX055' then null;
 end;
 foreach bad in array array[
  jsonb_set(good,'{farmSessionsToday}','4'),
  jsonb_set(good,'{farmStepsToday}','30'),
  jsonb_set(jsonb_set(good,'{farmActive,startedAt}','1149999'),'{farmActive,endsAt}','1299999'),
  jsonb_set(good,'{farmActive,endsAt}','1349999'),
  jsonb_set(jsonb_set(good,'{farmActive,startedAt}','1500000'),'{farmActive,endsAt}','1650000')
 ] loop
   rejected:=false;
   begin
     perform wealth.authoritative_runes(prior,bad,8,false,1400000,1100000);
   exception when raise_exception then
     if sqlerrm='Transição de coleta inválida' then rejected:=true;else raise;end if;
   end;
   if not rejected then raise exception 'Transição indevida de coleta aceita';end if;
 end loop;
end $test$;
