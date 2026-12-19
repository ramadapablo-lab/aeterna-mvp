begin;
set local lock_timeout='5s';

-- Reserva privada: continua ativa mesmo se o relógio zerar. B2 fará resolução
-- e liberação atomicamente. Nenhuma RPC de declaração pública nesta migração.
alter table wealth.homes add column military_shield_cancelled_at timestamptz;
create table wealth.military_battles(
 id uuid primary key default gen_random_uuid(),era int not null,mode text not null check(mode in ('attack','raid')),
 grouped boolean not null,actor bigint not null references wealth.homes(id),target bigint not null references wealth.homes(id),
 actor_name text not null,target_name text not null,declared_at timestamptz not null,deadline timestamptz not null,
 status text not null default 'preparing' check(status in ('preparing','cancelled','resolved')),
 ended_at timestamptz,version text not null,attack_allies jsonb not null,defense_allies jsonb not null,
 target_stock jsonb not null,excluded_trips jsonb not null,
 check(actor<>target and deadline>declared_at)
);
create index military_battles_due on wealth.military_battles(deadline) where status='preparing';
create index military_battles_cancel on wealth.military_battles(actor,target,ended_at desc) where status='cancelled';
create table wealth.military_participants(
 battle_id uuid not null references wealth.military_battles(id),home_id bigint not null references wealth.homes(id),
 code text not null,side text not null check(side in ('attack','defense')),principal boolean not null,
 active boolean not null default true,joined_at timestamptz not null,snapshot jsonb not null,
 primary key(battle_id,home_id)
);
create unique index military_one_active on wealth.military_participants(home_id) where active;
create index military_active_code on wealth.military_participants(code) where active;
alter table wealth.military_battles enable row level security;
alter table wealth.military_participants enable row level security;
revoke all on wealth.military_battles,wealth.military_participants from public,anon,authenticated;

-- Registro de proteção recíproca de ex-aliados. Não altera o chat.
create table wealth.military_ex_allies(
 era int not null,code_a text not null,code_b text not null,until_at timestamptz not null,
 primary key(era,code_a,code_b),check(code_a<code_b)
);
alter table wealth.military_ex_allies enable row level security;
revoke all on wealth.military_ex_allies from public,anon,authenticated;

create function wealth.military_ex_member() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 insert into military_ex_allies(era,code_a,code_b,until_at)
 select old.era,least(old.code,m.code),greatest(old.code,m.code),clock_timestamp()+interval '6 hours'
 from aeterna_private.named_alliance_members m where m.alliance_id=old.alliance_id and m.code<>old.code
 on conflict(era,code_a,code_b) do update set until_at=greatest(military_ex_allies.until_at,excluded.until_at);
 return old;
end$$;
create trigger military_ex_member before delete on aeterna_private.named_alliance_members for each row execute function wealth.military_ex_member();
-- Na dissolução, registrar todos os pares antes do cascade dos membros.
create function wealth.military_ex_alliance() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 insert into military_ex_allies(era,code_a,code_b,until_at)
 select old.era,a.code,b.code,clock_timestamp()+interval '6 hours'
 from aeterna_private.named_alliance_members a join aeterna_private.named_alliance_members b
 on a.alliance_id=b.alliance_id and a.code<b.code where a.alliance_id=old.id
 on conflict(era,code_a,code_b) do update set until_at=greatest(military_ex_allies.until_at,excluded.until_at);
 return old;
end$$;
create trigger military_ex_alliance before delete on aeterna_private.named_alliances for each row execute function wealth.military_ex_alliance();


create function wealth.military_locked(code_name text) returns boolean
language sql stable set search_path=wealth,pg_temp as $$
 select exists(select from military_participants p join military_battles b on b.id=p.battle_id
   where p.code=code_name and p.active and b.era=(select current_era from aeterna_private.world))
$$;
create function wealth.military_guard() returns void language plpgsql set search_path=wealth,pg_temp as $$
begin
 -- Compartilhado para ações normais; declaração, cancelamento e reforço usam
 -- exclusivo antes de bloquear linhas de jogador/habitat.
 perform pg_advisory_xact_lock_shared(7283120);
 if exists(select from public.chronicles c where c.owner_id=auth.uid() and military_locked(c.chronicle_code))
 then raise exception 'EM_COMBATE';end if;
end$$;
create function wealth.military_guard_chronicle() returns trigger
language plpgsql set search_path=wealth,pg_temp as $$
begin
 if old.owner_id is not null and new.owner_id=old.owner_id and old.dados_json is distinct from new.dados_json
 and military_locked(old.chronicle_code) then raise exception 'EM_COMBATE';end if;
 return new;
end$$;
create trigger military_guard_chronicle before update on public.chronicles for each row execute function wealth.military_guard_chronicle();

create function wealth.military_allies(e int,code_name text) returns jsonb language sql stable set search_path=wealth,pg_temp as $$
 select coalesce(jsonb_agg(m.code order by m.code),'[]'::jsonb) from aeterna_private.named_alliance_members a
 join aeterna_private.named_alliance_members m on m.alliance_id=a.alliance_id and m.era=a.era
 where a.era=e and a.code=code_name and m.code<>code_name
$$;
create function wealth.military_protected(w bigint) returns timestamptz language sql stable set search_path=wealth,pg_temp as $$
 select greatest(h.shield,case when military_shield_cancelled_at is null then protection(h.id) end) from homes h where h.id=w
$$;
create function wealth.military_drop_shield(w bigint,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
begin
 update homes set shield=null,military_shield_cancelled_at=t,revision=revision+1 where id=w;
 update public.chronicles c set dados_json=c.dados_json||'{"shieldExpiresAt":0,"shieldDays":0,"autoProtHours":0}'::jsonb,
 last_seen=greatest(clock_timestamp(),last_seen+interval '1 millisecond')
 from homes h where h.id=w and h.owner_id=c.owner_id and h.code=c.chronicle_code
 and (coalesce((c.dados_json->>'shieldExpiresAt')::bigint,0)>0 or coalesce((c.dados_json->>'shieldDays')::int,0)>0 or coalesce((c.dados_json->>'autoProtHours')::int,0)>0);
end$$;

-- Reutiliza canal RLS existente; o cliente atualizado distingue o tipo de alerta.
alter table public.wealth_signal add column if not exists kind text not null default 'raven';
alter table public.wealth_signal add column if not exists military_battle uuid;
create function wealth.military_notify(bid uuid,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare b military_battles;
begin
 select * into strict b from military_battles where id=bid;
 insert into public.wealth_signal(recipient,at,kind,military_battle)
 select distinct z.owner_id,t,'military',bid from homes z
 where z.era=b.era and z.owner_id is not null and (z.id in (b.actor,b.target)
   or b.attack_allies ? z.code or b.defense_allies ? z.code);
end$$;

create function wealth.military_declare(actor_id bigint,target_id bigint,mode_name text,grouped_attack boolean,t timestamptz)
returns uuid language plpgsql set search_path=wealth,pg_temp as $$
declare a homes;b homes;cal record;bid uuid;asnap jsonb;bsnap jsonb;aa jsonb;ba jsonb;
begin
 if actor_id=target_id or grouped_attack is null or mode_name is null or mode_name not in ('attack','raid') then raise exception 'Ataque inválido';end if;
 perform pg_advisory_xact_lock(7283120);
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 select * into strict cal from aeterna_private.calendar_at(t);
 if cal.era is distinct from (select current_era from aeterna_private.world) or cal.day not between 6 and 60 then raise exception 'Fase protegida';end if;
 perform 1 from public.chronicles c join homes h on h.owner_id=c.owner_id and h.code=c.chronicle_code where h.id in (actor_id,target_id) order by h.id for update of c;
 perform resolve(t);
 perform 1 from homes where id in (actor_id,target_id) order by id for update;
 select * into strict a from homes where id=actor_id and era=cal.era and owner_id is not null;
 select * into strict b from homes where id=target_id and era=cal.era;
 if not exists(select from public.chronicles c where c.owner_id=a.owner_id and c.chronicle_code=a.code and not c.is_eternal and not c.is_divo)
 or (b.owner_id is not null and not exists(select from public.chronicles c where c.owner_id=b.owner_id and c.chronicle_code=b.code and not c.is_eternal and not c.is_divo))
 or (b.owner_id is null and not exists(select from aeterna_private.autonomous_agents x where x.code=b.code and x.active)) then raise exception 'Personagem indisponível';end if;
 if military_locked(a.code) or military_locked(b.code) then raise exception 'EM_COMBATE';end if;
 if military_protected(b.id)>t then raise exception 'Alvo protegido';end if;
 aa:=military_allies(cal.era,a.code);ba:=military_allies(cal.era,b.code);
 if aa ? b.code or ba ? a.code or exists(select from military_ex_allies where era=cal.era
   and code_a=least(a.code,b.code) and code_b=greatest(a.code,b.code) and until_at>t)
 then raise exception 'Aliado protegido';end if;
 if exists(select from military_battles where actor=a.id and target=b.id and status='cancelled'
   and ended_at+make_interval(secs=>(military_rules()->>'cancel_attack_seconds')::int)>t) then raise exception 'Aguarde antes de atacar novamente';end if;
 if grouped_attack and jsonb_array_length(aa)=0 then raise exception 'Ataque coletivo exige aliança';end if;
 asnap:=military_snapshot(a.id);bsnap:=military_snapshot(b.id);
 perform military_drop_shield(a.id,t);
 insert into military_battles(era,mode,grouped,actor,target,actor_name,target_name,declared_at,deadline,version,attack_allies,defense_allies,target_stock,excluded_trips)
 values(cal.era,mode_name,grouped_attack,a.id,b.id,coalesce((select player_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code),a.nickname),coalesce((select player_name from public.chronicles where owner_id=b.owner_id and chronicle_code=b.code),b.nickname),t,
   t+make_interval(secs=>(military_rules()->>'attack_seconds')::int),military_rules()->>'version',
   case when grouped_attack then aa else '[]'::jsonb end,ba,
   (select coalesce(jsonb_object_agg(item,jsonb_build_object('qty',qty,'free',free_qty(b.id,item))),'{}') from stock where h=b.id),
   (select coalesce(jsonb_agg(id),'[]') from trips where h=b.id))
 returning id into bid;
 insert into military_participants(battle_id,home_id,code,side,principal,joined_at,snapshot)
 values(bid,a.id,a.code,'attack',true,t,asnap),(bid,b.id,b.code,'defense',true,t,bsnap);
 perform military_notify(bid,t);return bid;
end$$;

create function wealth.military_reinforce(bid uuid,w bigint,side_name text,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare b military_battles;a homes;principal_home homes;eligible jsonb;sn jsonb;
begin
 if side_name is null or side_name not in ('attack','defense') then raise exception 'Lado inválido';end if;
 perform pg_advisory_xact_lock(7283120);perform 1 from aeterna_private.world for share;perform pg_advisory_xact_lock(201955);
 select * into strict b from military_battles where id=bid and era=(select current_era from aeterna_private.world) for update;
 if b.status<>'preparing' or t>=b.deadline then raise exception 'Preparação encerrada';end if;
 perform 1 from public.chronicles c join homes h on h.owner_id=c.owner_id and h.code=c.chronicle_code where h.id=w for update of c;
 select * into strict a from homes where id=w and era=b.era and owner_id is not null for update;
 if not exists(select from public.chronicles c where c.owner_id=a.owner_id and c.chronicle_code=a.code and not c.is_eternal and not c.is_divo) then raise exception 'Personagem indisponível';end if;
 if military_locked(a.code) then raise exception 'EM_COMBATE';end if;
 eligible:=case when side_name='attack' then b.attack_allies else b.defense_allies end;
 select * into strict principal_home from homes where id=case when side_name='attack' then b.actor else b.target end;
 if not (eligible ? a.code) or not (military_allies(b.era,principal_home.code) ? a.code)
 or (select count(*) from military_participants where battle_id=bid and side=side_name)>=4 then raise exception 'Reforço indisponível';end if;
 if exists(select from military_participants p where p.battle_id=bid and p.side<>side_name and
   (military_allies(b.era,a.code) ? p.code or exists(select from military_ex_allies q where q.era=b.era and q.code_a=least(a.code,p.code) and q.code_b=greatest(a.code,p.code) and q.until_at>t))) then raise exception 'Aliado protegido';end if;
 sn:=military_snapshot(a.id);
 if side_name='attack' then perform military_drop_shield(a.id,t);end if;
 insert into military_participants(battle_id,home_id,code,side,principal,joined_at,snapshot)
 values(bid,a.id,a.code,side_name,false,t,sn);
end$$;

create function wealth.military_cancel(bid uuid,w bigint,t timestamptz) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare b military_battles;
begin
 perform pg_advisory_xact_lock(7283120);
 select * into strict b from military_battles where id=bid for update;
 if b.actor<>w or b.status<>'preparing' or t>=b.deadline then raise exception 'Cancelamento indisponível';end if;
 update military_battles set status='cancelled',ended_at=t where id=bid;
 update military_participants set active=false where battle_id=bid;
 perform military_notify(bid,t);
end$$;
revoke all on function wealth.military_ex_member(),wealth.military_ex_alliance(),wealth.military_locked(text),wealth.military_guard(),
 wealth.military_guard_chronicle(),wealth.military_allies(int,text),wealth.military_protected(bigint),
 wealth.military_drop_shield(bigint,timestamptz),wealth.military_notify(uuid,timestamptz),
 wealth.military_declare(bigint,bigint,text,boolean,timestamptz),wealth.military_reinforce(uuid,bigint,text,timestamptz),
 wealth.military_cancel(uuid,bigint,timestamptz) from public,anon,authenticated;

-- Protege as vias existentes sem reimplementar a economia. A função de guarda
-- usa o mesmo lock dos preparativos. O trigger cobre gravações de outras RPCs.
do $$
declare s text;
begin
 s:=pg_get_functiondef('public.save_world(jsonb,timestamp with time zone,integer)'::regprocedure);
 if strpos(s,'perform aeterna_private.gate(''save'',snapshot);')=0 then raise exception 'save_world incompatível';end if;
 execute replace(s,'perform aeterna_private.gate(''save'',snapshot);','perform aeterna_private.gate(''save'',snapshot); perform wealth.military_guard();');
 s:=pg_get_functiondef('public.recharge_activity(jsonb)'::regprocedure);
 if strpos(s,'perform aeterna_private.gate(''wealth'');')=0 then raise exception 'recharge_activity incompatível';end if;
 execute replace(s,'perform aeterna_private.gate(''wealth'');','perform aeterna_private.gate(''wealth''); perform wealth.military_guard();');
 s:=pg_get_functiondef('public.riches(jsonb)'::regprocedure);
 if strpos(s,'perform aeterna_private.gate(''wealth'');')=0 then raise exception 'riches incompatível';end if;
 execute replace(s,'perform aeterna_private.gate(''wealth'');','perform aeterna_private.gate(''wealth''); if act is distinct from ''read'' then perform wealth.military_guard(); end if;');
 s:=pg_get_functiondef('public.named_alliance_room(jsonb)'::regprocedure);
 if strpos(s,'perform aeterna_private.gate(''partner'');')=0 then raise exception 'named_alliance_room incompatível';end if;
 s:=replace(s,'perform aeterna_private.gate(''partner'');','perform aeterna_private.gate(''partner''); if op<>''send'' then perform wealth.military_guard(); end if;');
 s:=replace(s,'delete from aeterna_private.partners p where p.era=cal.era and ((p.actor=target_player',
 'if wealth.military_locked(target_player) then raise exception ''EM_COMBATE'';end if; delete from aeterna_private.partners p where p.era=cal.era and ((p.actor=target_player');
 s:=replace(s,'delete from aeterna_private.partners p where p.era=cal.era and p.actor in',
 'if exists(select from aeterna_private.named_alliance_members m where m.alliance_id=g.id and wealth.military_locked(m.code)) then raise exception ''EM_COMBATE'';end if; delete from aeterna_private.partners p where p.era=cal.era and p.actor in');
 execute s;
end$$;

-- Somente contexto de alerta para os envolvidos e aliados elegíveis;
-- nunca devolve estoque ou snapshots. Sem opção de atacar nesta RPC.
create function public.military_status() returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.chronicles; result jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict c from public.chronicles where owner_id=auth.uid();
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'actor',b.actor_name,'target',b.target_name,'mode',b.mode,'grouped',b.grouped,'deadline',b.deadline,
 'role',case when p.principal and p.side='defense' then 'defender' when p.principal then 'attacker' when p.active then 'support'
 when b.defense_allies ? c.chronicle_code then 'defense_ally' else 'attack_ally' end,'locked',coalesce(p.active,false)) order by b.deadline),'[]') into result
 from wealth.military_battles b left join wealth.military_participants p on p.battle_id=b.id and p.code=c.chronicle_code and p.active
 where b.era=(select current_era from aeterna_private.world) and b.status='preparing'
 and (p.active or (b.deadline>clock_timestamp() and (b.defense_allies ? c.chronicle_code or b.attack_allies ? c.chronicle_code)));
 return result;
end$$;
revoke all on function public.military_status() from public,anon;
grant execute on function public.military_status() to authenticated;
commit;
