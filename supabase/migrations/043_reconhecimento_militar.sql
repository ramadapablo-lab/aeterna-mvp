begin;
set local lock_timeout='5s';
alter table wealth.military_battles add column recognition jsonb,add column attack_alliance_name text,add column defense_alliance_name text;

-- Identidade da conta, não da geração ou nome do personagem. Nenhum cliente escreve.
create table wealth.military_progress(
 owner_id uuid primary key,insignias bigint not null default 0 check(insignias>=0),
 gloria bigint not null default 0 check(gloria>=0),peak bigint not null default 0 check(peak>=insignias)
);
create table wealth.military_recognition(
 kind text not null check(kind in ('player','alliance')),subject text not null,opponent text not null,
 side text not null check(side in ('attack','defense')),outcome text not null check(outcome in ('win','loss')),
 recognized_at timestamptz not null,battle_id uuid not null references wealth.military_battles(id),
 primary key(kind,subject,opponent,side,outcome)
);
create table wealth.military_awards(
 battle_id uuid not null references wealth.military_battles(id),owner_id uuid not null,
 side text not null,result text not null check(result in ('win','loss')),delta int not null,gloria int not null check(gloria>=0),
 primary key(battle_id,owner_id)
);
create table wealth.military_rank(
 kind text not null check(kind in ('player','alliance')),subject text not null,name text not null,side text not null check(side in ('attack','defense')),
 wins bigint not null default 0,losses bigint not null default 0,primary key(kind,subject,side)
);
create index military_public_results on wealth.military_battles(era,ended_at desc) where status='resolved';
create index military_awards_owner on wealth.military_awards(owner_id,battle_id);
alter table wealth.military_progress enable row level security;
alter table wealth.military_recognition enable row level security;
alter table wealth.military_awards enable row level security;
alter table wealth.military_rank enable row level security;
revoke all on wealth.military_progress,wealth.military_recognition,wealth.military_awards,wealth.military_rank from public,anon,authenticated;

create function wealth.military_medals() returns jsonb language sql immutable set search_path='' as $$
 select '[{"threshold":100,"name":"Combatente"},{"threshold":250,"name":"Guerreiro"},{"threshold":500,"name":"Veterano"},{"threshold":1000,"name":"Comandante"},{"threshold":2500,"name":"Soberano da Guerra"},{"threshold":5000,"name":"Lenda de Aeterna"},{"threshold":15000,"name":"Senhor das Eras"},{"threshold":30000,"name":"Imortal da Guerra"}]'::jsonb
$$;
create function wealth.military_claim(k text,s text,o text,side_name text,outcome_name text,bid uuid,t timestamptz) returns boolean
language plpgsql set search_path=wealth,pg_temp as $$
declare n int;
begin
 if s is null or o is null then return false;end if;
 insert into military_recognition values(k,s,o,side_name,outcome_name,t,bid)
 on conflict(kind,subject,opponent,side,outcome) do update set recognized_at=excluded.recognized_at,battle_id=excluded.battle_id
 where military_recognition.recognized_at+make_interval(secs=>(military_rules()->>'ranking_window_seconds')::int)<=excluded.recognized_at;
 get diagnostics n=row_count;return n=1;
end$$;
create function wealth.military_rank_add(k text,s text,n text,side_name text,won boolean) returns void
language sql set search_path=wealth,pg_temp as $$
 insert into military_rank(kind,subject,name,side,wins,losses) values(k,s,n,side_name,won::int,(not won)::int)
 on conflict(kind,subject,side) do update set name=excluded.name,wins=military_rank.wins+excluded.wins,losses=military_rank.losses+excluded.losses
$$;
create function wealth.military_award(bid uuid,u uuid,side_name text,won boolean,amount int) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare current_balance bigint;actual int;gain int;
begin
 if exists(select from military_awards where battle_id=bid and owner_id=u) then return;end if;
 insert into military_progress(owner_id) values(u) on conflict do nothing;
 select insignias into strict current_balance from military_progress where owner_id=u for update;
 actual:=greatest(-current_balance,amount)::int;gain:=greatest(actual,0);
 insert into military_awards values(bid,u,side_name,case when won then 'win' else 'loss' end,actual,gain);
 update military_progress set insignias=insignias+actual,gloria=gloria+gain,peak=greatest(peak,insignias+actual) where owner_id=u;
end$$;

-- Cada batalha tem uma única aplicação, na mesma transação da resolução.
-- Primeira vitória reconhecida do principal (ou da aliança em duelo coletivo);
-- apoiadores ainda precisam de sua própria janela. Perdas só quando há vitória
-- reconhecida, com janela independente por adversário e lado.
create function wealth.military_recognize(bid uuid,t timestamptz) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare b military_battles;win_side text;lose_side text;wp uuid;lp uuid;wa uuid;la uuid;wn text;ln text;wc int;lc int;
 win_group boolean;lose_group boolean;group_win boolean:=false;player_win boolean:=false;player_op text;loser_op text;group_op text;
 x record;amount int;claimed boolean;won boolean;any_awards boolean:=false;reason text;
begin
 select * into strict b from military_battles where id=bid for update;
 if b.status<>'resolved' or b.recognition is not null then return;end if;
 win_side:=b.result->>'outcome';
 if exists(select from military_participants p join homes h on h.id=p.home_id where p.battle_id=bid and h.owner_id is null) then reason:='autonomous';
 elsif win_side='draw' then reason:='draw';
 elsif win_side='attack' and b.result->>'honorable'='false' then reason:='dishonorable';
 end if;
 if reason is not null then update military_battles set recognition=jsonb_build_object('reason',reason,'player',false,'alliance',false) where id=bid;return;end if;
 if win_side not in ('attack','defense') then raise exception 'Resultado militar inválido';end if;
 lose_side:=case when win_side='attack' then 'defense' else 'attack' end;
 select h.owner_id into strict wp from military_participants p join homes h on h.id=p.home_id where p.battle_id=bid and p.side=win_side and p.principal;
 select h.owner_id into strict lp from military_participants p join homes h on h.id=p.home_id where p.battle_id=bid and p.side=lose_side and p.principal;
 select count(*) into wc from military_participants where battle_id=bid and side=win_side;
 select count(*) into lc from military_participants where battle_id=bid and side=lose_side;
 if win_side='attack' then wa:=b.attack_alliance;la:=b.defense_alliance;wn:=b.attack_alliance_name;ln:=b.defense_alliance_name;
 else wa:=b.defense_alliance;la:=b.attack_alliance;wn:=b.defense_alliance_name;ln:=b.attack_alliance_name;end if;
 win_group:=wa is not null and (wc>1 or b.mode='alliance_duel');
 lose_group:=la is not null and (lc>1 or b.mode='alliance_duel');
 if b.mode='alliance_duel' then wn:=case when win_side='attack' then b.actor_name else b.target_name end;ln:=case when win_side='attack' then b.target_name else b.actor_name end;end if;
 player_op:=case when b.mode='alliance_duel' then 'a:'||la::text else 'p:'||lp::text end;
 loser_op:=case when b.mode='alliance_duel' then 'a:'||wa::text else 'p:'||wp::text end;
 group_op:=case when la is not null then 'a:'||la::text else 'p:'||lp::text end;
 if win_group then
   group_win:=military_claim('alliance',wa::text,group_op,win_side,'win',bid,t);
   if group_win then perform military_rank_add('alliance',wa::text,coalesce(wn,'Aliança histórica'),win_side,true);end if;
 end if;
 if b.mode='alliance_duel' then player_win:=group_win;
 elsif win_group and not group_win then player_win:=false;
 else player_win:=military_claim('player',wp::text,player_op,win_side,'win',bid,t);end if;
 -- Um coletivo não pode repetir a mesma vitória por troca de iniciador.
 if win_group and not group_win then player_win:=false;end if;
 if player_win then
   for x in select p.side,p.principal,h.owner_id,coalesce(c.player_name,h.nickname) name from military_participants p
     join homes h on h.id=p.home_id left join public.chronicles c on c.owner_id=h.owner_id and c.chronicle_code=h.code where p.battle_id=bid
   loop
     won:=x.side=win_side;
     if won then
       claimed:=case when x.principal and b.mode<>'alliance_duel' then true
         else military_claim('player',x.owner_id::text,player_op,x.side,'win',bid,t) end;
       amount:=case when b.mode in ('duel','alliance_duel') then 5
         when x.side='attack' and not x.principal then 1
         when x.side='defense' and not x.principal then 2
         when x.side='attack' and b.mode='raid' then 2
         when x.side='attack' and wc>1 then 3
         when x.side='attack' then 5
         when b.mode='raid' then 5 else 7 end;
     else
       claimed:=military_claim('player',x.owner_id::text,loser_op,x.side,'loss',bid,t);
       amount:=case when x.side='attack' then -3 else -1 end;
     end if;
     if claimed then
       perform military_award(bid,x.owner_id,x.side,won,amount);
       perform military_rank_add('player',x.owner_id::text,x.name,x.side,won);any_awards:=true;
     end if;
   end loop;
 end if;
 if lose_group and (player_win or group_win) and military_claim('alliance',la::text,case when wa is not null then 'a:'||wa::text else 'p:'||wp::text end,lose_side,'loss',bid,t) then
   perform military_rank_add('alliance',la::text,coalesce(ln,'Aliança histórica'),lose_side,false);
 end if;
 update military_battles set recognition=jsonb_build_object('reason',case when player_win or group_win then 'recognized' else 'window' end,'player',any_awards,'alliance',group_win) where id=bid;
end$$;

-- Identidade e nomes da aliança capturados na declaração, inclusive se ela
-- posteriormente mudar de nome ou desaparecer. Duelos já possuem IDs e nomes.
create function wealth.military_capture_alliances() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 if new.mode in ('attack','raid') then
   select g.id,g.name into new.attack_alliance,new.attack_alliance_name from aeterna_private.named_alliances g
   join aeterna_private.named_alliance_members m on m.alliance_id=g.id join homes h on h.code=m.code and h.era=m.era where h.id=new.actor and g.era=new.era;
   select g.id,g.name into new.defense_alliance,new.defense_alliance_name from aeterna_private.named_alliances g
   join aeterna_private.named_alliance_members m on m.alliance_id=g.id join homes h on h.code=m.code and h.era=m.era where h.id=new.target and g.era=new.era;
 elsif new.mode='alliance_duel' then new.attack_alliance_name:=new.actor_name;new.defense_alliance_name:=new.target_name;end if;
 return new;
end$$;
create trigger military_capture_alliances before insert on wealth.military_battles for each row execute function wealth.military_capture_alliances();

do $$
declare s text;
begin
 s:=pg_get_functiondef('wealth.military_resolve_due(timestamp with time zone)'::regprocedure);
 if strpos(s,'loot=loot_report where id=b.id;')=0 then raise exception 'Resolução incompatível';end if;
 execute replace(s,'loot=loot_report where id=b.id;','loot=loot_report where id=b.id; perform military_recognize(b.id,t);');
 s:=pg_get_functiondef('public.military_reports()'::regprocedure);
 if strpos(s,'b.arena,b.result')=0 then raise exception 'Relatórios incompatíveis';end if;
 execute replace(s,'b.arena,b.result','b.arena,b.recognition,(select jsonb_build_object(''delta'',aw.delta,''gloria'',aw.gloria,''result'',aw.result) from wealth.military_awards aw where aw.battle_id=b.id and aw.owner_id=auth.uid()) as reward,b.result');
end$$;

create function public.military_rewards_self() returns jsonb language plpgsql security definer set search_path='' as $$
declare p wealth.military_progress;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into p from wealth.military_progress where owner_id=auth.uid();
 return jsonb_build_object('insignias',coalesce(p.insignias,0),'gloria',coalesce(p.gloria,0),'medals',coalesce((select jsonb_agg(v order by (v->>'threshold')::int) from jsonb_array_elements(wealth.military_medals()) v where (v->>'threshold')::int<=coalesce(p.peak,0)),'[]'),'milestones',wealth.military_medals());
end$$;

create function public.military_rankings() returns jsonb language plpgsql security definer set search_path='' as $$
declare output jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 with ranked as (
 select r.kind,r.side,r.subject,coalesce(c.player_name,g.name,r.name) name,
 (r.kind='alliance' and g.id is null) historical,r.wins,r.losses,r.wins+r.losses battles,
 round(100.0*r.wins/nullif(r.wins+r.losses,0),1) success,
 row_number() over(partition by r.kind,r.side order by r.wins desc,r.losses asc,r.subject) position
 from wealth.military_rank r left join public.chronicles c on r.kind='player' and c.owner_id=r.subject::uuid
 left join aeterna_private.named_alliances g on r.kind='alliance' and g.id=r.subject::uuid
 ), payload as (
 select kind,side, jsonb_agg(jsonb_build_object('name',name,'historical',historical,'wins',wins,'losses',losses,'battles',battles,'success',success,'position',position) order by position) rows
 from ranked where position<=100 group by kind,side)
 select jsonb_build_object('alliance_attack',coalesce((select rows from payload where kind='alliance' and side='attack'),'[]'),
 'alliance_defense',coalesce((select rows from payload where kind='alliance' and side='defense'),'[]'),
 'player_attack',coalesce((select rows from payload where kind='player' and side='attack'),'[]'),
 'player_defense',coalesce((select rows from payload where kind='player' and side='defense'),'[]')) into output;
 return output;
end$$;

-- Resultado público apenas, não expõe estoque, saldo, pontos nem integrantes.
create function public.military_public_feed() returns jsonb language plpgsql security definer set search_path='' as $$
declare output jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select coalesce(jsonb_agg(to_jsonb(q) order by ended_at desc),'[]') into output from (
 select actor_name,target_name,mode,ended_at,result->>'outcome' outcome from wealth.military_battles where status='resolved'
 and era=(select current_era from aeterna_private.world) order by ended_at desc,id limit 30) q;
 return output;
end$$;

do $$
declare s text;
begin
 s:=pg_get_functiondef('public.military_context()'::regprocedure);
 execute replace(s,'''battles'',battles','''battles'',battles,''rewards'',public.military_rewards_self()');
 s:=pg_get_functiondef('wealth.map_profile(wealth.homes,wealth.homes,integer)'::regprocedure);
 execute replace(s,'''duel_blocked'',z.duel_blocked','''coward_until'',case when z.military_coward_until>now() then z.military_coward_until end,''duel_blocked'',z.duel_blocked');
end$$;
revoke all on function wealth.military_medals(),wealth.military_claim(text,text,text,text,text,uuid,timestamptz),wealth.military_rank_add(text,text,text,text,boolean),wealth.military_award(uuid,uuid,text,boolean,int),wealth.military_recognize(uuid,timestamptz),wealth.military_capture_alliances() from public,anon,authenticated;
revoke all on function public.military_rewards_self(),public.military_rankings(),public.military_public_feed() from public,anon;
grant execute on function public.military_rewards_self(),public.military_rankings(),public.military_public_feed() to authenticated;
commit;
