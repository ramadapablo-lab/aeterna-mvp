begin;
set local lock_timeout='5s';

alter table wealth.homes add column generation int not null default 0 check(generation>=0),
 add column inherited_attack bigint not null default 0 check(inherited_attack>=0),
 add column inherited_defense bigint not null default 0 check(inherited_defense>=0);
alter table aeterna_private.named_alliance_members add column joined_at timestamptz not null default now();
create table wealth.existence_history(
 home_id bigint not null references wealth.homes(id), generation int not null,
 from_era int not null, from_code text not null, from_name text not null, from_people text not null, from_style text not null,
 to_era int not null, to_code text not null, attack bigint not null, defense bigint not null,
 primary key(home_id,generation), unique(to_era,to_code)
);
alter table wealth.existence_history enable row level security;
revoke all on wealth.existence_history from public,anon,authenticated;

-- Reutiliza o identificador patrimonial: estoque, instalações, carroças,
-- depósito, produção, escudos e ouro continuam ligados ao mesmo patrimônio.
create function wealth.inherit_home(w bigint,new_era int,new_code text,new_people text,new_style text,new_name text)
returns void language plpgsql set search_path=wealth,pg_temp as $$
declare h homes; p jsonb; a bigint; d bigint;
begin
 select * into strict h from homes where id=w for update;
 if h.era>=new_era then raise exception 'INVALID_INHERITANCE';end if;
 if exists(select from military_participants where home_id=w and active) then raise exception 'EM_COMBATE';end if;
 p:=military_components(h.style,60,'{}','{}',1,'{}',0,h.inherited_attack,h.inherited_defense);
 a:=(p->>'permanent_attack')::bigint/2;
 d:=(p->>'permanent_defense')::bigint*60/100;
 insert into existence_history values(w,h.generation+1,h.era,h.code,h.nickname,h.people,h.style,new_era,new_code,a,d);
 -- Chaves de atividades são únicas POR existência; não repetir a conversão histórica.
 update reward_grants set event='era:'||h.era||':'||event
 where reward_grants.h=w and event not like 'era:%' and event not in ('conversao_20261218','distribuicao_20261218');
 update homes set era=new_era,code=new_code,people=new_people,style=new_style,nickname=new_name,
 generation=h.generation+1,inherited_attack=a,inherited_defense=d,revision=revision+1 where id=w;
end$$;

-- A nova crônica é validada normalmente ANTES do INSERT. Só dados do
-- finalista persistido podem gerar herança. Repetição não duplica a transferência.
create function wealth.transcend_on_birth() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
declare f record; h homes; e int; oldj jsonb; k text; p jsonb;
begin
 if new.owner_id is null then return new;end if;
 select current_era into e from aeterna_private.world;
 select * into f from aeterna_private.finalists where owner_id=new.owner_id and era<e order by era desc limit 1;
 if not found then return new;end if;
 perform pg_advisory_xact_lock(201955);
 select * into h from homes where owner_id=new.owner_id and era=f.era and code=f.code for update;
 oldj:=coalesce(f.record->'dados_json','{}');
 -- Pioneiro é uma estreia, não um prêmio recorrente de Transcendência.
 new.steps:=0;new.dados_json:=jsonb_set(new.dados_json,'{steps}','0');
 if h.id is null then
   insert into homes(era,code,owner_id,people,style,nickname)
   values(f.era,f.code,new.owner_id,coalesce(f.record->>'creature_id',new.creature_id),coalesce(f.record->>'style',new.style),coalesce(f.record->>'player_name',new.player_name)) returning * into h;
 end if;
 -- O estilo e o nome finais vêm da crônica, inclusive edições autorizadas.
 update homes set style=coalesce(f.record->>'style',h.style),nickname=coalesce(f.record->>'player_name',h.nickname),
 people=coalesce(f.record->>'creature_id',h.people) where id=h.id;
 perform inherit_home(h.id,e,new.chronicle_code,new.creature_id,new.style,new.player_name);
 foreach k in array array['runeInventory','equippedRunes','chestItems','shieldExpiresAt','shieldDays','autoProtHours','galaSkinEquipped'] loop
   if oldj ? k then new.dados_json:=jsonb_set(new.dados_json,array[k],oldj->k,true);end if;
 end loop;
 return new;
end$$;
create trigger transcend_birth before insert on public.chronicles for each row execute function wealth.transcend_on_birth();

-- Escolhe o remanescente mais poderoso; antiguidade e código desempatarão.
create function wealth.depart_alliance(e int,code_in text) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare g aeterna_private.named_alliances; next_code text; n text;
begin
 perform pg_advisory_xact_lock(7283103);
 select a.* into g from aeterna_private.named_alliances a join aeterna_private.named_alliance_members m
 on m.alliance_id=a.id where m.era=e and m.code=code_in;
 if g.id is null then return;end if;
 delete from aeterna_private.partners where era=e and (actor=code_in or target=code_in);
 delete from aeterna_private.named_alliance_members where era=e and code=code_in;
 if not exists(select from aeterna_private.named_alliance_members where alliance_id=g.id) then
   delete from aeterna_private.named_alliances where id=g.id;return;
 end if;
 if g.leader_code=code_in then
   select m.code into next_code from aeterna_private.named_alliance_members m
   join public.chronicles c on c.chronicle_code=m.code
   left join homes h on h.era=e and h.code=m.code
   where m.alliance_id=g.id and c.owner_id is not null
   order by case when h.id is not null then (military_snapshot(h.id)->>'power')::bigint
   else (military_components(c.style,60,'{}','{}',1,'{}',0)->>'power')::bigint end desc,m.joined_at,m.code limit 1;
   if next_code is null then delete from aeterna_private.named_alliances where id=g.id;return;end if;
   update aeterna_private.named_alliances set leader_code=next_code where id=g.id;
   delete from aeterna_private.named_alliance_invites where alliance_id=g.id;
   select player_name into n from public.chronicles where chronicle_code=next_code;
   insert into public.named_alliance_chat(alliance_id,sender_code,sender_name,body)
   values(g.id,'arauto','Arauto',left(coalesce(n,next_code)||' assumiu a liderança da aliança.',300));
 end if;
end$$;

-- O relógio global leva todos ao Arrebatamento no mesmo dia.
-- Dissolve diretamente os grupos da Era, sem apagar seu ranking histórico.
create function wealth.close_era_alliances(e int) returns void language plpgsql set search_path=wealth,pg_temp as $$
begin
 if not exists(select from aeterna_private.named_alliances where era=e) then return;end if;
 perform pg_advisory_xact_lock(7283103);
 delete from aeterna_private.partners where era=e;
 delete from aeterna_private.named_alliances where era=e;
end$$;
create function wealth.depart_at_rapture() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 if old.real_day<61 and new.real_day>=61 then
   perform depart_alliance((select current_era from aeterna_private.world),new.chronicle_code);
 end if;
 return new;
end$$;
create trigger rapture_departure after update of real_day on public.chronicles for each row execute function wealth.depart_at_rapture();

-- Autônomos atravessam a Era mantendo a mesma propriedade, nunca finalistas.
create function wealth.inherit_bots(e int) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare x record;
begin
 for x in select distinct on (h.code) h.id,b.code,b.persona,b.style,b.name
 from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active
 where h.owner_id is null and h.era<e and not exists(select from homes n where n.era=e and n.code=b.code)
 order by h.code,h.era desc loop
   perform inherit_home(x.id,e,x.code,x.persona,x.style,x.name);
 end loop;
end$$;

do $$
declare s text;
begin
 s:=pg_get_functiondef('wealth.military_snapshot(bigint)'::regprocedure);
 if strpos(s,'a.home,fortlevels,decor)')=0 then raise exception 'Snapshot incompatível';end if;
 execute replace(replace(s,'a.home,fortlevels,decor)','a.home,fortlevels,decor,a.inherited_attack,a.inherited_defense)'),'''code'',a.code','''code'',a.code,''generation'',a.generation');
 s:=pg_get_functiondef('wealth.sync_homes(integer)'::regprocedure);
 execute replace(s,'insert into homes(era,code,people,style,nickname)','perform inherit_bots(e); insert into homes(era,code,people,style,nickname)');
 s:=pg_get_functiondef('aeterna_private.roll_world()'::regprocedure);
 if strpos(s,'while e<target loop')=0 then raise exception 'Encerramento incompatível';end if;
 s:=replace(s,'if (select current_era from aeterna_private.world)>=target then return; end if;',
 'if (select current_era from aeterna_private.world)>=target then
   if (select day from aeterna_private.calendar_at(now()))>=61 and exists(select from aeterna_private.named_alliances where era=target) then
     perform 1 from aeterna_private.world for share; perform wealth.close_era_alliances(target);
   end if; return; end if;');
 s:=replace(s,'while e<target loop','while e<target loop
   perform wealth.close_era_alliances(e);
   update wealth.military_battles set status=''cancelled'',ended_at=clock_timestamp() where era=e and status=''preparing'';
   update wealth.military_participants p set active=false from wealth.military_battles b where p.battle_id=b.id and b.era=e and p.active;');
 execute s;
 s:=pg_get_functiondef('public.save_world(jsonb,timestamp with time zone,integer)'::regprocedure);
 if strpos(s,'result:=aeterna_private.save_chronicle(base,expected);')=0 then raise exception 'Salvamento incompatível';end if;
 execute replace(s,'result:=aeterna_private.save_chronicle(base,expected);','result:=aeterna_private.save_chronicle(base,expected);
 if expected is null and exists(select from wealth.homes where era=e and owner_id=auth.uid() and generation>0) then
   select dados_json into snapshot from public.chronicles where owner_id=auth.uid();
   result:=result||jsonb_build_object(''transcended'',true,''pioneer'',false,''chestItems'',snapshot->''chestItems'',''shieldExpiresAt'',snapshot->''shieldExpiresAt'',''shieldDays'',snapshot->''shieldDays'',''autoProtHours'',snapshot->''autoProtHours'',''galaSkinEquipped'',snapshot->''galaSkinEquipped'');
 end if;');
 s:=pg_get_functiondef('wealth.map_profile(wealth.homes,wealth.homes,integer)'::regprocedure);
 execute replace(s,'''duel_blocked'',z.duel_blocked','''generation'',z.generation,''duel_blocked'',z.duel_blocked');
end$$;

create function public.existence_history(code_in text) returns jsonb language sql stable security definer set search_path='' as $$
 select case when auth.uid() is not null and public.pin_ready() then
 coalesce((select jsonb_build_object('generation',h.generation,'history',
 coalesce((select jsonb_agg(jsonb_build_object('generation',x.generation,'era',x.from_era,'code',x.from_code,'name',x.from_name,'people',x.from_people,'style',x.from_style) order by x.generation) from wealth.existence_history x where x.home_id=h.id),'[]'))
 from wealth.homes h where h.code=code_in and h.era=(select current_era from aeterna_private.world)),'{}') else '{}' end
$$;
revoke all on function wealth.inherit_home(bigint,int,text,text,text,text),wealth.transcend_on_birth(),wealth.depart_alliance(int,text),wealth.close_era_alliances(int),wealth.depart_at_rapture(),wealth.inherit_bots(int),public.existence_history(text) from public,anon,authenticated;
grant execute on function public.existence_history(text) to authenticated;
commit;
