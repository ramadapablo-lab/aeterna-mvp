begin;
set local lock_timeout='3s';
-- Receitas compartilhadas pela interface e pelo servidor. As seis matérias-primas
-- coletáveis são usadas no último nível; nenhum exclusivo aleatório é obrigatório.
create or replace function wealth.home_recipes() returns jsonb
language sql immutable set search_path=wealth,pg_temp as $$
 select '{"2":{"wood":120,"rock":100,"iron":60},"3":{"wood":270,"rock":210,"iron":150,"crystal":90},"4":{"wood":600,"rock":480,"iron":360,"crystal":240,"dust":140,"shard":80}}'::jsonb
$$;
revoke all on function wealth.home_recipes() from public,anon,authenticated;
-- Reutiliza exclusivamente fatos que já existem no banco. Nenhum estado novo.
create or replace function wealth.habitat_visual(w bigint,t timestamptz) returns jsonb
language sql stable set search_path=wealth,pg_temp as $$
 select jsonb_build_object(
 'carts',r.carts[h.depot],
 'free_carts',greatest(0,r.carts[h.depot]-coalesce((select sum(carts) from trips where trips.h=h.id and due>t),0)),
 'capacity',r.capacity[h.depot],'room',room(h.id),
 'raven_ready',not exists(select from ravens where ravens.h=h.id and ready>t),
 'raven_until',(select max(ready) from ravens where ravens.h=h.id and ready>t),
 'protected_until',protection(h.id),
 'damaged_until',(select max(at)+interval '2 hours' from battles where target=h.id and win and at>t-interval '2 hours'),
 'alliance',exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=h.code and p.era=h.era)
 ) from homes h cross join rules r where h.id=w
$$;
revoke all on function wealth.habitat_visual(bigint,timestamptz) from public,anon,authenticated;
do $migration$
declare s text:=pg_get_functiondef('public.riches(jsonb)'::regprocedure);
begin
 if strpos(s,'perform put(a.id,''rock'',-r.home_cost[a.home+1]);update homes set home=home+1 where id=a.id;')=0
 or strpos(s,'to_jsonb(r)-''words''')=0 or strpos(s,'''room'',room(a.id),''result'',reply')=0 then raise exception 'Função riches incompatível';end if;
 s:=replace(s,'perform put(a.id,''rock'',-r.home_cost[a.home+1]);update homes set home=home+1 where id=a.id;',
 'declare cost record; begin
 if r.capacity[a.depot] < (select sum(value::int) from jsonb_each_text(home_recipes()->(a.home+1)::text)) then raise exception ''Amplie o Armazém primeiro''; end if;
 for cost in select key,value from jsonb_each_text(home_recipes()->(a.home+1)::text) order by key loop perform put(a.id,cost.key,-cost.value::int); end loop;
 update homes set home=home+1 where id=a.id; end;');
 s:=replace(s,'to_jsonb(r)-''words''','(to_jsonb(r)-''words'')||jsonb_build_object(''home_recipes'',home_recipes())');
 s:=replace(s,'''room'',room(a.id),''result'',reply','''room'',room(a.id),''visual'',case when view_name=''map'' then habitat_visual(a.id,t) end,''result'',reply');
 execute s;
end $migration$;
do $migration$
declare s text:=pg_get_functiondef('wealth.scout(wealth.homes,wealth.homes,timestamp with time zone)'::regprocedure);
begin
 if strpos(s,'''at'',t,''home'',b.home')=0 then raise exception 'Função scout incompatível';end if;
 execute replace(s,'''at'',t,''home'',b.home','''at'',t,''visual'',habitat_visual(b.id,t),''home'',b.home');
end $migration$;
notify pgrst,'reload schema';
commit;
