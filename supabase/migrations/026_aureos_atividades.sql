begin;
set local lock_timeout='3s';
-- O campo legado steps continua apenas para validar e reconciliar clientes antigos.
-- Créditos são feitos pelo servidor em transições de atividade, com chave única.
create table wealth.reward_grants(
 h bigint references wealth.homes(id), event text not null, amount numeric(18,2) not null check(amount>0),
 at timestamptz not null default now(), primary key(h,event)
);
revoke all on wealth.reward_grants from public,anon,authenticated;
create function wealth.earn(code_in text,event_in text,amount_in numeric) returns void
language plpgsql set search_path=wealth,pg_temp as $$
declare w bigint;e int;
begin
 if amount_in<=0 or event_in is null then return;end if;
 select current_era into e from aeterna_private.world;
 select id into w from homes where code=code_in and era=e;
 if w is null then perform sync_homes(e);select id into w from homes where code=code_in and era=e;end if;
 if w is null then return;end if;
 insert into reward_grants(h,event,amount) values(w,event_in,amount_in) on conflict do nothing;
 if found then update homes set gold=gold+amount_in where id=w;end if;
end$$;
-- Distribuição aprovada e conversão única, inclusive para Autônomos.
select wealth.sync_homes(current_era) from aeterna_private.world;
select wealth.earn(h.code,'conversao_20261218',coalesce(c.steps,b.steps,0)::numeric/100)
from wealth.homes h cross join aeterna_private.world w left join public.chronicles c on c.owner_id=h.owner_id and c.chronicle_code=h.code
left join aeterna_private.autonomous_agents b on b.code=h.code where h.era=w.current_era;
select wealth.earn(h.code,'distribuicao_20261218',100) from wealth.homes h cross join aeterna_private.world w where h.era=w.current_era;

create function wealth.chronicle_rewards() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
declare j jsonb:=coalesce(new.dados_json,'{}'); o jsonb; d int; daykey text; k text; n int; p int; cap int; item jsonb; olditem jsonb; active jsonb;
begin
 if new.owner_id is null then return new;end if;
 select day into d from aeterna_private.calendar_at(now());
 daykey:=d::text||':';
 if tg_op='INSERT' then
   if new.steps=120 then perform earn(new.chronicle_code,'pioneer',12);end if;
   return new;
 end if;
 if old.owner_id is distinct from new.owner_id or new.chronicle_code is distinct from old.chronicle_code then return new;end if;
 o:=coalesce(old.dados_json,'{}');
 if new.raids_won>old.raids_won then perform earn(new.chronicle_code,'raid:'||new.raids_won,8);end if;
 if new.defenses_won>old.defenses_won then perform earn(new.chronicle_code,'defense:'||new.defenses_won,3);end if;
 if d<=59 then
   if coalesce((j->>'expeditionsTotal')::int,0)=coalesce((o->>'expeditionsTotal')::int,0)+1
     and o#>>'{expeditionActive,id}' is not null and j#>>'{expeditionHistory,0,id}'=o#>>'{expeditionActive,id}' then
     cap:=case when d<=5 then 49 else 30 end;
     p:=least(cap,greatest(0,coalesce((j#>>'{expeditionHistory,0,points}')::int,0)));
     perform earn(new.chronicle_code,'exp:'||(j->>'expeditionsTotal'),p::numeric/10);
   end if;
   if o#>>'{farmActive,startedAt}' is not null and j#>>'{farmActive,startedAt}' is null
     and (o#>>'{farmActive,endsAt}')::bigint<=extract(epoch from clock_timestamp())*1000
     and coalesce((o->>'farmSessionsToday')::int,0) between 1 and 4 then
     perform earn(new.chronicle_code,daykey||'farm:'||(o->>'farmSessionsToday'),.8);
   end if;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedDaily','[]')) where value ~ '^c[0-2]_(b|s|se|a)[12]$' loop
     if left(k,2)='c'||(((d-1)%2)+1)::text and (not (coalesce(o->'completedDaily','[]') ? k) or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
       p:=case when right(k,1)='2' and substring(k from 4 for length(k)-4)=case new.style when 'Bastião' then 'b' when 'Sombra' then 's' when 'Sentinela' then 'se' else 'a' end then 25 else 10 end;
       perform earn(new.chronicle_code,daykey||'daily:'||k,p*(case when d<=5 then .2 else .1 end));
     end if;
   end loop;
   if jsonb_array_length(coalesce(j->'completedDaily','[]'))>=4 and (j->>'dailyResetKey' is distinct from o->>'dailyResetKey' or jsonb_array_length(coalesce(o->'completedDaily','[]'))<4) then perform earn(new.chronicle_code,daykey||'epoch',1.5);end if;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedRare','[]')) where value ~ '^r[1-6]$' loop
     n:=right(k,1)::int;
     if d>=(array[10,18,28,40,48,56])[n] and not(coalesce(o->'completedRare','[]') ? k) then perform earn(new.chronicle_code,'rare:'||k,(array[32,32,40,40,50,50])[n]);end if;
   end loop;
   if d between 45 and 59 and jsonb_array_length(coalesce(j->'apprentices','[]'))>jsonb_array_length(coalesce(o->'apprentices','[]')) then
     perform earn(new.chronicle_code,'apprentice:'||least(2,jsonb_array_length(j->'apprentices')),1.5);
   end if;
   if j->>'familyBonusToday'='true' and (o->>'familyBonusToday' is distinct from 'true' or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
     perform earn(new.chronicle_code,daykey||'family',1.5);
   end if;
 end if;
 for n in select distinct value::int from jsonb_array_elements_text(coalesce(j->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' loop
   if n between 1 and least(new.years,18) and not(coalesce(o->'celebratedBirthdays','[]') @> jsonb_build_array(n)) then perform earn(new.chronicle_code,'birthday:'||n,2.5);end if;
 end loop;
 if d=62 and j->>'eraBonusClaimed'='true' and o->>'eraBonusClaimed' is distinct from 'true' then perform earn(new.chronicle_code,'era_blessing',5);end if;
 for item in select value from jsonb_array_elements(coalesce(j->'chestItems','[]')) where value->>'type'='steps_100' and value->>'used'='true' loop
   select value into olditem from jsonb_array_elements(coalesce(o->'chestItems','[]')) where value->>'id'=item->>'id' limit 1;
   if olditem is not null and olditem->>'used' is distinct from 'true' then perform earn(new.chronicle_code,'gift:'||(item->>'id'),10);end if;
 end loop;
 if d between 60 and 62 then
   n:=d-59;
   if j->'raptureCompletedDays' @> jsonb_build_array(n) and not(coalesce(o->'raptureCompletedDays','[]') @> jsonb_build_array(n)) and o#>>'{raptureTrial,start}' is not null then
     p:=least((array[703,748,853])[n],greatest(0,coalesce((j->'raptureResults'->n::text->>'pts')::int,0)));
     perform earn(new.chronicle_code,'trial:'||n,p::numeric/10);
   end if;
   active:=o#>'{p21,session}';k:=active->>'k';
   if k in ('fenda','espectro','ancestral','oraculo') and j#>>'{p21,session,k}' is null and j#>>'{p21,key}'=o#>>'{p21,key}' then
     n:=coalesce((o->'p21'->'counts'->>k)::int,0);
     if n between 1 and (case when k in ('fenda','espectro') then 3 else 1 end) then
       p:=least(case k when 'ancestral' then 50 when 'oraculo' then 30 else 60 end,greatest(0,new.steps-old.steps));
       perform earn(new.chronicle_code,daykey||'eternal:'||k||':'||n,p::numeric/10);
     end if;
   end if;
 end if;
 return new;
end$$;
create trigger aureos_chronicle after insert or update on public.chronicles for each row execute function wealth.chronicle_rewards();

-- Jogos e Pulso: apenas vitória validada pelo servidor, nunca o saldo declarado pelo cliente.
create function wealth.legacy_reward() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 if new.wins>(case when new.cycle=old.cycle and new.era=old.era then old.wins else 0 end) and new.level between 1 and 5 then
   perform earn(new.code,'legacy:'||new.cycle||':'||new.game||':'||new.wins,(array[2.5,4,6,8,10])[new.level]);
 end if;return new;
end$$;
create trigger aureos_legacy after update on aeterna_private.legacies for each row execute function wealth.legacy_reward();
create function wealth.pulse_reward() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 if new.outcome='won' and new.wins is distinct from old.wins and old.token is not null then
   perform earn(new.code,'pulse:'||old.token,1);
 end if;return new;
end$$;
create trigger aureos_pulse after update on aeterna_private.pulses for each row execute function wealth.pulse_reward();
create function wealth.bot_reward() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 if new.last_at is distinct from old.last_at and new.steps>old.steps and new.active then
   perform earn(new.code,'bot:'||new.last_at,least(85,new.steps-old.steps)::numeric/10);
 end if;
 if new.defenses>old.defenses then perform earn(new.code,'defense:'||new.defenses,3);end if;
 return new;
end$$;
create trigger aureos_bot after update on aeterna_private.autonomous_agents for each row execute function wealth.bot_reward();
create or replace function aeterna_private.qualified(j jsonb) returns boolean language sql immutable set search_path='' as $$
 select coalesce((j->>'expeditionsTotal')::int>=350 and (j->>'raidsWon')::int>=40 and jsonb_array_length(j->'completedRare')>=4 and jsonb_array_length(j->'unlockedTitles')>=1 and j->'raptureCompletedDays' @> '[1,2,3]'::jsonb,false)
$$;
-- Patamares conquistados antes da conversão permanecem como piso.
update aeterna_private.legacies l set floor_level=greatest(l.floor_level,c.years+c.steps/1231)
from public.chronicles c where l.game=1 and l.owner_id=c.owner_id and l.code=c.chronicle_code;
do $migration$
declare s text;
begin
 s:=pg_get_functiondef('aeterna_private.roll_world()'::regprocedure);
 if strpos(s,'rank() over(order by steps desc)')=0 then raise exception 'roll_world incompatível';end if;
 execute replace(s,'rank() over(order by steps desc)','rank() over(order by coalesce((dados_json->>''expeditionsTotal'')::int,0) desc, raids_won desc)');
 s:=pg_get_functiondef('aeterna_private.resolve_raid(uuid,text,text,boolean,uuid,timestamptz)'::regprocedure);
 if strpos(s,'or b.steps<80')=0 then raise exception 'resolve_raid incompatível';end if;
 execute replace(s,'or b.steps<80','');
 s:=pg_get_functiondef('public.save_world(jsonb,timestamptz,integer)'::regprocedure);
 if strpos(s,'return result;')=0 then raise exception 'save_world incompatível';end if;
 execute replace(s,'return result;','return result||jsonb_build_object(''aureos'',coalesce((select gold from wealth.homes where owner_id=auth.uid() and era=e),0));');
 s:=pg_get_functiondef('public.world_clock()'::regprocedure);
 if strpos(s,'''wealth'',(select')=0 then raise exception 'world_clock incompatível';end if;
 execute replace(s,'''wealth'',(select','''aureos'',coalesce((select gold from wealth.homes where owner_id=auth.uid() and homes.era=cal.era),0),''wealth'',(select');
 s:=pg_get_functiondef('public.world_history()'::regprocedure);
 execute replace(s,'''steps'',record->''steps'',','');
 s:=pg_get_functiondef('wealth.scout(wealth.homes,wealth.homes,timestamptz)'::regprocedure);
 s:=replace(s,'''steps'',coalesce(c.steps,(j->>''steps'')::int),','');
 s:=replace(s,'''level'',coalesce(c.level,greatest(1,(j->>''years'')::int+(j->>''steps'')::int/1231))','''level'',greatest(1,coalesce(c.years,(j->>''years'')::int,0)+coalesce((c.dados_json->>''expeditionsTotal'')::int,0)/25,coalesce((select max(floor_level) from aeterna_private.legacies where code=b.code and era=b.era),0))');
 execute s;
end $migration$;
create or replace view public.aeterna_public_profiles as
 select chronicle_code,player_name,creature_id,style,real_day,0::integer as years,0::integer as steps,
 raids_won,defenses_won,rares_completed,is_eternal,is_divo from public.chronicles where owner_id is not null;
update wealth.ravens set report=report-'steps',snapshot=snapshot-'steps' where report ? 'steps' or snapshot ? 'steps';
revoke all on function wealth.earn(text,text,numeric),wealth.chronicle_rewards(),wealth.legacy_reward(),wealth.pulse_reward(),wealth.bot_reward() from public,anon,authenticated;
notify pgrst,'reload schema';
commit;
