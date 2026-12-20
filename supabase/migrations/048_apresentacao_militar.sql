begin;
-- Somente apresentação: os pontos do próprio personagem são retornados
-- pela RPC autenticada, nunca pelo perfil público ou pelo Corvo.
do $$
declare s text;
begin
 s:=pg_get_functiondef('public.military_context()'::regprocedure);
 if strpos(s,'''battles'',battles')=0 then raise exception 'Contexto militar incompatível';end if;
 execute replace(s,'''battles'',battles','''battles'',battles,''profile'',case when h.id is not null then wealth.military_snapshot(h.id) end,''rules'',wealth.military_rules()');
 s:=pg_get_functiondef('public.military_reports()'::regprocedure);
 if strpos(s,'b.actor_name,b.target_name,b.ended_at')=0 then raise exception 'Relatórios incompatíveis';end if;
 execute replace(s,'b.actor_name,b.target_name,b.ended_at','b.actor_name,b.target_name,(select z.people from wealth.homes z where z.id=b.actor) as actor_people,(select z.people from wealth.homes z where z.id=b.target) as target_people,b.ended_at');
end$$;
notify pgrst,'reload schema';
commit;
