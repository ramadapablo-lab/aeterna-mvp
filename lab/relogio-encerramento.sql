-- Laboratório: encerramento individual e continuidade mundial.
-- Depende dos três protótipos de relógio anteriores; ainda não é migração de produção.
begin;
alter table aeterna_private.finalists add column closed_at timestamptz;
update aeterna_private.finalists f set closed_at=coalesce((select e.closed_at from aeterna_private.era_end e where e.era=f.era),now());
alter table aeterna_private.finalists alter column closed_at set not null,alter column closed_at set default now();
alter table aeterna_private.finalists drop constraint finalists_era_fkey,drop constraint finalists_pkey;
alter table aeterna_private.finalists add primary key(code);
create index finalists_owner_closed on aeterna_private.finalists(owner_id,closed_at desc);
-- Uma virada de Era é apenas um registro de calendário. Não zerar os Autônomos.
drop trigger autonomous_close on aeterna_private.era_end;
create function aeterna_private.agent_calendar_at(t timestamptz) returns table(era int,day int)
language sql stable set search_path='' as $$
 select current_era,least(60,greatest(1,1+floor(extract(epoch from (t-origin))/86400)::int)) from aeterna_private.world
$$;
revoke all on function aeterna_private.agent_calendar_at(timestamptz) from public,anon,authenticated;
-- current_era passa a ser a chave estável do reino; calendar_at é a Era exibida.
create or replace function aeterna_private.roll_world() returns void
language plpgsql security definer set search_path='' as $$
declare e int; target int; base timestamptz; c record; ending timestamptz; ending_era int; qualified boolean; medals bigint; t timestamptz:=now();
begin
 if (select mode from aeterna_private.vigil for share)='maintenance' then return;end if;
 select current_era,origin into e,base from aeterna_private.world;
 select era into target from aeterna_private.calendar_at(t);
 if not exists(select from aeterna_private.chronicle_life l join public.chronicles ch on ch.chronicle_code=l.code
 where ch.owner_id is not null and l.born_at<=t-interval '1440 hours' and
 (l.born_at<=t-interval '1512 hours' or exists(select from aeterna_private.named_alliance_members m where m.code=ch.chronicle_code)
 or exists(select from aeterna_private.named_alliance_invites i where i.target_code=ch.chronicle_code)))
 and not (target>e and not exists(select from aeterna_private.era_end x where x.era=target-1)) then return;end if;
 -- Mesma ordem de bloqueios do motor militar. Uma batalha já iniciada termina normalmente.
 perform pg_advisory_xact_lock(7283120);
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 perform pg_advisory_xact_lock(7283103);
 insert into aeterna_private.era_end(era,closed_at)
 select i,base+interval '10 hours'+(63*i)*interval '24 hours'
 from generate_series(e,target-1) i on conflict do nothing;
 for c in select ch.*,l.born_at from public.chronicles ch
 join aeterna_private.chronicle_life l on l.code=ch.chronicle_code
 where ch.owner_id is not null and l.born_at<=t-interval '1440 hours'
 order by l.born_at,ch.chronicle_code for update of ch skip locked loop
   if wealth.military_locked(c.chronicle_code) then continue;end if;
   perform wealth.depart_alliance(e,c.chronicle_code);
   delete from aeterna_private.named_alliance_invites where era=e and target_code=c.chronicle_code;
   if c.born_at>t-interval '1512 hours' then continue;end if;
   ending:=c.born_at+interval '1512 hours';
   select era into ending_era from aeterna_private.calendar_at(ending);
   qualified:=aeterna_private.qualified(c.dados_json,c.owner_id);
   medals:=coalesce((select insignias from wealth.military_progress where owner_id=c.owner_id),0);
   insert into aeterna_private.finalists(era,owner_id,code,position,divo,record,closed_at)
   values(ending_era,c.owner_id,c.chronicle_code,1,qualified,to_jsonb(c)-'born_at'||
    jsonb_build_object('years',73,'real_day',64,'is_eternal',true,'is_divo',qualified,
     'militaryRecognition',jsonb_build_object('insignias',medals,'goal',wealth.amaravati_insignias_goal())),ending)
   on conflict(code) do nothing;
   update public.chronicles set owner_id=null,is_eternal=true,is_divo=qualified,years=73,real_day=64,rapture_day=8,
    dados_json=coalesce(dados_json,'{}')||jsonb_build_object('realDay',64,'raptureDay',8)
   where chronicle_code=c.chronicle_code and owner_id=c.owner_id;
   -- Classificação de mérito dos finalistas da Era de conclusão; ranking militar permanece intacto.
   update aeterna_private.finalists f set position=r.pos from (
    select code,rank() over(order by coalesce((record#>>'{dados_json,expeditionsTotal}')::int,0) desc,
    coalesce((record#>>'{militaryRecognition,insignias}')::bigint,0) desc) pos
    from aeterna_private.finalists where era=ending_era
   ) r where f.code=r.code and f.position is distinct from r.pos;
 end loop;
end$$;

CREATE OR REPLACE FUNCTION wealth.inherit_home(w bigint, new_era integer, new_code text, new_people text, new_style text, new_name text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare h homes; p jsonb; a bigint; d bigint;
begin
 select * into strict h from homes where id=w for update;
 if h.era>new_era or (h.era=new_era and h.code=new_code) then raise exception 'INVALID_INHERITANCE';end if;
 if exists(select from military_participants where home_id=w and active) then raise exception 'EM_COMBATE';end if;
 p:=military_components(h.style,60,'{}','{}',1,'{}',0,h.inherited_attack,h.inherited_defense);
 a:=(p->>'permanent_attack')::bigint/2;
 d:=(p->>'permanent_defense')::bigint*60/100;
 insert into existence_history values(w,h.generation+1,
 coalesce((select cal.era from aeterna_private.chronicle_life l cross join lateral aeterna_private.calendar_at(l.born_at) cal where l.code=h.code),h.era),
 h.code,h.nickname,h.people,h.style,
 case when h.owner_id is not null then (select era from aeterna_private.calendar_at(now())) else new_era end,new_code,a,d);
 -- Chaves de atividades são únicas POR existência; não repetir a conversão histórica.
 update reward_grants set event='existence:'||h.code||':'||event
 where reward_grants.h=w and event not like 'era:%' and event not like 'existence:%' and event not in ('conversao_20261218','distribuicao_20261218');
 update homes set era=new_era,code=new_code,people=new_people,style=new_style,nickname=new_name,
 generation=h.generation+1,inherited_attack=a,inherited_defense=d,revision=revision+1 where id=w;
end$function$;

CREATE OR REPLACE FUNCTION wealth.transcend_on_birth()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare f record; h homes; e int; oldj jsonb; k text; p jsonb;
begin
 if new.owner_id is null then return new;end if;
 select current_era into e from aeterna_private.world;
 select * into f from aeterna_private.finalists where owner_id=new.owner_id order by closed_at desc,era desc,code limit 1;
 if not found then return new;end if;
 perform pg_advisory_xact_lock(201955);
 select * into h from homes where owner_id=new.owner_id and code=f.code for update;
 oldj:=coalesce(f.record->'dados_json','{}');
 -- Pioneiro é uma estreia, não um prêmio recorrente de Transcendência.
 new.steps:=0;new.dados_json:=jsonb_set(new.dados_json,'{steps}','0');
 if h.id is null then
   insert into homes(era,code,owner_id,people,style,nickname)
   values(e,f.code,new.owner_id,coalesce(f.record->>'creature_id',new.creature_id),coalesce(f.record->>'style',new.style),coalesce(f.record->>'player_name',new.player_name)) returning * into h;
 end if;
 -- O estilo e o nome finais vêm da crônica, inclusive edições autorizadas.
 update homes set style=coalesce(f.record->>'style',h.style),nickname=coalesce(f.record->>'player_name',h.nickname),
 people=coalesce(f.record->>'creature_id',h.people) where id=h.id;
 perform inherit_home(h.id,e,new.chronicle_code,new.creature_id,new.style,new.player_name);
 foreach k in array array['runeInventory','equippedRunes','chestItems','shieldExpiresAt','shieldDays','autoProtHours','galaSkinEquipped'] loop
   if oldj ? k then new.dados_json:=jsonb_set(new.dados_json,array[k],oldj->k,true);end if;
 end loop;
 return new;
end$function$;

CREATE OR REPLACE FUNCTION wealth.amaravati_status(u uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select jsonb_build_object('goal',wealth.amaravati_insignias_goal(),
  'insignias',coalesce((select insignias from wealth.military_progress where owner_id=u),0),
  'active_code',(select chronicle_code from public.chronicles where owner_id=u),
  'transcendent',exists(select from wealth.homes where owner_id=u and generation>0),
  'qualified',coalesce((select aeterna_private.qualified(dados_json,u) from public.chronicles where owner_id=u),false),
  'finalized',(select jsonb_build_object('code',f.code,'divo',f.divo,'insignias',f.record#>'{militaryRecognition,insignias}','goal',f.record#>'{militaryRecognition,goal}')
    from aeterna_private.finalists f where f.owner_id=u order by f.closed_at desc,f.era desc,f.code limit 1))
$function$;

CREATE OR REPLACE FUNCTION aeterna_private.qualified(j jsonb, u uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select coalesce(u is not null
 and not exists(select from wealth.homes where owner_id=u and generation>0)
 and (j->>'expeditionsTotal')::int>=350
 and jsonb_array_length(j->'completedRare')>=4
 and jsonb_array_length(j->'unlockedTitles')>=1
 and j->'raptureCompletedDays' @> '[1,2,3]'::jsonb
 and coalesce((select insignias from wealth.military_progress where owner_id=u),0)>=wealth.amaravati_insignias_goal(),false)
$function$;

CREATE OR REPLACE FUNCTION aeterna_private.agent_tick(t timestamp with time zone DEFAULT now())
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 s aeterna_private.autonomous_settings;
 a aeterna_private.autonomous_agents;
 cal record; qty int:=0;
 cycle_date date:=(t at time zone 'UTC'-interval '10 hours')::date;
 bucket timestamptz:=date_bin('15 minutes',t,'2000-01-01');
begin
 if (select mode from aeterna_private.vigil for share) is distinct from 'live' then return 0; end if;
 if not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0; end if;
 if not pg_try_advisory_xact_lock(7283115) then return 0; end if;
 perform 1 from aeterna_private.world for share;
 select * into s from aeterna_private.autonomous_settings for update;
 if not s.enabled or s.maintenance or s.last_slot>=bucket then return 0; end if;
 select * into cal from aeterna_private.agent_calendar_at(t);
 -- A virada e a recuperação continuam sob responsabilidade do cron da 008/011.
 if cal.era<>(select current_era from aeterna_private.world) then return 0; end if;
 if s.cycle is distinct from cycle_date then s.processed:=0; end if;
 if cal.day<=60 and s.processed<s.quota then
   for a in select * from aeterna_private.autonomous_agents where active and due<=t
     order by due,id limit least(s.batch,s.quota-s.processed) for update skip locked loop
     begin
       if aeterna_private.agent_turn(a,cal.day,t) then qty:=qty+1; end if;
     exception when others then
       s.failures:=s.failures+1; s.last_error:=sqlstate; s.failed_at:=t;
       update aeterna_private.autonomous_agents set due=t+interval '30 minutes' where id=a.id;
     end;
   end loop;
 end if;
 update aeterna_private.autonomous_settings set last_slot=bucket,last_run=t,cycle=cycle_date,
  processed=s.processed+qty,failures=s.failures,last_error=s.last_error,failed_at=s.failed_at;
 return qty;
end $function$;

CREATE OR REPLACE FUNCTION aeterna_private.agent_profiles()
 RETURNS SETOF jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select jsonb_build_object('code',a.code,'agent',true,'name',a.name,'creatureId',a.persona,
   'style',a.style,'personality',a.personality,'defenses',a.defenses,'epithet',a.epithet,'steps',a.steps,
   'activity',case when cal.day>=61 then 'repouso' else a.activity end,'last',a.last_at,
   'years',least(72,9+cal.day),
   'protection',(select max(protected_until) from aeterna_private.conflicts where target=a.code and era=cal.era),
   'power',500+20*cal.day+coalesce(g.power,0),'runes',g.runes,
   'history',(select jsonb_agg(h) from (select day,activity,points from aeterna_private.autonomous_actions
       where agent=a.id order by slot desc limit 3) h))
 from aeterna_private.autonomous_agents a cross join aeterna_private.agent_calendar_at(now()) cal
 cross join lateral (select sum(25*(1<<(r->>'rarity')::int)) power,
     jsonb_agg(jsonb_build_object('type',r->>'type','rarity',r->'rarity')) runes
     from jsonb_array_elements(a.gear->'runeInventory') r where a.gear->'equippedRunes' ? (r->>'instanceId')) g
 where a.active and cal.era=(select current_era from aeterna_private.world)
$function$;

CREATE OR REPLACE FUNCTION public.conflict_book()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.chronicles; cal record;
begin
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  select * into a from public.chronicles where owner_id=auth.uid();
  select * into cal from aeterna_private.life_calendar_at(now());
  return (with mine as (select *,actor=a.chronicle_code as sent from aeterna_private.conflicts
      where actor=a.chronicle_code or target=a.chronicle_code)
    select jsonb_build_object(
      'last_defense',(select jsonb_build_object('before',previous_target_version,'after',resolved,'steps',a.steps,'defenses',a.defenses_won)
          from mine where not sent and resolved=a.last_seen limit 1),
      'ready',exists(select from aeterna_private.partners p join aeterna_private.partners q
        on p.actor=q.target and p.target=q.actor and p.era=q.era
        join public.chronicles c on c.chronicle_code=p.target
        join aeterna_private.unlocked u on c.owner_id=u.owner_id
        where p.actor=a.chronicle_code and p.era=cal.era and u.game_seen_at>now()-interval '5 minutes'),
      'sent',count(*) filter(where sent),'wins',a.raids_won,'received',count(*) filter(where not sent),
      'gain',coalesce(sum(greatest(0,case when sent then amount else -amount end)),0),
      'loss',coalesce(sum(greatest(0,case when sent then -amount else amount end)),0),
      'legacy',exists(select from aeterna_private.presence_rules where code=a.chronicle_code and legacy_until>now()),
      'attacked',array_agg(case when sent then target else actor end) filter(where day=cal.day),
      'shield',max(protected_until) filter(where not sent),'safe',aeterna_private.safe_until(a),
      'solo',count(*) filter(where sent and day=cal.day and not team),
      'team',count(*) filter(where sent and day=cal.day and team),
      'offers',(select array_agg(target) from aeterna_private.partners where actor=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'invites',(select array_agg(actor) from aeterna_private.partners where target=a.chronicle_code and era=cal.era and cal.day between 6 and 60),
      'alliance_name',(select g.name from aeterna_private.named_alliance_members m join aeterna_private.named_alliances g on g.id=m.alliance_id where m.code=a.chronicle_code and m.era=cal.era and cal.day between 6 and 60),
      'recent',(select jsonb_agg(x) from (select actor,target,amount,won,resolved,team from mine order by resolved desc limit 20)x))
    from mine);
end $function$;

CREATE OR REPLACE FUNCTION aeterna_private.resolve_raid(human uuid, my_code text, other_code text, team_mode boolean, request_id uuid, expected timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  bot aeterna_private.autonomous_agents;
  a public.chronicles;
  b public.chronicles;
  cal record;
  team_ok boolean;
  covered boolean;
  win boolean;
  reward int;
  chance numeric;
  ts timestamptz;
  result jsonb;
begin
  if human is null or my_code=other_code then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  -- Mesma ordem de bloqueio, inclusive em ataques cruzados.
  perform 1 from public.chronicles where chronicle_code in (my_code,other_code) order by chronicle_code for update;
  select * into a from public.chronicles where owner_id=human and chronicle_code=my_code;
  select * into b from public.chronicles where owner_id is not null and chronicle_code=other_code;
  if a.owner_id is null then raise insufficient_privilege; end if;
  if other_code like 'AUT-%' then
    select * into strict bot from aeterna_private.autonomous_agents where code=other_code and active for update;
    b.chronicle_code:=bot.code; b.steps:=bot.steps; b.dados_json:=bot.gear;
  elsif b.owner_id is null or a.owner_id=b.owner_id then raise insufficient_privilege; end if;
  if a.last_seen is distinct from expected then raise serialization_failure; end if;
  ts:=clock_timestamp();
  select * into cal from aeterna_private.life_calendar_at(ts);
  if cal.era<>(select current_era from aeterna_private.world) or cal.day not between 6 and 60
     or a.real_day<>cal.day or (b.owner_id is not null and coalesce(aeterna_private.life_day(b.chronicle_code,ts),64) not between 6 and 60) or aeterna_private.safe_until(b)>ts
     or exists(select from aeterna_private.presence_rules where code=my_code and legacy_until>ts)
      or coalesce((b.dados_json->>'raptureDay')::int,0)>0
     or coalesce((a.dados_json->>'raptureDay')::int,0)>0
     then raise exception 'protected'; end if;
  if (a.dados_json->'alliance'->>'name' = b.dados_json->'alliance'->>'name')
    or a.dados_json->'alliance'->'members' ? other_code or b.dados_json->'alliance'->'members' ? my_code
    then raise exception 'ally'; end if;
  if exists(select from aeterna_private.partners p join aeterna_private.partners q
      on p.actor=q.target and p.target=q.actor and p.era=q.era
      where p.actor=my_code and p.target=other_code and p.era=cal.era)
    then raise exception 'ally'; end if;
  select exists(select from aeterna_private.partners p join aeterna_private.partners q
    on p.actor=q.target and p.target=q.actor and p.era=q.era
    where p.actor=other_code and p.era=cal.era) into covered;
  select exists(select from aeterna_private.partners p join aeterna_private.partners q
    on p.actor=q.target and p.target=q.actor and p.era=q.era
    join public.chronicles partner on partner.chronicle_code=p.target
    join aeterna_private.unlocked u on u.owner_id=partner.owner_id
    where p.actor=my_code and p.era=cal.era and u.game_seen_at>ts-interval '5 minutes') into team_ok;
  if team_mode and not team_ok then raise exception 'team required'; end if;
  if (select count(*) from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=my_code and team=team_mode)
    >=(case when team_mode then 4 else 3 end) then raise exception 'daily quota'; end if;
  if exists(select from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=other_code and target=my_code)
    then raise exception 'reciprocal'; end if;
  chance:=.65+.02*(case when team_mode then 0 else aeterna_private.rune_bonus(a.dados_json,'Fúria') end)
    +case when team_mode then .05 else 0 end;
  win:=random()<chance;
  reward:=0;
  insert into aeterna_private.conflicts values(request_id,cal.era,cal.day,my_code,other_code,team_mode,win,b.last_seen,reward,ts,
    ts+interval '30 minutes');
  if covered then
    insert into aeterna_private.presence_rules(code,safe_until) values(other_code,ts+interval '90 minutes')
    on conflict(code) do update set safe_until=greatest(aeterna_private.presence_rules.safe_until,excluded.safe_until);
  end if;
  update public.chronicles set steps=steps+reward,raids_won=raids_won+win::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps+reward,'raidsWon',raids_won+win::int,
      case when team_mode then 'teamRaidsToday' else 'soloRaidsToday' end,
      (select count(*) from aeterna_private.conflicts where era=cal.era and day=cal.day and actor=my_code and team=team_mode))
    where chronicle_code=my_code returning jsonb_build_object('last_seen',last_seen,'amount',reward,'won',win,'snapshot',dados_json) into result;
  if bot.id is not null then
    update aeterna_private.autonomous_agents set steps=steps-reward,defenses=defenses+(not win)::int
      where id=bot.id;
  else
  update public.chronicles set steps=steps-reward,defenses_won=defenses_won+(not win)::int,last_seen=ts,
    dados_json=dados_json||jsonb_build_object('steps',steps-reward,'defensesWon',defenses_won+(not win)::int)
    where chronicle_code=other_code;
  end if;
  return result;
end $function$;

-- Exibir os consagrados, inclusive após uma nova existência. Sem dados pessoais.
create or replace view public.aeterna_public_profiles as
 select c.chronicle_code,c.player_name,c.creature_id,c.style,
 case when c.is_eternal or c.is_divo then 61 when age.d<=5 then 1 when age.d<=20 then 6 when age.d<=44 then 21 when age.d<=60 then 45 else 61 end as real_day,
 0 as years,0 as steps,c.raids_won,c.defenses_won,c.rares_completed,c.is_eternal,c.is_divo,
 case when c.dados_json->>'portraitVariant' in ('m','f') then c.dados_json->>'portraitVariant' end as portrait_variant
 from public.chronicles c left join aeterna_private.chronicle_life l on l.code=c.chronicle_code
 cross join lateral (select coalesce(least(64,greatest(1,1+floor(extract(epoch from (now()-l.born_at))/86400)::int)),1) d) age
 where c.owner_id is not null or (c.is_eternal and exists(select from aeterna_private.finalists f where f.code=c.chronicle_code));
commit;
