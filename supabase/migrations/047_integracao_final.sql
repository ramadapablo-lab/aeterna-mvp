begin;
set local lock_timeout='5s';

-- Completa os seis níveis aprovados. Nenhuma capacidade existente é reduzida.
alter table wealth.homes drop constraint homes_depot_check;
alter table wealth.homes add constraint homes_depot_check check(depot between 1 and 6);
update wealth.rules set capacity=capacity[1:4]||array[24000,48000],
 carts=carts[1:4]||array[6,6],store_cost=store_cost[1:4]||array[8000,16000],
 listings=listings[1:4]||array[20,20] where singleton;
create or replace function wealth.production_times() returns jsonb language sql immutable set search_path=pg_catalog,pg_temp as $$
 select '{"craft":[5,10,15,20,25,30],"home":[0,60,120,240],"depot":[0,30,60,120,240,480],"fort":[10,20,30,40]}'::jsonb
$$;

-- Selo e marca são metadados públicos, capturados pelo servidor em mensagens
-- e relatórios. Nenhum identificador de conta é entregue ao cliente.
alter table public.named_alliance_chat add column generation int not null default 0,
 add column coward_until timestamptz;
create function wealth.chat_military_identity() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 select h.generation,h.military_coward_until into new.generation,new.coward_until from homes h
 where h.era=(select current_era from aeterna_private.world) and h.code=new.sender_code;
 new.generation:=coalesce(new.generation,0);return new;
end$$;
create trigger chat_military_identity before insert on public.named_alliance_chat for each row execute function wealth.chat_military_identity();
revoke all on function wealth.chat_military_identity() from public,anon,authenticated;

-- Leitura própria: contadores comportamentais factuais, sem bônus e sem
-- inventar pontuação psicológica. Resiliência = defesa solo realmente vencida.
create index military_history_home on wealth.military_participants(home_id,battle_id);
create function wealth.military_diary(w bigint) returns jsonb language sql stable set search_path=wealth,pg_temp as $$
 select jsonb_build_object(
 'honra',count(*) filter(where b.mode in ('attack','raid') and p.side='attack' and b.result->>'honorable'='true'),
 'covardia',count(*) filter(where b.mode in ('attack','raid') and p.side='attack' and b.result->>'honorable'='false'),
 'lealdade',count(*) filter(where not p.principal and b.mode in ('attack','raid')),
 'agressividade',count(*) filter(where p.side='attack' and p.principal and b.mode in ('attack','raid')),
 'resiliencia',count(*) filter(where p.side='defense' and p.principal and b.mode in ('attack','raid') and b.result->>'outcome'='defense' and jsonb_array_length(b.result#>'{defense_team,members}')=1))
 from military_participants p join military_battles b on p.battle_id=b.id
 where p.home_id=w and b.status='resolved' and b.era=(select current_era from aeterna_private.world)
$$;
revoke all on function wealth.military_diary(bigint) from public,anon,authenticated;

do $$
declare s text;
begin
 s:=pg_get_functiondef('wealth.military_configure(boolean)'::regprocedure);
 if strpos(s,'set military_enabled=enabled')=0 then raise exception 'Ativação militar incompatível';end if;
 execute replace(s,'set military_enabled=enabled','set military_enabled=$1');
 s:=pg_get_functiondef('wealth.queue_production(bigint,text,text,integer,timestamp with time zone)'::regprocedure);
 if strpos(s,'a.depot<4')=0 then raise exception 'Fila de armazém incompatível';end if;
 execute replace(s,'a.depot<4','a.depot<6');
 s:=pg_get_functiondef('public.military_context()'::regprocedure);
 if strpos(s,'''battles'',battles')=0 then raise exception 'Contexto militar incompatível';end if;
 execute replace(s,'''battles'',battles','''battles'',battles,''generation'',coalesce(h.generation,0),''code'',h.code,''diary'',wealth.military_diary(h.id)');
 s:=pg_get_functiondef('wealth.military_team(jsonb,text,boolean,boolean)'::regprocedure);
 execute replace(s,$old$'code',x.v->>'code'$old$,$new$'code',x.v->>'code','generation',coalesce((x.v->>'generation')::int,0)$new$);
 s:=pg_get_functiondef('public.named_alliance_room(jsonb)'::regprocedure);
 if strpos(s,'''sender'',x.sender_name')=0 then raise exception 'Chat incompatível';end if;
 execute replace(s,'''sender'',x.sender_name','''sender'',x.sender_name,''code'',x.sender_code,''generation'',x.generation,''coward_until'',x.coward_until');
 s:=pg_get_functiondef('public.military_rankings()'::regprocedure);
 s:=replace(s,'r.wins,r.losses,r.wins+r.losses battles','r.wins,r.losses,r.wins+r.losses battles,h.code,coalesce(h.generation,0) generation,h.military_coward_until coward_until');
 s:=replace(s,'left join aeterna_private.named_alliances g','left join wealth.homes h on h.owner_id=c.owner_id and h.era=(select current_era from aeterna_private.world) left join aeterna_private.named_alliances g');
 execute replace(s,'''name'',name,''historical''','''name'',name,''code'',code,''generation'',generation,''coward_until'',coward_until,''historical''');
 s:=pg_get_functiondef('public.military_public_feed()'::regprocedure);
 execute replace(s,'select actor_name,target_name,mode,ended_at,result->>''outcome'' outcome','select actor_name,target_name,mode,ended_at,result->>''outcome'' outcome,case when mode<>''alliance_duel'' then result#>''{attack_team,members,0,generation}'' end actor_generation,case when mode<>''alliance_duel'' then result#>''{defense_team,members,0,generation}'' end target_generation,case when result->>''honorable''=''false'' and ended_at+interval ''24 hours''>now() then ended_at+interval ''24 hours'' end coward_until');
 -- Exibir poder de honra real no mapa, jamais os pontos privados de ataque/defesa.
 s:=pg_get_functiondef('wealth.map_profile(wealth.homes,wealth.homes,integer)'::regprocedure);
 execute replace(s,'''generation'',z.generation','''power'', (wealth.military_snapshot(z.id)->>''power'')::bigint,''shield_active'',coalesce(wealth.military_protected(z.id)>now(),false),''generation'',z.generation');
end$$;

-- Perfil do Reino e mapa devem mostrar o mesmo poder usado no combate.
create or replace function public.world_profiles()
returns table(code text,traits jsonb,protection timestamptz,power integer)
language sql stable security definer set search_path='' as $$
 select c.chronicle_code,
 case when r.public_traits then (select jsonb_object_agg(k,v) from jsonb_each(case when jsonb_typeof(c.dados_json->'p22'->'traits')='object' then c.dados_json->'p22'->'traits' else '{}' end) e(k,v)
 where k=any(string_to_array('coragem compaixão ambição prudência lealdade astúcia mentiroso traidor manipulador impiedoso vingativo oportunista ganancioso corrupto intimidador egoísta',' ')) and jsonb_typeof(v)='number' and v>'0'::jsonb) end,
 aeterna_private.safe_until(c),
 coalesce(case when h.id is not null then (wealth.military_snapshot(h.id)->>'power')::integer
 when c.style in ('Bastião','Sombra','Sentinela','Arcanista') then
 (wealth.military_components(c.style,(select day from aeterna_private.calendar_at(now())),c.dados_json,'{}',1,'{}',0)->>'power')::integer end,0)
 from public.chronicles c left join aeterna_private.presence_rules r on r.code=c.chronicle_code
 left join wealth.homes h on h.owner_id=c.owner_id and h.code=c.chronicle_code and h.era=(select current_era from aeterna_private.world)
 where c.owner_id is not null and (select public.pin_ready())
$$;

-- Não ativa batalha nem muda a versão exigida em produção. A publicação tem
-- janela própria; manter war=false permanentemente para o motor legado.
commit;
