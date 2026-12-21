-- Títulos por povo: avaliação no servidor, sem confiar em contadores enviados pelo cliente.
create table aeterna_private.honor_catalog (people text not null, category int not null check(category between 1 and 7), male text not null, female text not null, primary key(people,category));
insert into aeterna_private.honor_catalog values
('alvor',1,'Discípulo da Aurora','Discípula da Aurora'),
('alvor',2,'Peregrino dos Cristais','Peregrina dos Cristais'),
('alvor',3,'Portador da Luz Imortal','Portadora da Luz Imortal'),
('alvor',4,'Guardião do Santuário Opalino','Guardiã do Santuário Opalino'),
('alvor',5,'Artífice da Luz','Artífice da Luz'),
('alvor',6,'Lâmina da Aurora','Lâmina da Aurora'),
('alvor',7,'Herdeiro da Primeira Luz','Herdeira da Primeira Luz'),
('nyxel',1,'Vigia do Silêncio','Vigia do Silêncio'),
('nyxel',2,'Viajante das Constelações','Viajante das Constelações'),
('nyxel',3,'Desvendador do Véu','Desvendadora do Véu'),
('nyxel',4,'Guardião da Fortaleza Lunar','Guardiã da Fortaleza Lunar'),
('nyxel',5,'Artífice das Estrelas','Artífice das Estrelas'),
('nyxel',6,'Terror da Meia-Noite','Terror da Meia-Noite'),
('nyxel',7,'Soberano da Noite Eterna','Soberana da Noite Eterna'),
('ametis',1,'Discípulo do Eclipse','Discípula do Eclipse'),
('ametis',2,'Peregrino do Crepúsculo','Peregrina do Crepúsculo'),
('ametis',3,'Vencedor do Abismo','Vencedora do Abismo'),
('ametis',4,'Guardião da Cidadela Violeta','Guardiã da Cidadela Violeta'),
('ametis',5,'Mestre da Forja Arcana','Mestra da Forja Arcana'),
('ametis',6,'Arauto da Ruína','Arauta da Ruína'),
('ametis',7,'Soberano do Eclipse Eterno','Soberana do Eclipse Eterno'),
('solis',1,'Discípulo do Sol','Discípula do Sol'),
('solis',2,'Desbravador das Terras Douradas','Desbravadora das Terras Douradas'),
('solis',3,'Coração Inabalável','Coração Inabalável'),
('solis',4,'Guardião do Trono Solar','Guardiã do Trono Solar'),
('solis',5,'Mestre da Chama Dourada','Mestra da Chama Dourada'),
('solis',6,'Rugido da Conquista','Rugido da Conquista'),
('solis',7,'Soberano do Sol Eterno','Soberana do Sol Eterno'),
('aquaris',1,'Discípulo das Marés','Discípula das Marés'),
('aquaris',2,'Navegante dos Abismos','Navegante dos Abismos'),
('aquaris',3,'Vencedor das Correntes','Vencedora das Correntes'),
('aquaris',4,'Guardião do Palácio Submerso','Guardiã do Palácio Submerso'),
('aquaris',5,'Artífice das Profundezas','Artífice das Profundezas'),
('aquaris',6,'Fúria dos Oceanos','Fúria dos Oceanos'),
('aquaris',7,'Soberano das Águas Eternas','Soberana das Águas Eternas'),
('florael',1,'Discípulo das Raízes','Discípula das Raízes'),
('florael',2,'Andarilho das Florestas','Andarilha das Florestas'),
('florael',3,'Vontade da Natureza','Vontade da Natureza'),
('florael',4,'Guardião do Bosque Sagrado','Guardiã do Bosque Sagrado'),
('florael',5,'Artífice das Raízes Ancestrais','Artífice das Raízes Ancestrais'),
('florael',6,'Ira da Floresta','Ira da Floresta'),
('florael',7,'Herdeiro da Árvore Eterna','Herdeira da Árvore Eterna'),
('coralim',1,'Discípulo das Brasas','Discípula das Brasas'),
('coralim',2,'Peregrino das Terras Vulcânicas','Peregrina das Terras Vulcânicas'),
('coralim',3,'Renascido das Cinzas','Renascida das Cinzas'),
('coralim',4,'Guardião da Fortaleza Ígnea','Guardiã da Fortaleza Ígnea'),
('coralim',5,'Mestre da Forja Vulcânica','Mestra da Forja Vulcânica'),
('coralim',6,'Flagelo das Chamas','Flagelo das Chamas'),
('coralim',7,'Soberano do Fogo Primordial','Soberana do Fogo Primordial'),
('rosalia',1,'Discípulo das Pétalas','Discípula das Pétalas'),
('rosalia',2,'Viajante dos Jardins Ocultos','Viajante dos Jardins Ocultos'),
('rosalia',3,'Espírito Indomável','Espírito Indomável'),
('rosalia',4,'Guardião do Jardim Imperial','Guardiã do Jardim Imperial'),
('rosalia',5,'Artífice dos Espinhos','Artífice dos Espinhos'),
('rosalia',6,'Espinho Carmesim','Espinho Carmesim'),
('rosalia',7,'Soberano da Rosa Eterna','Soberana da Rosa Eterna'),
('rubion',1,'Discípulo da Pedra','Discípula da Pedra'),
('rubion',2,'Desbravador das Montanhas','Desbravadora das Montanhas'),
('rubion',3,'Símbolo da Perseverança','Símbolo da Perseverança'),
('rubion',4,'Guardião da Bastilha','Guardiã da Bastilha'),
('rubion',5,'Mestre da Forja Rubra','Mestra da Forja Rubra'),
('rubion',6,'Baluarte Inquebrável','Baluarte Inquebrável'),
('rubion',7,'Soberano da Rocha Eterna','Soberana da Rocha Eterna'),
('zefiro',1,'Discípulo dos Ventos','Discípula dos Ventos'),
('zefiro',2,'Viajante dos Céus','Viajante dos Céus'),
('zefiro',3,'Vencedor das Tempestades','Vencedora das Tempestades'),
('zefiro',4,'Guardião da Cidadela Celestial','Guardiã da Cidadela Celestial'),
('zefiro',5,'Artífice das Correntes Celestes','Artífice das Correntes Celestes'),
('zefiro',6,'Fúria dos Vendavais','Fúria dos Vendavais'),
('zefiro',7,'Soberano dos Ventos Eternos','Soberana dos Ventos Eternos');
create table aeterna_private.honor_legacy (code text primary key, titles jsonb not null);
insert into aeterna_private.honor_legacy(code,titles)
select chronicle_code, coalesce((select jsonb_agg(distinct v) from jsonb_array_elements_text(coalesce(dados_json->'unlockedTitles','[]')) v where v in ('t_muralha','t_passo','t_olho','t_tecelao','t_andarilho','t_pilar','t_limiar')),'[]'::jsonb) from public.chronicles
where exists(select 1 from jsonb_array_elements_text(coalesce(dados_json->'unlockedTitles','[]')) v where v in ('t_muralha','t_passo','t_olho','t_tecelao','t_andarilho','t_pilar','t_limiar'));
create table aeterna_private.honor_crafts (code text not null, item text not null, tier int not null, primary key(code,item));
alter table aeterna_private.honor_catalog enable row level security;
alter table aeterna_private.honor_legacy enable row level security;
alter table aeterna_private.honor_crafts enable row level security;
revoke all on aeterna_private.honor_catalog,aeterna_private.honor_legacy,aeterna_private.honor_crafts from public,anon,authenticated;
-- Só recuperar fabricação antiga se o aviso identifica uma receita de equipamento sem ambiguidade.
insert into aeterna_private.honor_crafts(code,item,tier)
select distinct h.code,c.id,c.tier from wealth.notices n join wealth.homes h on h.id=n.h
join wealth.catalog c on n.body='Fabricação concluída: '||c.label
where h.owner_id is not null and c.kind in ('gear','counter') and c.recipe is not null and c.tier is not null
and (select count(*) from wealth.catalog a where a.label=c.label and a.recipe is not null)=1
on conflict do nothing;

create function aeterna_private.honor_metrics(code_in text, owner_in uuid, j jsonb, style_in text, d int) returns jsonb
language plpgsql stable set search_path to '' as $$
declare h wealth.homes; missions int:=0; days int:=0; expedition int:=0; rare_count int:=0; crafted int:=0; rare_crafted int:=0; wins int:=0; opponents int:=0; prefix text; mission text;
begin
 select * into h from wealth.homes where code=code_in and owner_id=owner_in order by era desc limit 1;
 if h.id is not null then
   select count(*),count(distinct split_part(event,':daily:',1)) into missions,days from wealth.reward_grants where reward_grants.h=h.id and event like '%:daily:style';
   -- Missão escrita de hoje, ainda não creditada pelo AFTER trigger.
   prefix:=case when coalesce((select legacy_anchor from aeterna_private.chronicle_life where code=code_in),false) then d::text else 'civil:'||((now() at time zone 'UTC'-interval '10 hours')::date)::text end;
   mission:='c'||((((select day from aeterna_private.calendar_at(now()))-1)%2)+1)::text||'_'||(case style_in when 'Bastião' then 'b' when 'Sombra' then 's' when 'Sentinela' then 'se' else 'a' end)||'2';
   if d<=60 and j->>'dailyResetKey'=((now() at time zone 'UTC'-interval '10 hours')::date)::text and coalesce(j->'completedDaily','[]') ? mission and length(trim(coalesce(j->'dailyAnswers'->>mission,'')))>=12 and not exists(select from wealth.reward_grants g where g.h=h.id and g.event=prefix||':daily:style') then missions:=missions+1; days:=days+1; end if;
   select count(*),count(*) filter(where tier>=3) into crafted,rare_crafted from aeterna_private.honor_crafts where code=code_in;
   select coalesce(sum(least(n,3)),0),count(*) into wins,opponents from (
     select other.code,count(distinct b.id) n from wealth.military_participants p join wealth.military_battles b on b.id=p.battle_id
       join wealth.military_participants other on other.battle_id=b.id and other.side<>p.side and other.principal
       where p.code=code_in and p.home_id=h.id and b.era=h.era and b.status='resolved' and b.result->>'outcome'=p.side and b.result->>'honorable'='true' group by other.code
   ) w;
 end if;
 expedition:=coalesce((j->>'expeditionsTotal')::int,0);
 select count(distinct v) into rare_count from jsonb_array_elements_text(coalesce(j->'completedRare','[]')) v where v ~ '^r[1-6]$';
 return jsonb_build_object('age',least(72,9+d),'daily',missions,'days',days,'expeditions',expedition,'rares',rare_count,'habitat',coalesce(h.home,1),'depot',coalesce(h.depot,1),'crafts',crafted,'rareCrafts',rare_crafted,'wins',wins,'opponents',opponents);
end $$;
revoke all on function aeterna_private.honor_metrics(text,uuid,jsonb,text,int) from public,anon,authenticated;

create function aeterna_private.honor_eligible(p jsonb, category int) returns boolean
language sql immutable set search_path to '' as $$
 select coalesce((p->>'age')::int>=35 and case category
 when 1 then (p->>'daily')::int>=35 and (p->>'days')::int>=25
 when 2 then (p->>'expeditions')::int>=220 and (p->>'rares')::int>=2
 when 3 then (p->>'rares')::int>=5
 when 4 then (p->>'habitat')::int>=3 and (p->>'depot')::int>=4
 when 5 then (p->>'crafts')::int>=10 and (p->>'rareCrafts')::int>=3
 when 6 then (p->>'wins')::int>=25 and (p->>'opponents')::int>=8
 when 7 then (p->>'age')::int>=60 and (p->>'expeditions')::int>=300 and (p->>'rares')::int>=4 and (p->>'daily')::int>=35
 else false end,false)
$$;
revoke all on function aeterna_private.honor_eligible(jsonb,int) from public,anon,authenticated;

create function aeterna_private.honor_guard() returns trigger language plpgsql security definer set search_path to '' as $$
declare j jsonb:=new.dados_json; prior jsonb:='{}'; metrics jsonb; awards jsonb:='[]'; archive jsonb:='[]'; active text:=''; d int; t record; title_id text; title_name text; chosen text;
begin
 if new.owner_id is null or j is null then return new;end if;
 if tg_op='UPDATE' and old.owner_id=new.owner_id and old.chronicle_code=new.chronicle_code then prior:=coalesce(old.dados_json,'{}');end if;
 -- Uma crônica existente não perde a apresentação concluída; snapshots antigos não reativam o bônus.
 j:=j-'familyLogs'-'familyBonusDaysCount'-'familyBonusToday';
 if prior->>'ravenaSeen'='true' then j:=jsonb_set(j,'{ravenaSeen}','true');end if;
 d:=greatest(1,least(63,coalesce(aeterna_private.life_day(new.chronicle_code,now()),1)));
 metrics:=aeterna_private.honor_metrics(new.chronicle_code,new.owner_id,j,new.style,d);
 select titles into archive from aeterna_private.honor_legacy where code=new.chronicle_code;
 archive:=coalesce(archive,'[]');
 chosen:=coalesce(j->>'activeTitle','');
 for t in select * from aeterna_private.honor_catalog where people=new.creature_id order by category loop
   title_id:=t.people||'_honor_'||t.category;
   title_name:=case when j->>'portraitVariant'='f' then t.female else t.male end;
   if coalesce(prior->'unlockedTitles','[]') ? title_id or aeterna_private.honor_eligible(metrics,t.category) then
     awards:=awards||jsonb_build_array(title_id);
     if active='' then active:=title_name;end if;
     if chosen=title_name then active:=title_name; chosen:=''; end if;
   end if;
 end loop;
 new.dados_json:=j||jsonb_build_object('unlockedTitles',awards,'activeTitle',active,'legacyHonorTitles',archive,'honorProgress',metrics);
 return new;
end $$;
revoke all on function aeterna_private.honor_guard() from public,anon,authenticated;
create trigger zz_honor_guard before insert or update of dados_json on public.chronicles for each row execute function aeterna_private.honor_guard();

CREATE OR REPLACE FUNCTION aeterna_private.save_chronicle(snapshot jsonb, expected timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  code text := snapshot->>'chronicleCode';
  prior jsonb := '{}';
  previous_version timestamptz;
  version timestamptz;
  pioneer boolean := false;
  d int;
  age int;
  k text;
  v jsonb;
  today date := (now() at time zone 'UTC' - interval '10 hours')::date;
  numbers text[] := string_to_array('realDay hoursElapsed bonusGameDays steps totalMissionsDone raidsWon defensesWon soloRaidsToday teamRaidsToday shieldDays shieldExpiresAt autoProtHours potionsWeek potionsMonth potionsTotal nameHighlightUntil familyBonusDaysCount profilesPage profilesRotationOffset etereosPage divosPage raptureDay raptureRemarquesToday raptureScheduleAt expeditionCharges expeditionChargeRegenAt expeditionsToday expeditionsTotal farmSessionsToday farmStepsToday part1Version abyssToday abyssCritical abyssShield createdAt',' ');
  strings text[] := string_to_array('chronicleCode playerName creatureId style raptureHour raptureLegacyNote activeTitle dailyResetKey',' ');
  flags text[] := string_to_array('initialized ravenaSeen galaSkinEquipped eraBonusClaimed familyBonusToday raptureHourLocked raptureRescheduledToday raptureSoloPowerUsedToday',' ');
  lists text[] := string_to_array('completedDaily celebratedBirthdays completedRare chestItems broadcasts supportTickets familyLogs apprentices wallPosts kingdomEvents footprints raptureCompletedDays unlockedTitles legacyHonorTitles expeditionHistory runeInventory equippedRunes',' ');
  objects text[] := string_to_array('honorProgress dailyAnswers raptureNotes raptureResults p21 p22 p23',' ');
  optional text[] := string_to_array('alliance expeditionActive farmActive abyssActive raptureTrial',' ');
begin
  if uid is null then raise insufficient_privilege; end if;
  if snapshot is null or jsonb_typeof(snapshot)<>'object' or octet_length(snapshot::text)>524288
     or not snapshot ?& array['initialized','chronicleCode','playerName','style','creatureId','realDay','steps','completedRare','chestItems','raidsWon','defensesWon','raptureDay','createdAt']
     or snapshot->>'initialized'<>'true' or code !~ '^AET-[A-Z0-9]{4,16}$'
     or length(trim(snapshot->>'playerName')) not between 2 and 32
     or snapshot->>'playerName' ~ '[<>"]'
     or snapshot->>'style' not in ('Bastião','Sentinela','Arcanista','Sombra')
     or snapshot->>'creatureId' not in ('alvor','nyxel','ametis','solis','zefiro','florael','coralim','rosalia','aquaris','rubion')
  then raise exception 'invalid snapshot'; end if;
  for k,v in select * from jsonb_each(snapshot) loop
    if not (case
      when k=any(numbers) then jsonb_typeof(v)='number' and v::text ~ '^[0-9]{1,15}$'
      when k='portraitVariant' then jsonb_typeof(v)='null' or (jsonb_typeof(v)='string' and v#>>'{}' in ('m','f')) when k=any(strings) then jsonb_typeof(v)='string' and length(v::text)<=4096
      when k=any(flags) then jsonb_typeof(v)='boolean'
      when k=any(lists) then jsonb_typeof(v)='array' and jsonb_array_length(v)<=1024
      when k=any(objects) then jsonb_typeof(v)='object'
      when k=any(optional) then jsonb_typeof(v) in ('object','null')
      else false end) then raise exception 'invalid field %',k; end if;
  end loop;
  d := (snapshot->>'realDay')::int;
  if d not between 1 and 63 or (snapshot->>'raptureDay')::int not between 0 and 8
     or (snapshot->>'steps')::bigint>2147483647
     or (d<=10 and (snapshot->>'raptureDay')::int<>0)
  then raise exception 'invalid progress'; end if;

  if exists(select 1 from jsonb_array_elements(snapshot->'runeInventory') rune
       where jsonb_typeof(rune)<>'object' or not rune ? 'id' or jsonb_typeof(rune->'id')<>'string')
     or exists(select 1 from jsonb_array_elements(snapshot->'equippedRunes') id where jsonb_typeof(id)<>'string')
  then raise exception 'invalid rune inventory'; end if;
  if expected is null then
    if code='AET-MPMS' then raise exception 'reserved'; end if;
    snapshot:=jsonb_set(snapshot,'{createdAt}',to_jsonb(floor(extract(epoch from now())*1000)::bigint));
    perform pg_advisory_xact_lock(7283102);
    if d<>1 or (snapshot->>'steps')::int<>0 then raise exception 'invalid start'; end if;
    select count(*)<60 into pioneer from public.chronicles;
    if pioneer then snapshot:=jsonb_set(snapshot,'{steps}','120'); end if;
  else
    select dados_json::jsonb,last_seen into prior,previous_version from public.chronicles
      where owner_id=uid and chronicle_code=code for update;
    if not found or expected is distinct from previous_version then raise serialization_failure; end if;
    if (prior->>'createdAt')::bigint < extract(epoch from now()-interval '24 hours')*1000
       and (snapshot->'playerName',snapshot->'style',snapshot->'creatureId')
         is distinct from (prior->'playerName',prior->'style',prior->'creatureId')
    then raise exception 'edit window closed'; end if;
    if snapshot->'createdAt' is distinct from prior->'createdAt' then raise exception 'immutable origin'; end if;
  end if;
  -- Nunca aceitar aumentos de benefícios pagos ou vitórias durante a suspensão.
  foreach k in array array['bonusGameDays','shieldDays','shieldExpiresAt','potionsWeek','potionsMonth','potionsTotal','raptureRemarquesToday','raidsWon','defensesWon','teamRaidsToday','soloRaidsToday','autoProtHours'] loop
    if coalesce((snapshot->>k)::bigint,0)>coalesce((prior->>k)::bigint,0)
      then raise exception 'protected field %',k; end if;
  end loop;
  if coalesce(snapshot->'alliance','null') not in ('null'::jsonb,coalesce(prior->'alliance','null'))
     or (snapshot->>'raptureRescheduledToday'='true' and coalesce(prior->>'raptureRescheduledToday','false')<>'true')
     or (prior->>'raptureHourLocked'='true' and
        coalesce((prior->>'raptureDay')::int,0)=coalesce((snapshot->>'raptureDay')::int,0) and
        (snapshot->'raptureHourLocked' is distinct from prior->'raptureHourLocked'
         or snapshot->'raptureHour' is distinct from prior->'raptureHour'
         or snapshot->'raptureScheduleAt' is distinct from prior->'raptureScheduleAt'))
  then raise exception 'protected state'; end if;
  -- Itens históricos ficam intactos, inclusive metadados de pagamentos de teste.
  for v in select value from jsonb_array_elements(snapshot->'chestItems') loop
    if jsonb_typeof(v)<>'object' or not v ?& array['id','type']
      or jsonb_typeof(v->'type')<>'string' or jsonb_typeof(v->'id')<>'string' then raise exception 'invalid item'; end if;
    if v->>'type' in ('gala_skin','steps_100') and not (v ?| array['purchasedAt','payment_id','paymentId'])
       and v->>'id' !~ '^mp_' and
       ((v->>'id'='init_gala' and v->>'type'='gala_skin') or public.asc_admin()
        or exists(select 1 from jsonb_array_elements(prior->'chestItems') i where i-'used'=v-'used' and (i->>'used'='false' or i=v)))
    then continue; end if;
    if not exists(select 1 from jsonb_array_elements(prior->'chestItems') i where i=v)
      then raise exception 'protected item'; end if;
  end loop;
  if exists(select 1 from jsonb_array_elements(prior->'chestItems') i where i->>'type' not in ('gala_skin','steps_100')
    and not (snapshot->'chestItems' @> jsonb_build_array(i)))
    or exists(select 1 from jsonb_array_elements(snapshot->'chestItems') i group by i->>'id' having count(*)>1)
  then raise exception 'invalid inventory'; end if;

  if expected is not null and (snapshot->>'realDay')::int < (prior->>'realDay')::int
    then raise exception 'progress regression'; end if;
  age:=least(72,9+d);
  version:=greatest(clock_timestamp(),previous_version+interval '1 millisecond');
  if expected is null then
    insert into public.chronicles(owner_id,chronicle_code,player_name,creature_id,style,real_day,years,steps,raids_won,defenses_won,rares_completed,last_seen,dados_json)
      values(uid,code,snapshot->>'playerName',snapshot->>'creatureId',snapshot->>'style',d,age,(snapshot->>'steps')::int,0,0,jsonb_array_length(snapshot->'completedRare'),version,snapshot)
      returning last_seen into version;
  else
    update public.chronicles set player_name=snapshot->>'playerName',creature_id=snapshot->>'creatureId',
      style=snapshot->>'style',real_day=d,years=age,steps=(snapshot->>'steps')::int,
      rares_completed=jsonb_array_length(snapshot->'completedRare'),last_seen=version,dados_json=prior||snapshot
      where owner_id=uid and chronicle_code=code and last_seen=expected returning last_seen into version;
    if not found then raise serialization_failure; end if;
  end if;
  return jsonb_build_object('last_seen',version,'pioneer',pioneer,'createdAt',snapshot->'createdAt');
end $function$;

CREATE OR REPLACE FUNCTION public.save_world(snapshot jsonb, expected timestamp with time zone, world_era integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  today date:=(now() at time zone 'UTC'-interval '10 hours')::date;
  d int;
  e int;
  c public.chronicles;
  j jsonb:='{}';
  result jsonb;
  delta int;
  trial int;
  n int;
  prior_count int;
  day_count int;
  starting boolean;
  prev_charges int;
  due bigint;
  regen int;
  next_due bigint;
  gained int:=0;
  server_ms bigint:=floor(extract(epoch from clock_timestamp())*1000);
  active_id text;
  previous_id text;
  fresh boolean;
  base jsonb;
  runes_result jsonb;
begin
 perform aeterna_private.gate('save',snapshot); perform wealth.military_guard();
  if public.pin_ready() is not true then raise insufficient_privilege; end if;
  perform aeterna_private.roll_world();
  perform 1 from aeterna_private.world for share;
  select era,day into e,d from aeterna_private.life_calendar_at(now());
  trial:=greatest(0,d-60);
  if e is distinct from world_era or (snapshot->>'realDay')::int is distinct from d
     or (snapshot->>'raptureDay')::int is distinct from trial
     or (snapshot->>'dailyResetKey')::date is distinct from today then raise serialization_failure; end if;
  if expected is not null then
    select * into c from public.chronicles where owner_id=auth.uid() for update;
    if not found or c.last_seen is distinct from expected then raise serialization_failure; end if;
    j:=c.dados_json;
  end if;
  -- Preserve existing titles and birthdays, including legacy sessions.
  if d<26 and expected is not null and not(coalesce(snapshot->'unlockedTitles','[]') <@ coalesce(j->'unlockedTitles','[]')) then
    snapshot:=jsonb_set(snapshot,'{unlockedTitles}',coalesce(j->'unlockedTitles','[]'));
    snapshot:=jsonb_set(snapshot,'{activeTitle}',coalesce(j->'activeTitle','""'));
  end if;
  if expected is not null then
    snapshot:=jsonb_set(snapshot,'{celebratedBirthdays}',coalesce((select jsonb_agg(v order by v) from (select distinct value::int v from jsonb_array_elements_text(coalesce(j->'celebratedBirthdays','[]')||coalesce(snapshot->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' and value::int between 11 and 9+d) s),'[]'));
  end if;
  fresh:=coalesce(j->>'dailyResetKey','')<>today::text;
  prior_count:=coalesce((j->>'expeditionsTotal')::int,0);
  day_count:=case when fresh then 0 else coalesce((j->>'expeditionsToday')::int,0) end;
  delta:=(snapshot->>'expeditionsTotal')::int-prior_count;
  n:=(snapshot->>'expeditionCharges')::int;
  active_id:=snapshot->'expeditionActive'->>'id';
  previous_id:=j->'expeditionActive'->>'id';
  starting:=active_id is not null and previous_id is null;
  prev_charges:=case when fresh then 5-(previous_id is not null)::int
    else least(5,coalesce((j->>'expeditionCharges')::int,0)) end;
  due:=case when fresh or prev_charges=5 then 0 else coalesce((j->>'expeditionChargeRegenAt')::bigint,0) end;
  regen:=floor(600000*(100-wealth.rune_utility(j,'Vitalidade'))/100);

  if due>0 and j->>'part1Version'='4' then
    due:=due-(case when aeterna_private.rune_bonus(j,'Vitalidade')>=6 then 270000 else 300000 end);
  end if;
  next_due:=coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0);
  if not fresh and due>0 and due<=server_ms+3000 then
    gained:=1+((server_ms+3000-due)/regen)::int;
    prev_charges:=least(5,prev_charges+gained);
  end if;
  if coalesce((j->>'part1Version')::int,2)<3 then due:=least(due,server_ms+regen); end if;
  if n<5 then
    if (due=0 or prev_charges=5) and next_due<server_ms+regen-30000 then raise exception 'early recharge'; end if;
    if due>0 and next_due<due then raise exception 'timer moved backwards'; end if;
    if n+starting::int>(j->>'expeditionCharges')::int
      and next_due<due+regen*(n+starting::int-(j->>'expeditionCharges')::int)
      and prev_charges<5 then raise exception 'reused recharge'; end if;
  end if;
  if snapshot->>'part1Version' is distinct from '7' or n is null or n<0
    or n>prev_charges-starting::int
    or (starting and (day_count>=10 or coalesce(j->'expeditionHistory','[]') @> jsonb_build_array(jsonb_build_object('id',active_id))))
    or (previous_id is not null and trial=0 and delta=0 and previous_id is distinct from active_id)
    or (active_id is not null and jsonb_typeof(snapshot->'expeditionActive'->'rounds') is distinct from 'array' and starting)
    or (n<5 and coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0)<=0)
    or (n=5 and coalesce((snapshot->>'expeditionChargeRegenAt')::bigint,0)<>0)
    then raise exception 'charge transition'; end if;
  if delta is null or delta not between 0 and 1 or n is null or n not between 0 and 5
    or (snapshot->>'expeditionsToday')::int is distinct from day_count+delta or day_count+delta>10
    or (delta=1 and (trial>0 or j->'expeditionActive'->>'id' is null
       or snapshot->'expeditionHistory'->0->>'id' is distinct from j->'expeditionActive'->>'id'
       or snapshot->'expeditionActive'->>'id' is not null))
    or (trial>0 and (snapshot->'expeditionActive'->>'id' is not null or snapshot->'alliance'->'members' is not null))
    then raise exception 'expedition limits'; end if;
  if expected is null and (n<>5 or active_id is not null or jsonb_array_length(snapshot->'completedRare')>0
     or jsonb_array_length(snapshot->'unlockedTitles')>0 or jsonb_array_length(snapshot->'runeInventory')>0)
     then raise exception 'invalid initial inventory'; end if;
  if (snapshot->>'raidsWon')::int is distinct from coalesce(c.raids_won,0)
     or (snapshot->>'defensesWon')::int is distinct from coalesce(c.defenses_won,0)
     or (snapshot->>'farmSessionsToday')::int>4 then raise exception 'protected counters'; end if;
  if not (snapshot->'completedRare' @> coalesce(j->'completedRare','[]'))
     or (select count(distinct v) from jsonb_array_elements_text(snapshot->'completedRare') v)<>jsonb_array_length(snapshot->'completedRare')
     or exists(select from jsonb_array_elements_text(snapshot->'completedRare') v
       where not coalesce(j->'completedRare','[]') ? v and (trial>0 or d<case v
       when 'r1' then 10 when 'r2' then 18 when 'r3' then 28 when 'r4' then 40 when 'r5' then 48 when 'r6' then 56 else 99 end))
    then raise exception 'rare schedule'; end if;
  if not (snapshot ? 'raptureCompletedDays') then raise exception 'missing trials'; end if;
  if coalesce(snapshot->'raptureCompletedDays','[]')<>coalesce(j->'raptureCompletedDays','[]') then
    if trial=0 or coalesce(j->'raptureCompletedDays','[]') @> jsonb_build_array(trial)
       or snapshot->'raptureCompletedDays' is distinct from coalesce(j->'raptureCompletedDays','[]')||jsonb_build_array(trial)
       or (j->>'raptureDay')::int is distinct from trial or j->'raptureTrial'->>'end' is null
       or (j->'raptureTrial'->>'end')::bigint>server_ms+1000
       or coalesce(jsonb_array_length(j->'raptureTrial'->'answers'),0)=0
       then raise exception 'trial unavailable'; end if;
  end if;
  if trial>0 and coalesce((snapshot->>'raptureHourLocked')::boolean,false) and (coalesce((snapshot->>'raptureScheduleAt')::bigint,0) < (aeterna_private.life_clock(now())->>'nextBirthday')::bigint-86400000 or coalesce((snapshot->>'raptureScheduleAt')::bigint,0)+420000+(trial-1)*30000 > (aeterna_private.life_clock(now())->>'nextBirthday')::bigint) then raise exception 'trial schedule outside life day';end if;
 if snapshot->'raptureTrial'->>'start' is not null then
    if trial=0 or snapshot->>'raptureScheduleAt' is null
       or snapshot->'raptureCompletedDays' @> jsonb_build_array(trial)
       or not coalesce((snapshot->>'raptureHourLocked')::boolean,false)
       or (snapshot->'raptureTrial'->>'start')::bigint not between (snapshot->>'raptureScheduleAt')::bigint and (snapshot->>'raptureScheduleAt')::bigint+300000
       or (snapshot->'raptureTrial'->>'end')::bigint>(aeterna_private.life_clock(now())->>'nextBirthday')::bigint or (snapshot->'raptureTrial'->>'start')::bigint>server_ms+1000
       or (snapshot->'raptureTrial'->>'end')::bigint-(snapshot->'raptureTrial'->>'start')::bigint
         is distinct from 420000+(trial-1)*30000
       or (j->'raptureTrial'->>'start' is null and (snapshot->'raptureTrial'->>'start')::bigint<extract(epoch from now())*1000-30000)
       or (coalesce((j->>'raptureDay')::int,0)=trial and j->'raptureTrial'->>'start' is not null and j->'raptureTrial'->>'start'<>snapshot->'raptureTrial'->>'start')
       then raise exception 'trial clock'; end if;
  end if;
  if snapshot->'raptureCompletedDays' is distinct from j->'raptureCompletedDays' and trial>0
    and snapshot->'raptureCompletedDays' @> jsonb_build_array(trial) and
    coalesce((snapshot->'raptureResults'->trial::text->>'pts')::int,0) not between 1 and
      (case trial when 1 then 703 when 2 then 748 else 853 end)
    then raise exception 'invalid trial award'; end if;
  runes_result:=wealth.authoritative_runes(j,snapshot,d,fresh,server_ms,case when expected is not null then floor(extract(epoch from expected)*1000)::bigint end);
  snapshot:=runes_result->'snapshot';
  -- Reutiliza validação de inventário, propriedade, versão, PIN e bônus de pioneiro.
  base:=case when expected is null then snapshot||'{"realDay":1,"raptureDay":0}'::jsonb else snapshot end;
  result:=aeterna_private.save_chronicle(base,expected);
 if expected is null and exists(select from wealth.homes where era=e and owner_id=auth.uid() and generation>0) then
   select dados_json into snapshot from public.chronicles where owner_id=auth.uid();
   result:=result||jsonb_build_object('transcended',true,'pioneer',false,'chestItems',snapshot->'chestItems','shieldExpiresAt',snapshot->'shieldExpiresAt','shieldDays',snapshot->'shieldDays','autoProtHours',snapshot->'autoProtHours','galaSkinEquipped',snapshot->'galaSkinEquipped');
 end if;
  update public.chronicles set real_day=d,
    years=least(72,9+d),
    dados_json=dados_json||jsonb_build_object('realDay',d,'raptureDay',trial)
    where owner_id=auth.uid() and (real_day<>d or years<>least(72,9+d));
  select dados_json into base from public.chronicles where owner_id=auth.uid();
  result:=result||jsonb_build_object('unlockedTitles',base->'unlockedTitles','activeTitle',base->'activeTitle','legacyHonorTitles',base->'legacyHonorTitles','honorProgress',base->'honorProgress','ravenaSeen',base->'ravenaSeen');
  return result||jsonb_build_object('expeditionRune',case when delta=1 then snapshot->'expeditionHistory'->0->'rune' end,'expeditionId',case when delta=1 then previous_id end,'runeInventory',snapshot->'runeInventory','equippedRunes',snapshot->'equippedRunes','awardedRunes',runes_result->'awarded','aureos',coalesce((select gold from wealth.homes where owner_id=auth.uid() and era=e),0));
exception when serialization_failure then raise sqlstate 'PT409' using message='STALE_STATE';
end $function$;

CREATE OR REPLACE FUNCTION wealth.chronicle_rewards()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare j jsonb:=coalesce(new.dados_json,'{}'); o jsonb; d int; daykey text; k text; n int; p int; cap int; item jsonb; olditem jsonb; active jsonb;
begin
 if new.owner_id is null then return new;end if;
 d:=least(63,coalesce(aeterna_private.life_day(new.chronicle_code,now()),1));
 daykey:=case when coalesce((select legacy_anchor from aeterna_private.chronicle_life where code=new.chronicle_code),false) then d::text else 'civil:'||((now() at time zone 'UTC'-interval '10 hours')::date)::text end||':';
 if tg_op='INSERT' then
   if new.steps=120 then perform earn(new.chronicle_code,'pioneer',12);end if;
   return new;
 end if;
 if old.owner_id is distinct from new.owner_id or new.chronicle_code is distinct from old.chronicle_code then return new;end if;
 o:=coalesce(old.dados_json,'{}');
 if d<=60 then
   if coalesce((j->>'expeditionsTotal')::int,0)=coalesce((o->>'expeditionsTotal')::int,0)+1
     and o#>>'{expeditionActive,id}' is not null and j#>>'{expeditionHistory,0,id}'=o#>>'{expeditionActive,id}' then
     p:=case j#>>'{expeditionHistory,0,outcome}' when 'ceiling' then 50 when 'standard' then 30 else 20 end;
     -- Sabedoria agora reduz fabricação, não concede Áureos.
     if coalesce((j#>>'{p22,echoCount}')::int,0) between 1 and 2 and j#>>'{p22,echoKey}'=j->>'dailyResetKey'
        and (j#>>'{p22,echoKey}' is distinct from o#>>'{p22,echoKey}' or coalesce((j#>>'{p22,echoCount}')::int,0)=coalesce((o#>>'{p22,echoCount}')::int,0)+1) then p:=p+10;end if;
     perform earn(new.chronicle_code,'exp:'||(j->>'expeditionsTotal'),p::numeric/10);
   end if;
   if o#>>'{farmActive,startedAt}' is not null and
     (j#>>'{farmActive,startedAt}' is null or (
       j#>>'{farmActive,startedAt}' is distinct from o#>>'{farmActive,startedAt}'
       and j->>'dailyResetKey'=o->>'dailyResetKey'
       and (j->>'farmSessionsToday')::int=(o->>'farmSessionsToday')::int+1
       and (j->>'farmSessionsToday')::int<=4
       and (j#>>'{farmActive,startedAt}')::bigint >= (o#>>'{farmActive,endsAt}')::bigint
       and (j#>>'{farmActive,startedAt}')::bigint<=extract(epoch from clock_timestamp())*1000+3000
       and (j#>>'{farmActive,endsAt}')::bigint-(j#>>'{farmActive,startedAt}')::bigint=150000
       and (j->>'farmStepsToday')::int=(o->>'farmStepsToday')::int+10))
     and (o#>>'{farmActive,endsAt}')::bigint<=extract(epoch from clock_timestamp())*1000
     and coalesce((o->>'farmSessionsToday')::int,0) between 1 and 4 then
     perform earn(new.chronicle_code,daykey||'farm:'||(o->>'farmSessionsToday'),1);
   end if;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedDaily','[]')) where value ~ '^c[0-2]_(b|s|se|a)[12]$' loop
     if left(k,2)='c'||((((select day from aeterna_private.calendar_at(now()))-1)%2)+1)::text and (not (coalesce(o->'completedDaily','[]') ? k) or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
       if right(k,1)='2' and substring(k from 4 for length(k)-4)=(case new.style when 'Bastião' then 'b' when 'Sombra' then 's' when 'Sentinela' then 'se' else 'a' end) then
         perform earn(new.chronicle_code,daykey||'daily:style',5);
       end if;
     end if;
   end loop;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedRare','[]')) where value ~ '^r[1-6]$' loop
     n:=right(k,1)::int;
     if d>=(array[10,18,28,40,48,56])[n] and not(coalesce(o->'completedRare','[]') ? k) then perform earn(new.chronicle_code,'rare:'||k,case when (select activated_at from aeterna_private.rare_release where singleton) is null then (array[10,15,20,25,30,35])[n] else coalesce((select reward from aeterna_private.rare_attempts where owner_id=new.owner_id and code=new.chronicle_code and mission=n),0) end);end if;
   end loop;
   if d between 45 and 60 and jsonb_array_length(coalesce(j->'apprentices','[]'))>jsonb_array_length(coalesce(o->'apprentices','[]')) then
     perform earn(new.chronicle_code,'apprentice:'||least(2,jsonb_array_length(j->'apprentices')),1.5);
   end if;
 end if;
 for n in select distinct value::int from jsonb_array_elements_text(coalesce(j->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' loop
   if n between 11 and least(new.years,72) and not(coalesce(o->'celebratedBirthdays','[]') @> jsonb_build_array(n)) then perform earn(new.chronicle_code,'birthday:'||n,5);end if;
 end loop;
 if d=63 and j->>'eraBonusClaimed'='true' and o->>'eraBonusClaimed' is distinct from 'true' then perform earn(new.chronicle_code,'era_blessing',50);end if;
 for item in select value from jsonb_array_elements(coalesce(j->'chestItems','[]')) where value->>'type'='steps_100' and value->>'used'='true' loop
   select value into olditem from jsonb_array_elements(coalesce(o->'chestItems','[]')) where value->>'id'=item->>'id' limit 1;
   if olditem is not null and olditem->>'used' is distinct from 'true' then perform earn(new.chronicle_code,'gift:'||(item->>'id'),10);end if;
 end loop;
 if d between 61 and 63 then
   n:=d-60;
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
       perform earn(new.chronicle_code,d::text||':eternal:'||k||':'||n,p::numeric/10);
     end if;
   end if;
 end if;
 return new;
end$function$;

CREATE OR REPLACE FUNCTION wealth.finish_production(t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare x production_jobs;a homes;slot_name text;i int;msg text;
begin
 for x in select j.* from production_jobs j join homes z on z.id=j.h
   where j.due<=t and z.era=(select current_era from aeterna_private.world)
   order by j.due,j.h,j.kind,j.job_key for update of j loop
   select * into strict a from homes where id=x.h for update;
   if x.kind='craft' then
     perform put(x.h,x.item,1);
     if a.owner_id is not null then
       insert into aeterna_private.honor_crafts(code,item,tier) select a.code,c.id,c.tier from catalog c where c.id=x.item and c.kind in ('gear','counter') and c.recipe is not null and c.tier is not null on conflict do nothing;
     end if;
     select 'Fabricação concluída: '||label,slot into msg,slot_name from catalog where id=x.item;
     if a.owner_id is null and slot_name is not null and not exists(select from places where h=x.h and slot=slot_name)
       then perform place(x.h,x.item,slot_name);end if;
   elsif x.kind='home' then
     update homes set home=greatest(home,x.target) where id=x.h;
     msg:='Habitat evoluído ao nível '||x.target;
   elsif x.kind='depot' then
     update homes set depot=greatest(depot,x.target) where id=x.h;
     msg:='Armazém ampliado ao nível '||x.target;
     perform flush(x.h);
   elsif x.kind='fort' then
     i:=x.job_key::int;
     update homes set forts[i]=greatest(forts[i],x.target) where id=x.h;
     if a.owner_id is null and not (i=any(a.armed)) and cardinality(a.armed)<2 then
       update homes set armed=array_append(armed,i) where id=x.h;
     end if;
     msg:='Defesa '||i||' concluída no nível '||x.target;
   end if;
   update homes set revision=revision+1 where id=x.h;
   insert into notices(h,at,body) values(x.h,t,msg);
   delete from production_jobs where h=x.h and kind=x.kind and job_key=x.job_key;
 end loop;
end$function$;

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
 and (jsonb_array_length(j->'unlockedTitles')>=1 or exists(select from aeterna_private.honor_legacy where code=j->>'chronicleCode' and jsonb_array_length(titles)>=1))
 and j->'raptureCompletedDays' @> '[1,2,3]'::jsonb
 and coalesce((select insignias from wealth.military_progress where owner_id=u),0)>=wealth.amaravati_insignias_goal(),false)
$function$;

CREATE OR REPLACE FUNCTION wealth.map_profile_pre_duel(z wealth.homes, a wealth.homes, d integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select jsonb_build_object('id',z.id,'code',z.code,'name',coalesce(c.player_name,bot.name,z.nickname),'people',coalesce(c.creature_id,bot.persona,z.people),
 'style',coalesce(c.style,bot.style,z.style),'power',coalesce((select power from public.world_profiles() where code=z.code),(select (j->>'power')::int from aeterna_private.agent_profiles() j where j->>'code'=z.code),0),
 'phase',case when c.is_divo then 'Divo' when c.is_eternal then 'Etéreo' else aeterna_private.life_phase(wealth.home_life_day(z,now())) end,
 'titles',coalesce((select jsonb_agg(v) from jsonb_array_elements_text(coalesce(c.dados_json->'unlockedTitles','[]')) v where v like c.creature_id||'_honor_%'),'[]'::jsonb),
 'active_title',(select case when c.dados_json->>'portraitVariant'='f' then t.female else t.male end from aeterna_private.honor_catalog t where t.people=c.creature_id and coalesce(c.dados_json->'unlockedTitles','[]') ? (t.people||'_honor_'||t.category) and c.dados_json->>'activeTitle'=case when c.dados_json->>'portraitVariant'='f' then t.female else t.male end limit 1),'alliance',exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=z.code and p.era=z.era),
 'relation',case when z.id=a.id then 'self' when coalesce(wealth.home_life_day(z,now()),64) not between 6 and 60 then 'protected' when exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era where p.actor=a.code and p.target=z.code and p.era=z.era) then 'ally' when exists(select from aeterna_private.conflicts f where f.era=z.era and ((f.actor=a.code and f.target=z.code) or (f.actor=z.code and f.target=a.code))) then 'rival' else 'neutral' end)
 from (select 1) seed left join public.chronicles c on c.owner_id=z.owner_id and c.chronicle_code=z.code
 left join aeterna_private.autonomous_agents bot on bot.code=z.code and bot.active
$function$;

