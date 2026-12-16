-- Exercita o resolvedor privado em transação descartada. Não há sessão nem token.
begin;
set local search_path=aeterna_private,public;
set local timezone='UTC';
select setseed(.127);
do $$
declare
 c public.chronicles;
 e int; d int; response jsonb; target text;
 count_wins int:=0; count_losses int:=0; total int;
begin
 select current_era into e from world;
 select * into strict c from public.chronicles where owner_id is not null limit 1;
 update autonomous_agents set steps=500;
 foreach d in array array[5,60,62,6] loop
   update world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-((e-1)*62+d-1))::timestamp at time zone 'UTC';
   update chronicles set real_day=d,steps=1000,dados_json=dados_json||'{"raptureDay":0}' where owner_id=c.owner_id returning * into c;
   if d<>6 then
     begin
       perform resolve_raid(c.owner_id,c.chronicle_code,'AUT-1',false,gen_random_uuid(),c.last_seen);
       raise exception 'ataque fora da fase';
     exception when raise_exception then if sqlerrm<>'protected' then raise;end if; end;
   end if;
 end loop;
 begin
   perform resolve_raid(c.owner_id,'AUT-2',c.chronicle_code,false,gen_random_uuid(),c.last_seen);
   raise exception 'ataque automático';
 exception when insufficient_privilege then null; end;
 begin
   perform resolve_raid(c.owner_id,c.chronicle_code,'AUT-2',true,gen_random_uuid(),c.last_seen);
   raise exception 'equipe indevida';
 exception when raise_exception then if sqlerrm<>'team required' then raise;end if; end;
 for i in 1..20 loop
   target:='AUT-'||i;
   update world set origin=((now() at time zone 'UTC'-interval '10 hours')::date-((e-1)*62+4+i))::timestamp at time zone 'UTC';
   update chronicles set real_day=i+5 where owner_id=c.owner_id returning * into c;
   total:=c.steps+500;
   response:=resolve_raid(c.owner_id,c.chronicle_code,target,false,gen_random_uuid(),c.last_seen);
   select * into c from chronicles where owner_id=c.owner_id;
   assert total=c.steps+(select steps from autonomous_agents a where a.code=target);
   if (response->>'won')::boolean then count_losses:=count_losses+1;
   else count_wins:=count_wins+1;end if;
   begin
     perform resolve_raid(c.owner_id,c.chronicle_code,target,false,gen_random_uuid(),c.last_seen);
     raise exception 'escudo ignorado';
   exception when raise_exception then if sqlerrm<>'protected' then raise;end if; end;
 end loop;
 assert count_wins>0 and count_losses>0;
 assert count_wins=(select sum(defenses) from autonomous_agents);
 assert not exists(select from conflicts where actor like 'AUT-%');
 raise notice 'defesas vencidas %, perdidas %',count_wins,count_losses;
end $$;
rollback;
