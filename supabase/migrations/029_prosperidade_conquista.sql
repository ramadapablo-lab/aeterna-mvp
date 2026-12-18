begin;
set local lock_timeout='5s';
alter table wealth.homes add column if not exists caravan_until timestamptz;
alter table wealth.trips add column if not exists extra_carts int not null default 0 check(extra_carts between 0 and carts);
alter table wealth.catalog add column if not exists lot int not null default 1 check(lot>0);
update wealth.rules set capacity=array[500,3000,6500,12000],shop=true,market=false;
update wealth.catalog c set price=v.price,lot=v.lot from (values
 ('wood',80,100),('rock',100,100),('iron',140,100),('crystal',135,50),('dust',120,25),('shard',110,10),
 ('wind',25,1),('breath',45,1),('small',60,1),('large',100,1),('aegis',120,1),('cloak',80,1),('arch',60,1),('garden',120,1),('fountain',300,1),('aspect',450,1)
 ) v(id,price,lot) where c.id=v.id;
update wealth.catalog set price=null where id='seal';
insert into wealth.catalog(id,label,kind,value,price,lot) values('caravan','Caravana Extra','use',24,180,1) on conflict(id) do update set price=excluded.price;
create or replace function wealth.home_recipes() returns jsonb language sql immutable set search_path=wealth,pg_temp as $$
 select '{"2":{"wood":1000,"rock":900,"iron":600},"3":{"wood":1800,"rock":1500,"iron":1200,"crystal":900},"4":{"wood":2500,"rock":2100,"iron":1800,"crystal":1300,"dust":900,"shard":600}}'::jsonb
$$;
create or replace function wealth.send_cart(w bigint,k text,n int,boost text) returns void language plpgsql set search_path=wealth,pg_temp as $$
declare a catalog; rate int:=0; normal_free int; extra_free int; fast int; ts timestamptz:=clock_timestamp();
begin
 select * into strict a from catalog where id=k and minutes>0;
 select greatest(0,r.carts[h.depot]-coalesce((select sum(carts-extra_carts) from trips where trips.h=w),0)),
 case when h.caravan_until>ts then greatest(0,2-coalesce((select sum(extra_carts) from trips where trips.h=w),0)) else 0 end
 into normal_free,extra_free from homes h cross join rules r where h.id=w;
 if n is null or n<1 or n>normal_free+extra_free then raise exception 'Carroças indisponíveis';end if;
 if nullif(boost,'') is not null then
   select value into strict rate from catalog where id=boost and id in ('wind','breath');
   perform put(w,boost,-1);
 end if;
 fast:=least(n,extra_free);
 if fast>0 then insert into trips(h,item,carts,amount,due,extra_carts) values(w,k,fast,fast*a.yield,ts+a.minutes*(100-rate)*interval '0.4 seconds',fast);end if;
 if n>fast then insert into trips(h,item,carts,amount,due) values(w,k,n-fast,(n-fast)*a.yield,ts+a.minutes*(100-rate)*interval '0.6 seconds');end if;
end$$;
create or replace function wealth.habitat_visual(w bigint,t timestamptz) returns jsonb language sql stable set search_path=wealth,pg_temp as $$
 select jsonb_build_object(
 'carts',r.carts[h.depot]+case when h.caravan_until>t then 2 else 0 end,
 'free_carts',greatest(0,r.carts[h.depot]-coalesce((select sum(carts-extra_carts) from trips where trips.h=h.id and due>t),0))
 +case when h.caravan_until>t then greatest(0,2-coalesce((select sum(extra_carts) from trips where trips.h=h.id and due>t),0)) else 0 end,
 'capacity',r.capacity[h.depot],'room',room(h.id),
 'raven_ready',not exists(select from ravens where ravens.h=h.id and ready>t),
 'raven_until',(select max(ready) from ravens where ravens.h=h.id and ready>t),
 'protected_until',protection(h.id),
 'damaged_until',(select max(at)+interval '2 hours' from battles where target=h.id and win and at>t-interval '2 hours'),
 'alliance',exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=h.code and p.era=h.era)
 ) from homes h cross join rules r where h.id=w
$$;
create or replace function wealth.chronicle_rewards() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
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
 if d<=59 then
   if coalesce((j->>'expeditionsTotal')::int,0)=coalesce((o->>'expeditionsTotal')::int,0)+1
     and o#>>'{expeditionActive,id}' is not null and j#>>'{expeditionHistory,0,id}'=o#>>'{expeditionActive,id}' then
     p:=case j#>>'{expeditionHistory,0,outcome}' when 'ceiling' then 50 when 'standard' then 30 else 20 end;
     if aeterna_private.rune_bonus(o,'Sabedoria')>0 then p:=p+10;end if;
     if coalesce((j#>>'{p22,echoCount}')::int,0) between 1 and 2 and j#>>'{p22,echoKey}'=j->>'dailyResetKey'
        and (j#>>'{p22,echoKey}' is distinct from o#>>'{p22,echoKey}' or coalesce((j#>>'{p22,echoCount}')::int,0)=coalesce((o#>>'{p22,echoCount}')::int,0)+1) then p:=p+10;end if;
     perform earn(new.chronicle_code,'exp:'||(j->>'expeditionsTotal'),p::numeric/10);
   end if;
   if o#>>'{farmActive,startedAt}' is not null and j#>>'{farmActive,startedAt}' is null
     and (o#>>'{farmActive,endsAt}')::bigint<=extract(epoch from clock_timestamp())*1000
     and coalesce((o->>'farmSessionsToday')::int,0) between 1 and 4 then
     perform earn(new.chronicle_code,daykey||'farm:'||(o->>'farmSessionsToday'),1);
   end if;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedDaily','[]')) where value ~ '^c[0-2]_(b|s|se|a)[12]$' loop
     if left(k,2)='c'||(((d-1)%2)+1)::text and (not (coalesce(o->'completedDaily','[]') ? k) or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
       if right(k,1)='2' and substring(k from 4 for length(k)-4)=(case new.style when 'Bastião' then 'b' when 'Sombra' then 's' when 'Sentinela' then 'se' else 'a' end) then
         perform earn(new.chronicle_code,daykey||'daily:'||k,5);
       end if;
     end if;
   end loop;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedRare','[]')) where value ~ '^r[1-6]$' loop
     n:=right(k,1)::int;
     if d>=(array[10,18,28,40,48,56])[n] and not(coalesce(o->'completedRare','[]') ? k) then perform earn(new.chronicle_code,'rare:'||k,(array[10,15,20,25,30,35])[n]);end if;
   end loop;
   if d between 45 and 59 and jsonb_array_length(coalesce(j->'apprentices','[]'))>jsonb_array_length(coalesce(o->'apprentices','[]')) then
     perform earn(new.chronicle_code,'apprentice:'||least(2,jsonb_array_length(j->'apprentices')),1.5);
   end if;
   if j->>'familyBonusToday'='true' and (o->>'familyBonusToday' is distinct from 'true' or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
     perform earn(new.chronicle_code,daykey||'family',3);
   end if;
 end if;
 for n in select distinct value::int from jsonb_array_elements_text(coalesce(j->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' loop
   if n between 1 and least(new.years,18) and not(coalesce(o->'celebratedBirthdays','[]') @> jsonb_build_array(n)) then perform earn(new.chronicle_code,'birthday:'||n,5);end if;
 end loop;
 if d=62 and j->>'eraBonusClaimed'='true' and o->>'eraBonusClaimed' is distinct from 'true' then perform earn(new.chronicle_code,'era_blessing',50);end if;
 for item in select value from jsonb_array_elements(coalesce(j->'chestItems','[]')) where value->>'type'='steps_100' and value->>'used'='true' loop
   select value into olditem from jsonb_array_elements(coalesce(o->'chestItems','[]')) where value->>'id'=item->>'id' limit 1;
   if olditem is not null and olditem->>'used' is distinct from 'true' then perform earn(new.chronicle_code,'gift:'||(item->>'id'),10);end if;
 end loop;
 if d between 60 and 62 then
   n:=d-59;
   if j->'raptureCompletedDays' @> jsonb_build_array(n) and not(coalesce(o->'raptureCompletedDays','[]') @> jsonb_build_array(n)) and o#>>'{raptureTrial,start}' is not null then
     p:=case j->'raptureResults'->n::text->>'tier' when '2' then 300 when '1' then 200 else 150 end;
     if j->'raptureResults'->n::text->>'vowOK'='false' then p:=150;
     elsif p=300 and o#>>'{raptureTrial,vow}' in ('silence','precision') and j->'raptureResults'->n::text->>'vowOK'='true' then p:=345;end if;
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

create or replace function wealth.pulse_reward() returns trigger language plpgsql set search_path=wealth,pg_temp as $$
begin
 if new.outcome='won' and new.wins is distinct from old.wins and old.token is not null and new.difficulty between 1 and 5 then
   perform earn(new.code,'pulse:'||old.token,1+new.difficulty);
 end if;return new;
end$$;
CREATE OR REPLACE FUNCTION wealth.bot_reward()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
begin
 if new.last_at is distinct from old.last_at and new.steps>old.steps and new.active then
   perform earn(new.code,'bot:'||new.last_at,least(85,new.steps-old.steps)::numeric/10);
 end if;
 return new;
end$function$
;
CREATE OR REPLACE FUNCTION wealth.scout(a wealth.homes, b wealth.homes, t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare snap jsonb; d int;
begin
 if exists(select from ravens where h=a.id and ready>t) then raise exception 'Corvo em recarga';end if;
 select day into d from aeterna_private.calendar_at(t);
 select map_profile(b,a,d)||jsonb_build_object('at',t,'visual',habitat_visual(b.id,t),'home',b.home,'armazem',b.depot,'places',coalesce((select jsonb_object_agg(slot,item) from places where h=b.id),'{}'),
 'resources',coalesce((select jsonb_object_agg(item,qty) from stock where h=b.id),'{}'),
 'forts',to_jsonb(b.forts),'armed',to_jsonb(b.armed),'escudo',protection(b.id),'egide',case when b.charges>0 then b.aegis end,
 'years',coalesce(c.years,(j->>'years')::int),'level',greatest(1,coalesce(c.years,(j->>'years')::int,0)+coalesce((c.dados_json->>'expeditionsTotal')::int,0)/25,coalesce((select max(floor_level) from aeterna_private.legacies where code=b.code and era=b.era),0)),
 'runes',coalesce(c.dados_json->'equippedRunes',j->'runes'),'attributes',coalesce(c.dados_json->'attributes','{}'))
 into snap from (select 1) seed left join public.chronicles c on c.owner_id=b.owner_id and c.chronicle_code=b.code
 left join lateral (select x j from aeterna_private.agent_profiles() x where x->>'code'=b.code) bot on true;
 if b.cloak>t then snap:='{"oculto":true}'::jsonb;end if;
 insert into ravens(h,target,bird,arrival,ready,snapshot) values(a.id,b.id,1,t+interval '10 seconds',t+interval '10 minutes',snap);
 if b.owner_id is not null then
   insert into public.wealth_signal(recipient,at,scout_name) values(b.owner_id,t,coalesce((select player_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code),a.nickname));
 end if;
end$function$
;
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
  select * into cal from aeterna_private.calendar_at(ts);
  if cal.era<>(select current_era from aeterna_private.world) or cal.day not between 6 and 59
     or a.real_day<>cal.day or aeterna_private.safe_until(b)>ts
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
end $function$
;
CREATE OR REPLACE FUNCTION public.asc_scan()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r record;
  j jsonb;
  reasons text[];
  reason_text text;
  exp_count int;
  rune_count int;
  item_count int;
  max_steps int;
begin
 if (select mode from aeterna_private.vigil for share)='maintenance' then return; end if;
  for r in select b.*,c.dados_json::jsonb as snapshot,c.real_day as d,c.years,
    c.steps as current_steps,c.raids_won+c.defenses_won as wins,c.chronicle_code
    from public.chronicles c left join public.asc_baseline b on b.code=c.chronicle_code
    where c.owner_id is not null loop
    begin
      j:=r.snapshot;
      exp_count:=coalesce((j->>'expeditionsTotal')::int,0);
      rune_count:=coalesce(jsonb_array_length(j->'runeInventory'),0);
      item_count:=coalesce(jsonb_array_length(j->'chestItems'),0);
      -- 10 expedições (38/19 + 3), 4 coletas, 2 ecos, missões,
      -- família, aniversários acumulados, rara, bênção e presentes gratuitos.
      max_steps:=24+
   coalesce((select sum(paid) from aeterna_private.legacies where code=r.chronicle_code and cycle=r.cycle),0)+case when r.d<=59 then
        10*70+4*10+105+30+
        (select coalesce(sum(case v when 'r1' then 320 when 'r2' then 320 when 'r3' then 400 when 'r4' then 400 else 500 end),0)
          from jsonb_array_elements_text(j->'completedRare') v)
        else 853+3*60+3*60+50+30+10 end
        +(select coalesce(sum(greatest(0,case when x.actor=r.chronicle_code then x.amount else -x.amount end)),0)
          from aeterna_private.conflicts x where (x.actor=r.chronicle_code or x.target=r.chronicle_code)
          and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle)
        +18*50+500+100*(select count(*) from jsonb_array_elements(j->'chestItems') i where i->>'type'='steps_100' and i->>'used'='true')
        +case when r.d=1 then 120 else 0 end;
      reasons:=array_remove(array[
        case when r.current_steps::bigint-r.steps>max_steps or r.current_steps<0 then 'Passos acima do limite' end,
        case when exp_count>least(59,r.d)*10 or exp_count-r.expeditions>10 or (j->>'expeditionsToday')::int>10
          or (j->>'expeditionCharges')::int>case when j->>'part1Version' in ('4','5') then 5 else 10 end or (j->>'farmSessionsToday')::int>4 then 'Expedições ou coletas' end,
        case when r.wins>r.victories+(select count(*) from aeterna_private.conflicts x where (x.actor=r.chronicle_code and x.won or x.target=r.chronicle_code and not x.won) and (x.resolved at time zone 'UTC'-interval '10 hours')::date=r.cycle) or ((select day from aeterna_private.calendar_at(now()))<=5 and r.wins>0) or (j->>'soloRaidsToday')::int>3
          or (j->>'teamRaidsToday')::int>4 then 'Vitórias sem conflito' end,
        case when r.d>(select day from aeterna_private.calendar_at(now())) or r.years>18 or (j->>'raptureDay')::int>greatest(0,r.d-59)
          then 'Idade ou fase' end,
        case when rune_count-r.runes>case when r.d<=59 then 14 else 3 end
          or rune_count>exp_count+4*least(r.d,59)+3*greatest(0,r.d-59)
          or jsonb_array_length(j->'equippedRunes')>2
          or exists(select 1 from jsonb_array_elements(j->'runeInventory') x where coalesce(x->>'rarity','') !~ '^[0-5]$')
          then 'Runas' end,
        case when item_count>r.items or exists(select 1 from jsonb_array_elements(j->'chestItems') x
          where coalesce(x->>'type','') not in ('gala_skin','steps_100','potion_45d','shield_1d','shield_3d','rapture_reset'))
          then 'Itens' end,
        case when jsonb_array_length(j->'alliance'->'members')>4 then 'Aliança acima de quatro membros' end
      ],null);
    exception when data_exception then reasons:=array['Dados inconsistentes'];
    end;
    foreach reason_text in array reasons loop
      insert into public.aeterna_security_alerts(kind,subject,asc_key,created_at,chronicle_code,reason,evidence)
        values('asc_progress',concat_ws('/',r.chronicle_code,coalesce(r.cycle::text,'legacy'),reason_text),concat_ws('/',r.chronicle_code,coalesce(r.cycle::text,'legacy'),reason_text),now(),r.chronicle_code,reason_text,
        jsonb_build_object('dia',r.d,'anos',r.years,'passos',r.current_steps,'limite_diario',max_steps,
          'expedicoes',exp_count,'vitorias',r.wins,'runas',rune_count,'itens',item_count,'base',to_jsonb(r)-'snapshot'))
        on conflict(asc_key) do nothing;
    end loop;
  end loop;
end $function$
;
CREATE OR REPLACE FUNCTION public.pulse(request jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.chronicles;
  p aeterna_private.pulses;
  cal record;
  ts timestamptz;
  action text:=request->>'action';
  lvl int:=(request->>'level')::int;
  zone int:=(request->>'region')::int;
  goals int[]:='{3,5,5,7}';
  size int;
  amount int:=0;
  answer jsonb;
  events jsonb;
begin
 perform aeterna_private.gate(case when action in ('status','finish') then action else 'start' end);
  if public.pin_ready() is not true or auth.uid() is null then raise insufficient_privilege; end if;
  perform 1 from aeterna_private.world for share;
  select * into strict c from public.chronicles where owner_id=auth.uid() for update;
  ts:=clock_timestamp();
  select * into cal from aeterna_private.calendar_at(ts);
  if cal.era is distinct from (request->>'era')::int
    or cal.era<>(select current_era from aeterna_private.world)
    or c.chronicle_code is distinct from request->>'code' then raise serialization_failure; end if;
  insert into aeterna_private.pulses(era,owner_id,code) values(cal.era,auth.uid(),c.chronicle_code)
    on conflict do nothing;
  select * into strict p from aeterna_private.pulses where era=cal.era and owner_id=auth.uid() for update;
  if p.code<>c.chronicle_code then raise serialization_failure; end if;
  if p.token is not null and (ts>=p.deadline or cal.day>=60) then
    p.token:=null; p.outcome:='expired'; p.available:=p.deadline+interval '150 seconds';
  end if;
  if action='start' then
    if cal.day>=60 or zone is null or zone not between 1 and 6
      or cal.day<(array[1,6,12,21,35,45])[zone]
      or lvl is null or lvl not between 1 and 5 or (lvl>1 and p.wins[lvl-1]<goals[lvl-1])
      or p.token is not null or ts<p.available then raise exception 'unavailable'; end if;
    p.region:=zone; p.difficulty:=lvl; p.token:=gen_random_uuid();
    p.outcome:=null; p.unlocked:=null;
    p.deadline:=ts+make_interval(secs=>(array[90,75,60,45,30])[lvl]);
    size:=(array[6,10,15,21,30])[lvl];
    select board,solution into p.board,p.clues from aeterna_private.challenge(zone,size,(array[2,3,4,5,7])[lvl]);
    p.pieces:=null; p.shift:=null;
    if zone=2 then
      p.board:=p.board||jsonb_build_object('hideAt',floor(extract(epoch from ts)*1000)+1000*(2+cardinality(p.clues)));
    end if;
  elsif action='finish' then
    if p.token is null or p.token is distinct from (request->>'token')::uuid
       or c.last_seen is distinct from (request->>'expected')::timestamptz then raise serialization_failure; end if;
    if p.board is not null then
      if p.region=2 and extract(epoch from ts)*1000<(p.board->>'hideAt')::bigint then raise exception 'memorize'; end if;
      answer:=to_jsonb(p.clues);
    else
      -- Tentativas já abertas na versão 013 podem terminar.
      select jsonb_agg(1+((v-1+p.shift+cardinality(p.pieces))%cardinality(p.pieces)) order by pos)
      into answer from unnest(p.clues) with ordinality t(v,pos);
    end if;
    p.token:=null;
    if answer=request->'answer' then
      lvl:=p.difficulty;
      p.wins[lvl]:=p.wins[lvl]+1;
      if p.wins[lvl]=goals[lvl] then p.unlocked:=lvl+1; end if;
      p.outcome:='won'; p.available:=ts+make_interval(mins=>3+2*lvl); amount:=2;
      update public.chronicles set steps=steps+amount,last_seen=ts,
        dados_json=jsonb_set(dados_json,'{steps}',to_jsonb(steps+amount))
        where owner_id=auth.uid() returning * into c;
    else
      p.outcome:='lost'; p.available:=ts+interval '150 seconds';
    end if;
  elsif action is distinct from 'status' then raise exception 'invalid action';
  end if;
  if action<>'status' or p.outcome='expired' then
    update aeterna_private.pulses set board=p.board,wins=p.wins,region=p.region,difficulty=p.difficulty,
      token=p.token,deadline=p.deadline,available=p.available,pieces=p.pieces,clues=p.clues,
      shift=p.shift,outcome=p.outcome,unlocked=p.unlocked where era=cal.era and owner_id=auth.uid()
      and pulses is distinct from p;
  end if;
  if action='status' then
    select jsonb_agg(x) into events from (select * from public.recent_realm_events() limit 5) x;
  end if;
  if p.board is not null then
    if p.token is not null and p.region=2 and extract(epoch from ts)*1000<(p.board->>'hideAt')::bigint then
      p.board:=p.board||jsonb_build_object('flash',(select jsonb_agg(p.board->'cards'->(v-1) order by i) from unnest(p.clues) with ordinality t(v,i)));
    end if;
    p.clues:=null;
    if p.token is null then p.board:=null; end if;
  end if;
  return (to_jsonb(p)-'owner_id')||jsonb_build_object('ms',floor(extract(epoch from ts)*1000),'events',events,'day',cal.day,
    'qualified',cal.day=62 and aeterna_private.qualified(c.dados_json),'amount',amount,'aureos',coalesce((select gold from wealth.homes where owner_id=auth.uid() and era=cal.era),0),'last_seen',c.last_seen);
exception when serialization_failure then raise sqlstate 'PT409' using message='STALE_STATE';
end $function$
;
CREATE OR REPLACE FUNCTION public.riches(req jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare
 a homes;b homes;r rules;cal record;t timestamptz;act text:=req->>'op';k text:=req->>'item';
 n int:=coalesce((req->>'qty')::int,1);i bigint:=(req->>'id')::bigint;
 reply jsonb;view_name text:=req->>'view';admin_ok boolean:=false;price int;
begin
 perform aeterna_private.gate('wealth');
 select * into strict r from rules;
 if r.enabled is not true then raise exception 'Riquezas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 t:=clock_timestamp();
 select * into cal from aeterna_private.calendar_at(t);
 if cal.era<>(select current_era from aeterna_private.world) then raise exception 'Troca de Era';end if;
 if not exists(select from homes where era=cal.era and owner_id=auth.uid()) or view_name='map' then perform sync_homes(cal.era);end if;
 select z.* into strict a from homes z join public.chronicles c on z.owner_id=c.owner_id and z.code=c.chronicle_code where z.owner_id=auth.uid() and z.era=cal.era for update of z;
 perform resolve(t);
 if act is distinct from 'read' then
   if (req->>'home')::bigint is distinct from a.id or (req->>'rev')::bigint is distinct from a.revision then raise exception 'Estado desatualizado';end if;
   update homes set revision=revision+1 where id=a.id;
 end if;
 if act='read' then null;
 elsif act='collect' then perform send_cart(a.id,k,n,req->>'boost');
 elsif act='depot' and a.depot<4 then
   perform put(a.id,'wood',-r.store_cost[a.depot+1]);update homes set depot=depot+1 where id=a.id;
 elsif act='home' and a.home<4 then
   declare cost record; begin
 if r.capacity[a.depot] < (select sum(value::int) from jsonb_each_text(home_recipes()->(a.home+1)::text)) then raise exception 'Amplie o Armazém primeiro'; end if;
 for cost in select key,value from jsonb_each_text(home_recipes()->(a.home+1)::text) order by key loop perform put(a.id,cost.key,-cost.value::int); end loop;
 update homes set home=home+1 where id=a.id; end;
 elsif act in ('craft','recycle') then perform produce(a.id,k,act='recycle');
 elsif act='place' then perform place(a.id,k,req->>'slot');
 elsif act='move' then
   if i not between 1 and r.slots[a.home] or n not between 1 and r.slots[a.home] or i is null then raise exception 'Espaço inválido';end if;
   update places set slot='swap' where h=a.id and slot='d'||i;
   update places set slot='d'||i where h=a.id and slot='d'||n;
   update places set slot='d'||n where h=a.id and slot='swap';
 elsif act='fort' and n between 1 and 4 and a.forts[n]<4 then
   perform put(a.id,'rock',-r.defense_cost[a.forts[n]+1]);update homes set forts[n]=forts[n]+1 where id=a.id;
 elsif act='arm' and n between 1 and 4 and a.forts[n]>0 then
   if n=any(a.armed) then update homes set armed=array_remove(armed,n) where id=a.id;
   elsif cardinality(a.armed)<2 then update homes set armed=array_append(armed,n) where id=a.id;
   else raise exception 'Duas defesas já equipadas';end if;
 elsif act='shop' and r.shop then
   if k in ('small','large','aegis') and not r.war then raise exception 'Proteções aguardam liberação das invasões';end if;
   select c.price into strict price from catalog c where id=k and c.price>0 and k<>'seal';
   if n not between 1 and 100 or (n<>1 and not exists(select from catalog where id=k and kind='material')) then raise exception 'Quantidade inválida';end if;
   if a.gold<price*n then raise exception 'Áureos insuficientes';end if;
   perform put(a.id,k,n*(select lot from catalog where id=k));
   update homes set gold=gold-price*n where id=a.id;
 elsif act='use' and k='caravan' then
   if a.caravan_until>t then raise exception 'Caravana já está ativa';end if;
   perform put(a.id,k,-1);update homes set caravan_until=t+interval '24 hours' where id=a.id;
 elsif act='use' and (r.war or (k='cloak' and r.scouting)) then perform activate(a,k,t);
 elsif act='sell' and r.market then perform sell(a.id,k,n,(req->>'price')::int);
 elsif act='cancel' then update orders set qty=0 where id=i and h=a.id;
 elsif act='buy' and r.market then perform buy(a.id,i,n);
 elsif ((act='scout' and r.scouting) or (act='invade' and r.war)) and cal.day between 6 and 59 then
   select * into strict b from homes where id=i and era=a.era and id<>a.id for update;
   if exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era
     where p.actor=a.code and p.target=b.code and p.era=a.era) then raise exception 'Aliado';end if;
   if act='scout' then perform scout(a,b,t);else reply:=invade(a,b,t);end if;
 elsif act in ('say','report','mute','hide','ban') and r.chat and cal.day>5 then perform speak(a,act,i,req->>'body',t);
 elsif act='unmute' and r.chat then delete from muted where h=a.id and other=i;
 else raise exception 'Operação bloqueada';end if;
 perform flush(a.id);
 select * into a from homes where id=a.id;
 admin_ok:=coalesce(public.asc_admin(),false);
 return jsonb_build_object('me',to_jsonb(a)-'owner_id','day',cal.day,'room',room(a.id),'visual',habitat_visual(a.id,t),'result',reply,
 'rules',case when req->>'init'='yes' then (to_jsonb(r)-'words')||jsonb_build_object('home_recipes',home_recipes(),'aureos_packs',jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5),jsonb_build_object('name','Algibeira de Áureos','gold',750,'brl',15),jsonb_build_object('name','Baú de Áureos','gold',1500,'brl',30),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',55),jsonb_build_object('name','Tesouro de Amaravati','gold',5000,'brl',100))) end,
 'catalog',case when req->>'init'='yes' then (select jsonb_object_agg(c.id,to_jsonb(c)) from catalog c) end,
 'stock',(select jsonb_object_agg(item,jsonb_build_array(qty,waiting,free_qty(h,item))) from stock where h=a.id),
 'places',(select jsonb_object_agg(slot,item) from places where h=a.id),
 'trips',(select jsonb_agg(x) from trips x where h=a.id),
 'notices',(select jsonb_agg(u) from (select at,body from notices where h=a.id order by id desc limit 6) u),
 'people',case when view_name='map' then (select jsonb_agg(wealth.map_profile(z,a,cal.day)) from homes z where z.era=a.era and (exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code) or exists(select from aeterna_private.autonomous_agents bot where bot.code=z.code and bot.active))) end,
 'birds',case when view_name='map' then (select jsonb_agg(u) from (select id,target,bird,arrival,ready,report from ravens where h=a.id and arrival>t-interval '24 hours' order by id desc) u) end,
 'orders',case when view_name='market' and r.market then (select jsonb_agg(o order by o.id) from orders o join homes z on o.h=z.id where z.era=a.era and o.expires>t and o.qty>0) end,
 'admin',admin_ok,'muted',(select jsonb_agg(other) from muted where h=a.id),
 'messages',case when view_name='chat' and r.chat and cal.day>5 then (select jsonb_agg(u order by u.id) from
   (select m.id,z.nickname,m.body,m.at,case when admin_ok then (select count(*) from reports where msg=m.id) end flags
   from messages m join homes z on m.h=z.id where z.era=a.era and m.at>=t-interval '7 days' and not m.hidden
   and not exists(select from muted where h=a.id and other=m.h) order by m.id desc limit 50) u) end);
end$function$
;
revoke all on function wealth.home_recipes(),wealth.habitat_visual(bigint,timestamptz),wealth.send_cart(bigint,text,int,text),wealth.chronicle_rewards(),wealth.pulse_reward(),wealth.bot_reward(),wealth.scout(wealth.homes,wealth.homes,timestamptz) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION aeterna_private.agent_turn(a aeterna_private.autonomous_agents, d integer, t timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 w int[]:=a.weights;
 gain int:=0; kind text; info jsonb; notice text;
 period interval; gained int; rounds int; score int; pick int; scene record; allow_rare boolean; prompt_no int;
 drop_rate float:=0; roll float; rarity int; item text; rune jsonb;
 hour_local int:=extract(hour from t at time zone 'America/Sao_Paulo');
 first_today boolean:=a.day<>d;
 farm_weight int:=w[4]+w[5]; explore_weight int:=w[1]+w[2]; mission_weight int:=w[3]+w[2];
begin
 if d not between 1 and 59 or a.due>t or not a.active then return false; end if;
 if first_today then
   a.day:=d; a.rare_used:=false; a.trips:=0; a.echoes:=0; a.mission:=false;
   a.farms:=(a.collecting is not null)::int; a.charges:=5; a.recharge:=null;
 end if;
 period:=make_interval(secs=>600-30*aeterna_private.rune_bonus(a.gear,'Vitalidade'));
 if a.recharge<=t then
   gained:=1+floor(extract(epoch from t-a.recharge)/extract(epoch from period))::int;
   a.charges:=least(5,a.charges+gained);
   a.recharge:=case when a.charges<5 then a.recharge+period*gained end;
 end if;
 if a.collecting is not null then
   if a.collecting>t then return false; end if;
   kind:='coleta'; gain:=10; drop_rate:=.08; a.collecting:=null;
 else
   if (hour_local+24-(a.id*7%24))%24<5 or random()<w[4]*.0007 then
     update aeterna_private.autonomous_agents set due=t+make_interval(mins=>45+w[4]),activity='descanso',last_at=t where id=a.id;
     return false;
   end if;
   if a.farms>=4 then farm_weight:=0; end if;
   if a.trips>=10 or a.charges=0 then explore_weight:=0; end if;
   if a.mission then mission_weight:=0; end if;
   roll:=random()*(farm_weight+explore_weight+mission_weight);
   if roll<farm_weight then
     kind:='campo'; a.farms:=a.farms+1; a.collecting:=t+interval '150 seconds';
   elsif roll<farm_weight+explore_weight then
     kind:='expedição'; a.trips:=a.trips+1; a.charges:=a.charges-1;
     a.recharge:=coalesce(a.recharge,t+period);
     rounds:=case when d<=5 then 3 when d<=20 then 4 when d<=44 then 5 else 6 end;
     score:=0; info:='[]';
     for i in 1..rounds loop
       -- A decisão precede a leitura da qualidade. Nenhum acesso ao Pulso.
       pick:=1+floor(random()*3)::int;
       allow_rare:=not a.rare_used and random()<.06;
       select * into scene from (values
(0,'df-exp-001',1,'',false,'201'),
(1,'df-exp-002',6,'',false,'021'),
(2,'df-exp-003',1,'',false,'021'),
(3,'df-exp-004',6,'',false,'120'),
(4,'df-exp-005',6,'',false,'021'),
(5,'df-exp-006',1,'',false,'021'),
(6,'df-exp-007',21,'',false,'210'),
(7,'df-exp-008',1,'',false,'021'),
(8,'df-exp-009',1,'',false,'021'),
(9,'df-exp-010',6,'',false,'210'),
(10,'df-exp-011',1,'',false,'021'),
(11,'df-exp-012',1,'',false,'021'),
(12,'df-exp-b1',21,'',false,'210'),
(13,'df-exp-b2',6,'',false,'201'),
(14,'df-exp-b3',21,'',false,'201'),
(15,'df-exp-b4',1,'',false,'210'),
(16,'df-exp-b5',1,'',false,'201'),
(17,'df-exp-b6',6,'',false,'210'),
(18,'df-exp-b7',21,'',false,'210'),
(19,'df-exp-b8',1,'',false,'201'),
(20,'df-exp-b9',21,'',false,'021'),
(21,'df-exp-b10',21,'',false,'210'),
(22,'df-exp-b11',1,'',false,'201'),
(23,'df-exp-b12',6,'',false,'201'),
(24,'df-exp-style-1',1,'Bastião',false,'201'),
(25,'df-exp-style-2',6,'Bastião',false,'201'),
(26,'df-exp-style-3',21,'Bastião',false,'210'),
(27,'df-exp-style-4',1,'Sombra',false,'201'),
(28,'df-exp-style-5',6,'Sombra',false,'201'),
(29,'df-exp-style-6',21,'Sombra',false,'210'),
(30,'df-exp-style-7',1,'Sentinela',false,'201'),
(31,'df-exp-style-8',6,'Sentinela',false,'201'),
(32,'df-exp-style-9',21,'Sentinela',false,'210'),
(33,'df-exp-style-10',1,'Arcanista',false,'201'),
(34,'df-exp-style-11',6,'Arcanista',false,'201'),
(35,'df-exp-style-12',21,'Arcanista',false,'210'),
(36,'df-exp-c1',1,'',false,'210'),
(37,'df-exp-c2',6,'',false,'210'),
(38,'df-exp-c3',21,'',false,'210'),
(39,'df-exp-c4',1,'',false,'210'),
(40,'df-exp-c5',6,'',false,'210'),
(41,'df-exp-c6',21,'',false,'210'),
(42,'df-exp-pao',1,'',false,'210'),
(43,'df-exp-marimba',1,'',false,'210'),
(44,'df-exp-bolhas',1,'',false,'210'),
(45,'df-exp-salina',1,'',false,'210'),
(46,'df-exp-roda',1,'Bastião',false,'210'),
(47,'df-exp-pipa',1,'Sombra',false,'210'),
(48,'df-exp-bruma',1,'Sentinela',false,'210'),
(49,'df-exp-geada',1,'Arcanista',false,'210'),
(50,'df-exp-tenda',1,'',false,'210'),
(51,'df-exp-sombra',1,'',false,'210'),
(52,'df-exp-sopa',1,'',false,'210'),
(53,'df-exp-balsa',1,'',false,'210'),
(54,'df-exp-vulcao',1,'',true,'210'),
(55,'df-exp-perfume',1,'',false,'210'),
(56,'df-exp-eco',1,'',false,'210'),
(57,'df-exp-argila',1,'',false,'210'),
(58,'df-exp-treno',1,'',false,'210'),
(59,'df-exp-correio',1,'',false,'210'),
(60,'df-exp-fonte',1,'',false,'210'),
(61,'df-exp-pintura',1,'',false,'210'),
(62,'df-exp-frete',6,'',false,'210'),
(63,'df-exp-autor',6,'',false,'210'),
(64,'df-exp-rumor',6,'',false,'210'),
(65,'df-exp-papel',6,'',false,'210'),
(66,'df-exp-vaia',6,'',false,'210'),
(67,'df-exp-vinho',6,'',false,'210'),
(68,'df-exp-pista',6,'Bastião',false,'210'),
(69,'df-exp-fita',6,'Sombra',false,'210'),
(70,'df-exp-vinco',6,'Sentinela',false,'210'),
(71,'df-exp-cinza',6,'Arcanista',false,'210'),
(72,'df-exp-dueto',6,'',false,'210'),
(73,'df-exp-chuva',6,'',false,'210'),
(74,'df-exp-horta',6,'',false,'210'),
(75,'df-exp-jornal',6,'',false,'210'),
(76,'df-exp-estacao',6,'',false,'210'),
(77,'df-exp-pouso',6,'',false,'210'),
(78,'df-exp-neve',6,'',false,'210'),
(79,'df-exp-mergulho',6,'',true,'210'),
(80,'df-exp-urna',21,'',false,'210'),
(81,'df-exp-salario',21,'',false,'210'),
(82,'df-exp-exilio',21,'',false,'210'),
(83,'df-exp-busto',21,'',false,'210'),
(84,'df-exp-alfandega',21,'Sombra',false,'210'),
(85,'df-exp-arena',21,'Bastião',false,'210'),
(86,'df-exp-vigilia',21,'Sentinela',false,'210'),
(87,'df-exp-moncao',21,'Arcanista',false,'210'),
(88,'df-exp-biblioteca',21,'',false,'210'),
(89,'df-exp-dique',21,'',false,'210'),
(90,'df-exp-resina',21,'',false,'210'),
(91,'df-exp-coroa',21,'',false,'210'),
(92,'df-exp-refugio',21,'',false,'210'),
(93,'df-exp-abismo',21,'',false,'210'),
(94,'df-exp-patente',21,'',false,'210'),
(95,'df-exp-relogio',21,'',false,'210'),
(96,'df-exp-embaixada',21,'',false,'210'),
(97,'df-exp-sociedade',21,'',false,'210'),
(98,'df-exp-fome',21,'',false,'210'),
(99,'df-exp-celeste',21,'',true,'210')
       ) v(idx,id,opening,style,rare,qualities)
       where opening<=d and style in ('',a.style) and (not rare or not a.rare_used)
       order by get_bit(a.used,idx), (rare and not allow_rare),random() limit 1;
       if get_bit(a.used,scene.idx)=1 then a.used:=0::bit(100); end if;
       a.used:=set_bit(a.used,scene.idx,1);
       a.rare_used:=a.rare_used or scene.rare;
       score:=score+substr(scene.qualities,pick,1)::int;
       info:=info||jsonb_build_array(jsonb_build_array(scene.id,pick));
     end loop;
     gain:=(case when score<.8*rounds then 20 when score<1.6*rounds then 30 else 50 end)
       +case when aeterna_private.rune_bonus(a.gear,'Sabedoria')>0 then 10 else 0 end;
     if a.echoes<2 and random()<.18 then a.echoes:=a.echoes+1; gain:=gain+10; end if;
     info:=jsonb_build_object('escolhas',info,'pontos',score); drop_rate:=.15;
     if a.trips=10 then notice:='completou dez expedições no dia'; end if;
   elsif mission_weight>0 then
     kind:='missão';
     -- Relato da missão escrita diária, uma por estilo, com vocabulário fechado.
     prompt_no:=case when d<=5 then d when d<=20 then 6+(d-6)%5 else 11+(d-21)%5 end;
     info:=jsonb_build_object('ciclo',1+(d-1)%2,'estilo',a.style,'pergunta',prompt_no,'relato',
       (case a.style
       when 'Bastião' then array[
        'Apoiei a estante com calços.','Sustentei o centro da ponte.','Deslizei a caixa sobre roletes.','Examinei cada dobradiça.','Equilibrei os dois lados.',
        'Mantive a base firme.','Combinei turnos de oficina.','Isolei a área da fissura.','Mantive livre a passagem.','Pedi termos claros para a garantia.',
        'Dividi a tribuna em setores.','Consultei os dois lados da fronteira.','Observei o acesso mais exposto.','Separei horários de chegada.','Propus uma escolha aberta.']
       when 'Sombra' then array[
        'Ocultei a surpresa entre as fitas.','Contornei a faixa de pó.','Girei com a fita bem alta.','Segui a corrente de ar.','Segui o movimento das fitas.',
        'Preferi o caminho discreto.','Devolvi o envelope lacrado.','Ofereci uma troca de registros.','Comparei relatos independentes.','Alternei os tempos da dança.',
        'Guardei o segredo do acordo.','Entrei com meu próprio nome.','Escolhi um único contrato.','Mostrei os registros originais.','Limitei a duração do pacto.']
       when 'Sentinela' then array[
        'Procurei a tinta ainda fresca.','Observei a cor da nuvem.','Aguardei a próxima passagem.','Busquei marcas no musgo.','Alinhei as lentes pela estrela.',
        'Observei a linha de chegada de lado.','Registrei os dois sinais.','Dividi o vale em setores.','Esperei o alvo ficar visível.','Pedi evidências ao fiscal.',
        'Conferi os horários no livro.','Mostrei minhas anotações.','Pedi confirmação à outra torre.','Apresentei as duas versões.','Organizei sinais entre bairros.']
       else array[
        'Reuni as letras por ressonância.','Iluminei os sulcos com magia.','Dissipei o excesso de energia.','Testei um prisma por vez.','Conjurei um foco de luz.',
        'Projetei as ondas no fundo.','Dissipei a névoa sobre as boias.','Partilhei apenas um trecho.','Interrompi a fonte do feitiço.','Verifiquei o selo do prisma.',
        'Negociei um prazo menor.','Pedi acesso para os demais.','Exigi um registro completo.','Recusei emprestar minha voz.','Conferi os registros da pesquisa.']
       end)[prompt_no]);
     if length(info->>'relato')<12 then raise exception 'relato inválido'; end if;
     a.mission:=true; gain:=50;
     if a.id%5=d%5 then notice:='concluiu a missão escrita'; end if;
   else
     update aeterna_private.autonomous_agents set due=t+interval '1 hour',activity='descanso',last_at=t where id=a.id;
     return false;
   end if;
 end if;
 if drop_rate>0 and random()<drop_rate+.005*aeterna_private.rune_bonus(a.gear,'Fortuna') then
   roll:=random()*100;
   rarity:=case when roll<50 then 0 when roll<77 then 1 when roll<92 then 2 when roll<98 then 3 when roll<99.8 then 4 else 5 end;
   item:=(array['Fúria','Guardião','Fortuna','Sabedoria','Vitalidade','Abissal','Divindade'])[1+floor(random()*7)::int];
   rune:=jsonb_build_object('type',item,'rarity',rarity,'instanceId',gen_random_uuid());
   a.gear:=jsonb_set(a.gear,'{runeInventory}',(a.gear->'runeInventory')||jsonb_build_array(rune));
   -- O inventário completo é o registro de drops no diário da Era. Como as
   -- preferências são fixas, basta comparar as duas melhores com a nova.
   select jsonb_build_object('runeInventory',jsonb_agg(r),'equippedRunes',jsonb_agg(r->'instanceId')) into a.gear from (
     select r from jsonb_array_elements(a.gear->'runeInventory') r
     order by (25*(1<<(r->>'rarity')::int)+case when r->>'type'=any(a.preferences) then 55
       when r->>'type'='Guardião' then (w[4]+w[1])/4 else 0 end) desc,r->>'instanceId' limit 2
   ) best;
   info:=coalesce(info,'{}')||jsonb_build_object('runa',rune);
   if rarity>=2 then notice:='encontrou uma runa de '||item; end if;
 end if;
 if first_today and d in (6,21,45) then notice:='alcançou '||case d when 6 then 'a Juventude' when 21 then 'a Maioridade' else 'o Limiar' end; end if;
 insert into aeterna_private.autonomous_actions values(a.id,date_bin('15 minutes',t,'2000-01-01'),d,kind,gain,info,notice);
 update aeterna_private.autonomous_agents set steps=a.steps+gain,day=d,charges=a.charges,recharge=a.recharge,
   used=a.used,rare_used=a.rare_used,trips=a.trips,echoes=a.echoes,farms=a.farms,collecting=a.collecting,gear=a.gear,mission=a.mission,
   activity=kind,last_at=t,due=coalesce(a.collecting,t+make_interval(mins=>15+(100-w[5])/2+floor(random()*w[4])::int))
   where id=a.id;
 return true;
end $function$
;
notify pgrst,'reload schema';
commit;
