begin;
set local lock_timeout='3s';
do $migration$
declare s text:=pg_get_functiondef('public.riches(jsonb)'::regprocedure);
begin
 if strpos(s,'from ravens where h=a.id order by id desc limit 10')=0 then raise exception 'Função riches incompatível'; end if;
 execute replace(s,'from ravens where h=a.id order by id desc limit 10','from ravens where h=a.id and arrival>t-interval ''24 hours'' order by id desc');
end $migration$;
do $migration$
declare s text:=pg_get_functiondef('wealth.upkeep()'::regprocedure);
begin
 if strpos(s,'delete from ravens where ready<now()-interval ''7 days''')=0 then raise exception 'Função upkeep incompatível'; end if;
 execute replace(s,'delete from ravens where ready<now()-interval ''7 days''','delete from ravens where arrival<=now()-interval ''24 hours''');
end $migration$;
notify pgrst,'reload schema';
commit;
