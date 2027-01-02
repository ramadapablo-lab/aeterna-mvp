-- 069 — honra territorial, fortificações especializadas e convergência por raridade
-- Asserções e backup direcionado na mesma transação.
begin;
select pg_advisory_xact_lock(7283120);
select pg_advisory_xact_lock(201955);
do $guard$ begin
 if exists(select 1 from wealth.military_battles where status in ('preparing','pending')) then raise exception 'Batalha em andamento: aguarde';end if;
 if exists(select 1 from wealth.production_jobs where kind='fort' or item in ('arch','garden','fountain')) then raise exception 'Produção legada em andamento: aguarde';end if;
 if exists(select 1 from wealth.orders where item in ('arch','garden','fountain') and qty>0 and expires>now()) then raise exception 'Ofertas legadas em andamento: aguarde';end if;
 if exists(select 1 from wealth.homes where cardinality(forts)<>4 or coalesce(forts[4],0)>0) then raise exception 'Fortificações legadas fora da migração verificada';end if;
end $guard$;
create table wealth.release_069_backup (section text primary key, payload jsonb not null);
revoke all on wealth.release_069_backup from public, anon, authenticated;
insert into wealth.release_069_backup values
 ('homes',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'forts',forts,'armed',armed,'gold',gold,'revision',revision)),'[]') from wealth.homes)),
 ('stock',(select coalesce(jsonb_agg(to_jsonb(s)),'[]') from wealth.stock s where item in ('arch','garden','fountain'))),
 ('places',(select coalesce(jsonb_agg(to_jsonb(p)),'[]') from wealth.places p where item in ('arch','garden','fountain'))),
 ('catalog',(select jsonb_agg(to_jsonb(c)) from wealth.catalog c where id in ('arch','garden','fountain'))),
 ('rules',(select jsonb_build_object('defense_cost',defense_cost) from wealth.rules));
insert into wealth.release_069_backup select 'functions',jsonb_agg(pg_get_functiondef(p.oid)) from pg_proc p join pg_namespace n on p.pronamespace=n.oid where n.nspname in ('wealth','public','aeterna_private') and p.proname in ('military_result','military_rules','military_snapshot','military_team','rune_converge','queue_production','production_times','riches','bot_economy','place','autonomous_combat','agent_turn');
alter table wealth.homes alter column forts set default array[0,0,0,0,0];
update wealth.homes set forts=array[forts[1],forts[2],forts[3],0,0],armed=array(select i from unnest(armed) i where i between 1 and 3),revision=revision+1;
update wealth.rules set defense_cost=array[1000,2500,5000,9000];
-- Retirar somente decoração sem utilidade; compensação pelo preço integral de catálogo, incluindo instalados.
update wealth.homes h set gold=h.gold+x.refund,revision=h.revision+1 from
 (select s.h,sum((s.qty+s.waiting)::bigint*c.price) refund from wealth.stock s join wealth.catalog c on c.id=s.item where s.item in ('arch','garden','fountain') group by s.h) x where h.id=x.h;
delete from wealth.places where item in ('arch','garden','fountain');
delete from wealth.stock where item in ('arch','garden','fountain');
update wealth.catalog set price=null,recipe=null,tradable=false where id in ('arch','garden','fountain');
CREATE OR REPLACE FUNCTION wealth.military_result(mode text, attackers jsonb, defenders jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a jsonb;b jsonb;cfg jsonb:=military_rules();duel boolean;ap bigint;dp bigint;ac bigint;dc bigint;
 a_count int;b_count int;honor boolean;power_ok boolean;numbers_ok boolean;outcome text;
begin
 if mode is null or mode not in ('attack','raid','duel','alliance_duel') then raise exception 'Modalidade inválida';end if;
 if jsonb_typeof(attackers) is distinct from 'array' or jsonb_typeof(defenders) is distinct from 'array' then raise exception 'Participação inválida';end if;
 a_count:=jsonb_array_length(attackers);b_count:=jsonb_array_length(defenders);
 if exists(select from jsonb_array_elements(attackers||defenders) j where j->>'code' is not null group by j->>'code' having count(*)>1) then raise exception 'Participante repetido';end if;
 if mode='duel' and (a_count<>1 or b_count<>1) then raise exception 'Duelo individual exige dois participantes';end if;
 duel:=mode in ('duel','alliance_duel');
 a:=military_team(attackers,'attack',mode='alliance_duel',false);
 b:=military_team(defenders,'defense',mode='alliance_duel',mode='raid');
 ac:=military_counter_loss(a,b);dc:=military_counter_loss(b,a);
 ap:=(a->>'personal')::bigint-ac;
 dp:=(b->>'personal')::bigint-dc+(b->>'territorial')::bigint;
 outcome:=case when ap>dp then 'attack' when duel and ap=dp then 'draw' else 'defense' end;
 if not duel then
   power_ok:=((b->>'power')::bigint+(b->>'territorial')::bigint)*100 >= (a->>'power')::bigint*(cfg->>'honor_pct')::int;
   numbers_ok:=not(a_count>=3 and b_count=1);honor:=power_ok and numbers_ok;
 end if;
 return jsonb_build_object('version',cfg->>'version','formula','100+30','mode',mode,'outcome',outcome,'attack_points',ap,'defense_points',dp,
  'attack_counter_loss',ac,'defense_counter_loss',dc,'attack_team',a,'defense_team',b,
  'honorable',honor,'honor_power_ok',power_ok,'honor_numbers_ok',numbers_ok,
  'honor_defense_power',case when not duel then (b->>'power')::bigint+(b->>'territorial')::bigint end,
  'honor_required_defense_power',case when not duel then ceil((a->>'power')::numeric*(cfg->>'honor_pct')::int/100)::bigint end);
end$function$;

CREATE OR REPLACE FUNCTION wealth.military_rules()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
 select '{
  "version":"B2-1","combat_formula":"100+30","age_curve":[[1,100],[10,250],[15,400],[20,500],[30,600],[40,550],[50,450],[60,350]],"loot_curve":[[50,0],[60,2],[70,5],[80,10],[90,15],[100,20],[110,30],[125,45],[150,60],[175,75],[200,90]],
  "attack_weights":[3,2,1],"defense_weights":[1,2,3],
  "style_attack":{"Sombra":20,"Arcanista":15},"style_defense":{"Bastião":20,"Arcanista":5},"gear_multiplier":1,"speed_multiplier":1,
  "gear_attack_pct":{"generic":{"attack":100,"defense":0,"speed":70,"focus":30},"racial":{"attack":90,"defense":10,"speed":60,"focus":40}},
  "gear_revision":2,"counter_multiplier":1,"rune_points":[50,100,200,400,800,1600],
  "habitat_points":[100,250,500,1000],"sentinel_points":[40,100,200,400],
  "fort_points":[50,100,200,400],"fort_specializations":[[50,100,200,400],[50,100,200,400],[25,50,100,200],[30,60,120,240],[40,80,160,320]],"fort_revision":1,"rune_convergence_values":{"Fortuna":10,"Sabedoria":20,"Vitalidade":30,"Abissal":40,"Guardião":50,"Fúria":60,"Divindade":70},"decor_points":[25,50,75,100,150,200],
  "support_pct":15,"honor_pct":55,"max_members":4,
  "attack_seconds":30,"duel_seconds":60,"alliance_duel_seconds":120,
  "post_attack_seconds":900,"cancel_attack_seconds":900,"duel_retry_seconds":600,
  "ranking_window_seconds":21600,"cowardice_seconds":86400,
  "normal_loot_pct":90,"dishonorable_loot_pct":20,
  "warehouse_protection":[10,20,35,50,65,80],"attack_leader_share":70,
  "inherit_attack_pct":50,"inherit_defense_pct":60
 }'::jsonb
$function$;

CREATE OR REPLACE FUNCTION wealth.military_snapshot(w bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes; j jsonb; style_name text; d int; equipment jsonb; counters jsonb; fortlevels int[];decor int;cfg jsonb:=military_rules();spec jsonb; f_attack int:=0; f_defense int:=0; f_counter int:=0; f_move int:=0;
begin
 select * into strict a from homes where id=w and era=(select current_era from aeterna_private.world);
 d:=coalesce(wealth.home_life_day(a,now()),64);
 if a.owner_id is null then
   select gear,style into strict j,style_name from aeterna_private.autonomous_agents where code=a.code and active;
 else
   select dados_json,style into strict j,style_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code;
 end if;
 select jsonb_build_object('attack',coalesce(sum(points.attack),0),'defense',coalesce(sum(points.defense),0)) into equipment
 from places p join catalog c on c.id=p.item
 cross join lateral wealth.gear_points(c.effect,c.value,c.people) points
 where p.h=w and c.kind='gear' and p.slot=c.slot and c.effect in ('attack','defense','speed','focus');
 -- Contrapeso em pontos, maior item por estilo (não empilha dois iguais).
 select coalesce(jsonb_object_agg(effect,v),'{}') into counters from (
  select c.effect,greatest(0,c.value) v
  from places p join catalog c on c.id=p.item where p.h=w and c.kind='counter'
  and p.slot in ('natural','choice') and c.effect in ('Bastião','Sombra','Sentinela','Arcanista') order by c.value desc,p.slot,c.id limit 1
 ) s;
 select coalesce(array_agg(a.forts[i]),'{}') into fortlevels from
 (select distinct u i from unnest(a.armed) u where u=1) s;
 select coalesce(sum(v),0)::int into decor from (select c.military_defense_points v from places p join catalog c on c.id=p.item where p.h=w and p.slot~'^d[0-9]+$' and c.kind='decor' and c.recipe is not null order by v desc limit 4) q;
 spec:=military_components(style_name,d,j,equipment||jsonb_build_object('counters',counters),a.home,fortlevels,decor,a.inherited_attack,a.inherited_defense);
 if 2=any(a.armed) then f_attack:=coalesce((cfg->'fort_specializations'->1->>(a.forts[2]-1))::int,0);end if;
 if 3=any(a.armed) and counters<>'{}'::jsonb then f_counter:=coalesce((cfg->'fort_specializations'->2->>(a.forts[3]-1))::int,0);end if;
 if 4=any(a.armed) and (spec->'defense_detail'->>'runes')::int>0 then f_defense:=coalesce((cfg->'fort_specializations'->3->>(a.forts[4]-1))::int,0);end if;
 if 5=any(a.armed) then f_move:=coalesce((cfg->'fort_specializations'->4->>(a.forts[5]-1))::int,0)/2;end if;
 return spec||jsonb_build_object('raid_fort_attack',f_attack+f_move,'raid_fort_defense',f_defense+f_move,'raid_fort_counter',f_counter)
  ||jsonb_build_object('code',a.code,'generation',a.generation,'portrait_variant',wealth.portrait_variant(a),'portrait_tier',wealth.portrait_tier(d),'portrait_people',a.people);
end$function$;

CREATE OR REPLACE FUNCTION wealth.military_team(members jsonb, side_name text, full_team boolean, territorial_allowed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare x record;y record;rate int;p bigint;pow bigint;territory bigint:=0;
 snap jsonb;fa int;fd int;fc int; total bigint:=0;power bigint:=0;by_style jsonb:='{}';counters jsonb:='{}';detail jsonb:='[]';st text;
begin
 if jsonb_typeof(members) is distinct from 'array' or jsonb_array_length(members) not between 1 and 4
 or side_name not in ('attack','defense','duel') then raise exception 'Participação inválida';end if;
 for x in select value v,ordinality ord from jsonb_array_elements(members) with ordinality loop
   if x.v->>'version' is distinct from military_rules()->>'version' then raise exception 'Versão de combate inválida';end if;
   snap:=x.v;
   if x.ord=1 and territorial_allowed and side_name='defense' then
     fa:=coalesce((snap->>'raid_fort_attack')::int,0);fd:=coalesce((snap->>'raid_fort_defense')::int,0);fc:=coalesce((snap->>'raid_fort_counter')::int,0);
     snap:=snap||jsonb_build_object('attack',(snap->>'attack')::bigint+fa,'defense',(snap->>'defense')::bigint+fd,'power',((snap->>'attack')::bigint+fa+(snap->>'defense')::bigint+fd)/2,
       'counters',(select coalesce(jsonb_object_agg(key,value::bigint+fc),'{}') from jsonb_each_text(coalesce(snap->'counters','{}'))));
   end if;
   st:=snap->>'style';if st is null or st not in ('Bastião','Sombra','Sentinela','Arcanista') then raise exception 'Estilo inválido';end if;
   rate:=case when x.ord=1 or full_team then 100 else (military_rules()->>'support_pct')::int end;
   p:=(case when side_name in ('attack','duel') then (snap->>'attack')::bigint+(snap->>'defense')::bigint*30/100
          else (snap->>'defense')::bigint+(snap->>'attack')::bigint*30/100 end)*rate/100;pow:=(snap->>'power')::bigint*rate/100;
   if p is null or p<0 or pow is null or pow<0 then raise exception 'Pontos inválidos';end if;
   total:=total+p;power:=power+pow;
   by_style:=by_style||jsonb_build_object(st,coalesce((by_style->>st)::bigint,0)+p);
   for y in select key,value from jsonb_each_text(coalesce(snap->'counters','{}')) loop
     counters:=counters||jsonb_build_object(y.key,coalesce((counters->>y.key)::bigint,0)+greatest(0,y.value::bigint)*rate/100);
   end loop;
   if x.ord=1 and territorial_allowed and side_name='defense' then territory:=greatest(0,(snap->>'territorial')::bigint);end if;
   detail:=detail||jsonb_build_array(jsonb_build_object('code',snap->>'code','portrait_variant',snap->>'portrait_variant','portrait_tier',snap->'portrait_tier','portrait_people',snap->>'portrait_people','generation',coalesce((snap->>'generation')::int,0),'style',st,'points',p,'attack',(snap->>'attack')::bigint,'defense',(snap->>'defense')::bigint,'rate',rate,'power',pow,'principal',x.ord=1));
 end loop;
 return jsonb_build_object('personal',total,'power',power,'territorial',territory,'by_style',by_style,'counters',counters,'members',detail);
end$function$;

CREATE OR REPLACE FUNCTION public.rune_converge(ids text[], expected timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.chronicles;inv jsonb;selected jsonb;new_rune jsonb;typ text;tier int;stamp timestamptz;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 perform wealth.military_guard();
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 select * into strict c from public.chronicles where owner_id=auth.uid() for update;
 if expected is null or c.last_seen is distinct from expected then raise serialization_failure;end if;
 if coalesce(cardinality(ids),0)<>4 or (select count(distinct x) from unnest(ids) x)<>4 then raise exception 'Selecione quatro runas diferentes';end if;
 inv:=coalesce(c.dados_json->'runeInventory','[]');
 select jsonb_agg(r) into selected from jsonb_array_elements(inv) r where r->>'instanceId'=any(ids);
 if coalesce(jsonb_array_length(selected),0)<>4 then raise exception 'Runas não encontradas';end if;
 tier:=(selected->0->>'rarity')::int;
 select r->>'type' into typ from jsonb_array_elements(selected) r order by (wealth.military_rules()->'rune_convergence_values'->>(r->>'type'))::int desc nulls last limit 1;
 if typ is null or typ not in ('Fúria','Guardião','Fortuna','Sabedoria','Vitalidade','Abissal','Divindade') or tier is null or tier not between 0 and 4
 or exists(select from jsonb_array_elements(selected) r where not coalesce((wealth.military_rules()->'rune_convergence_values') ? (r->>'type'),false) or (r->>'rarity')::int is distinct from tier)
 or exists(select from unnest(ids) i where c.dados_json->'equippedRunes' ? i) then raise exception 'Quatro runas da mesma raridade, desequipadas e abaixo de Ancestral';end if;
 stamp:=greatest(clock_timestamp(),c.last_seen+interval '1 millisecond');
 new_rune:=jsonb_build_object('id','runa_'||typ,'name','Runa de '||typ,'type',typ,'rarity',tier+1,'instanceId','r-srv-'||gen_random_uuid()::text,'obtainedAt',floor(extract(epoch from stamp)*1000)::bigint);
 select coalesce(jsonb_agg(r),'[]')||jsonb_build_array(new_rune) into inv from jsonb_array_elements(inv) r where not (r->>'instanceId'=any(ids));
 update public.chronicles set dados_json=jsonb_set(c.dados_json,'{runeInventory}',inv),last_seen=stamp where owner_id=c.owner_id;
 return jsonb_build_object('last_seen',stamp,'runeInventory',inv,'rune',new_rune);
end$function$;

CREATE OR REPLACE FUNCTION wealth.queue_production(w bigint, action text, k text, fort_no integer, t timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes;r rules;c catalog;x record;costs jsonb;level int;jkey text;mins int;
begin
 select * into strict a from homes where id=w for update;
 select * into strict r from rules;
 if action='craft' then
   select * into strict c from catalog where id=k and recipe is not null
    and kind in ('gear','counter','decor','aspect','relic') and (people is null or people=a.people);
   level:=greatest(1,least(6,coalesce(c.tier,1)));jkey:=k;costs:=c.recipe;
 elsif action='home' and a.home<4 then
   level:=a.home+1;jkey:='home';costs:=home_recipes()->level::text;
 elsif action='depot' and a.depot<6 then
   level:=a.depot+1;jkey:='depot';costs:=depot_recipes()->level::text;
 elsif action='fort' and fort_no between 1 and 5 and a.forts[fort_no]<4 and a.forts[fort_no]<a.home then
   level:=a.forts[fort_no]+1;jkey:=fort_no::text;costs:=jsonb_build_object('rock',r.defense_cost[level]);
 else raise exception 'Produção inválida ou nível máximo';end if;
 if exists(select from production_jobs where h=w and kind=action and job_key=jkey) then raise exception 'Produção já em andamento';end if;
 mins:=(production_times()->(case when action='craft' and c.kind in ('gear','counter') then 'equipment' else action end)->>(level-1))::int;
 if action='craft' then
   mins:=ceil(mins*(100-coalesce(wealth.rune_utility(coalesce((select dados_json from public.chronicles where owner_id=a.owner_id),(select gear from aeterna_private.autonomous_agents where code=a.code and active)),'Sabedoria'),0))/100.0);
 end if;
 if mins is null or mins<=0 or costs is null then raise exception 'Receita indisponível';end if;
 for x in select key,value from jsonb_each_text(costs) order by key loop
   perform put(w,x.key,-x.value::int);
 end loop;
 insert into production_jobs(h,kind,job_key,item,target,due)
 values(w,action,jkey,case when action='craft' then k end,level,
   accelerated_due(t+make_interval(mins=>mins),t,a.production_boost_until));
end$function$;

CREATE OR REPLACE FUNCTION wealth.production_times()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
 select '{"craft":[10,20,40,60,120,240],"home":[0,1440,4320,10080],"depot":[0,60,240,600,1440,4320],"equipment":[60,120,240,480,720,1440],"fort":[120,300,600,1200]}'::jsonb
$function$;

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
 perform aeterna_private.gate('wealth'); if act is distinct from 'read' then perform wealth.military_guard(); end if;
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict r from rules;
 if r.enabled is not true then raise exception 'Riquezas indisponíveis';end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 t:=clock_timestamp();
 select * into cal from aeterna_private.life_calendar_at(t);
 if cal.era<>(select current_era from aeterna_private.world) then raise exception 'Troca de Era';end if;
 if not exists(select from homes where era=cal.era and owner_id=auth.uid()) or view_name='map' then perform sync_homes(cal.era);end if;
 perform resolve(t);
 select z.* into strict a from homes z join public.chronicles c on z.owner_id=c.owner_id and z.code=c.chronicle_code where z.owner_id=auth.uid() and z.era=cal.era for update of z;
 if act is distinct from 'read' then
   if (req->>'home')::bigint is distinct from a.id or (req->>'rev')::bigint is distinct from a.revision then raise exception 'Estado desatualizado';end if;
   update homes set revision=revision+1 where id=a.id;
 end if;
 if act='read' then null;
 elsif act='collect' then perform send_cart(a.id,k,n,req->>'boost');
 elsif act in ('depot','home','fort','craft') then perform queue_production(a.id,act,k,n,t);
 elsif act='recycle' then perform produce(a.id,k,true);
 elsif act='discard' then
   if n is null or n<1 or not exists(select from catalog where id=k and kind in ('decor','aspect','use')) or (k='seal' and a.seal) then raise exception 'Item não pode ser descartado';end if;
   if free_qty(a.id,k)<n then raise exception 'Retire os itens equipados e confira a quantidade livre antes de descartar';end if;
   perform put(a.id,k,-n);
 elsif act='place' then perform place(a.id,k,req->>'slot');
 elsif act='move' then
   if i not between 1 and r.slots[a.home] or n not between 1 and r.slots[a.home] or i is null then raise exception 'Espaço inválido';end if;
   update places set slot='swap' where h=a.id and slot='d'||i;
   update places set slot='d'||i where h=a.id and slot='d'||n;
   update places set slot='d'||n where h=a.id and slot='swap';
 elsif act='arm' and n between 1 and 5 and a.forts[n]>0 then
   if n=any(a.armed) then update homes set armed=array_remove(armed,n) where id=a.id;
   elsif cardinality(a.armed)<2 then update homes set armed=array_append(armed,n) where id=a.id;
   else raise exception 'Duas defesas já equipadas';end if;
 elsif act='shop' and r.shop then
   if k='aegis' and not r.war then raise exception 'Égide aguarda definição militar';end if;
   select c.price into strict price from catalog c where id=k and c.price>=50 and k<>'seal';
   if (req->>'expected_price')::int is distinct from price then raise exception 'Preço atualizado. Recarregue o Mercado';end if;
   if n not between 1 and 100 or (n<>1 and not exists(select from catalog where id=k and kind='material')) then raise exception 'Quantidade inválida';end if;
   if a.gold<price*n then raise exception 'Áureos insuficientes';end if;
   perform put(a.id,k,n*(select lot from catalog where id=k));
   update homes set gold=gold-price*n where id=a.id;
 elsif act='use' and k in ('produce_10','produce_30','produce_60','produce_180') then
   if not r.shop then raise exception 'Aceleradores ainda indisponíveis';end if;
   perform production_boost_add(a.id,k,n,t);
 elsif act='use' and k in ('wind','breath','collect_60','collect_180') then
   if not r.shop then raise exception 'Aceleradores ainda indisponíveis';end if;
   perform collection_boost_add(a.id,k,n,t);
 elsif act='use' and k in ('small','large','shield_24h','shield_48h') then
   if not r.shop then raise exception 'Proteções ainda indisponíveis';end if;
   perform shield_add(a.id,k,n,t);
 elsif act='use' and k='caravan' then
   if a.caravan_until>t then raise exception 'Caravana já está ativa';end if;
   perform put(a.id,k,-1);update homes set caravan_until=t+interval '24 hours' where id=a.id;
 elsif act='use' and (r.war or (k='cloak' and r.scouting)) then perform activate(a,k,t);
 elsif act='sell' and r.market then perform sell(a.id,k,n,(req->>'price')::int);
 elsif act='cancel' then update orders set qty=0 where id=i and h=a.id;
 elsif act='buy' and r.market then perform buy(a.id,i,n);
 elsif ((act='scout' and r.scouting) or (act='invade' and r.war)) and cal.day between 6 and 60 then
   select * into strict b from homes where id=i and era=a.era and id<>a.id for update;
   if exists(select from aeterna_private.partners p join aeterna_private.partners q on p.actor=q.target and p.target=q.actor and p.era=q.era
     where p.actor=a.code and p.target=b.code and p.era=a.era) then raise exception 'Aliado';end if;
   if coalesce(wealth.home_life_day(b,t),64) not between 6 and 60 then raise exception 'Fase protegida';end if;
   if act='scout' then perform scout(a,b,t);else reply:=invade(a,b,t);end if;
 elsif act in ('say','report','mute','hide','ban') and r.chat and cal.day>5 then perform speak(a,act,i,req->>'body',t);
 elsif act='unmute' and r.chat then delete from muted where h=a.id and other=i;
 else raise exception 'Operação bloqueada';end if;
 perform flush(a.id);
 select * into a from homes where id=a.id;
 admin_ok:=coalesce(public.asc_admin(),false);
 return jsonb_build_object('me',to_jsonb(a)-'owner_id','day',cal.day,'room',room(a.id),'visual',habitat_visual(a.id,t),'result',reply,
 'rules',case when req->>'init'='yes' then (to_jsonb(r)-'words')||jsonb_build_object('home_recipes',home_recipes(),'depot_recipes',depot_recipes(),'military_rules',military_rules(),'production_times',production_times(),'aureos_packs',jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5,'bonus',0,'gifts',aeterna_private.mp_pack_gifts('250')),jsonb_build_object('name','Algibeira de Áureos','gold',500,'brl',10,'bonus',0,'gifts',aeterna_private.mp_pack_gifts('500')),jsonb_build_object('name','Baú de Áureos','gold',1050,'brl',20,'bonus',5,'gifts',aeterna_private.mp_pack_gifts('1050')),jsonb_build_object('name','Cofre de Áureos','gold',1575,'brl',30,'bonus',5,'gifts',aeterna_private.mp_pack_gifts('1575')),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',50,'bonus',10,'gifts',aeterna_private.mp_pack_gifts('2750')),jsonb_build_object('name','Tesouro de Amaravati','gold',5750,'brl',100,'bonus',15,'gifts',aeterna_private.mp_pack_gifts('5750')))) end,
 'catalog',case when req->>'init'='yes' then (select jsonb_object_agg(c.id,to_jsonb(c)) from catalog c) end,
 'stock',(select jsonb_object_agg(item,jsonb_build_array(qty,waiting,free_qty(h,item))) from stock where h=a.id),
 'places',(select jsonb_object_agg(slot,item) from places where h=a.id),
 'production',(select jsonb_agg(j order by j.due,j.kind,j.job_key) from production_jobs j where j.h=a.id),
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
end$function$;

CREATE OR REPLACE FUNCTION wealth.bot_economy(w bigint)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes;r rules;target jsonb;action text;fort_no int:=0;k text;x record;free_carts int;n int;
begin
 select h.* into a from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active and aeterna_private.agent_life_day(b.id,clock_timestamp())<=60
 where h.id=w and h.owner_id is null and h.era=(select current_era from aeterna_private.world) for update of h;
 if not found then return;end if;
 select * into strict r from rules;
 if not (r.enabled and r.bots) or exists(select from production_jobs where h=w) then return;end if;
 if a.home<4 then
  target:=home_recipes()->(a.home+1)::text;action:='home';
 else
  select i into fort_no from generate_series(1,5) i where a.forts[i]<4 order by i limit 1;
  if found then action:='fort';target:=jsonb_build_object('rock',r.defense_cost[a.forts[fort_no]+1]);
  else
   select c.id,c.recipe into k,target from catalog c where c.kind='gear' and c.people is null and c.tier=1
    and not exists(select from places p where p.h=w and p.slot=c.slot) order by c.id limit 1;
   if found then action:='craft';
   elsif a.depot<6 then action:='depot';target:=depot_recipes()->(a.depot+1)::text;end if;
  end if;
 end if;
 if action is null then
  select jsonb_object_agg(id,r.capacity[a.depot]/6) into target from catalog where minutes>0;

 end if;
 perform flush(w);
 if action is not null and not exists(select from jsonb_each_text(target) t where free_qty(w,t.key)<t.value::int) then
  perform queue_production(w,action,k,coalesce(fort_no,0),clock_timestamp());
  update homes set revision=revision+1 where id=w;return;
 end if;
 select greatest(0,r.carts[a.depot]-coalesce(sum(carts),0)::int) into free_carts from trips where h=w;
 for x in select c.id,c.yield,greatest(0,t.value::int-free_qty(w,c.id)-coalesce((select sum(amount) from trips where h=w and item=c.id),0)::int) deficit
 from jsonb_each_text(target) t join catalog c on c.id=t.key where c.minutes>0 order by 3 desc,c.id loop
  exit when free_carts<=0;
  if x.deficit<=0 then continue;end if;
  n:=least(free_carts,ceil(x.deficit::numeric/x.yield)::int);
  if n>0 then begin perform send_cart(w,x.id,n,null);free_carts:=free_carts-n;exception when sqlstate 'AET08' then null;end;end if;
 end loop;
end$function$;

CREATE OR REPLACE FUNCTION wealth.place(w bigint, k text, pos text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a catalog;me homes;
begin
 select * into strict me from homes where id=w;
 if k is null then delete from places where h=w and slot=pos;return;end if;
 select * into strict a from catalog where id=k and id not in ('arch','garden','fountain') and (people is null or people=me.people);
 if a.kind='counter' then
   if pos not in ('natural','choice') then raise exception 'Espaço inválido';end if;
   delete from places where h=w and slot in ('natural','choice');
   pos:='choice';
 elsif a.kind='decor' then
   if pos !~ '^d[1-9][0-9]?$' or substr(pos,2)::int>(select slots[me.home] from rules) then raise exception 'Espaço inválido';end if;
 elsif a.kind='aspect' then
   if pos<>'aspect' then raise exception 'Espaço inválido';end if;
 elsif a.kind<>'gear' or pos is distinct from a.slot then raise exception 'Espaço inválido';end if;
 delete from places where h=w and slot=pos;
 if free_qty(w,k)<1 then raise exception 'Item indisponível';end if;
 insert into places values(w,pos,k);
end$function$;

CREATE OR REPLACE FUNCTION wealth.autonomous_combat(t timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a record; z record; n int:=0; own_power bigint; cfg jsonb:=military_rules(); choice numeric; slot_at timestamptz:=date_bin('15 minutes',t,'2000-01-01');
begin
 if not (select enabled and bots and military_enabled from rules) or not exists(select from aeterna_private.autonomous_settings where enabled and not maintenance) then return 0;end if;
 if not exists(select from aeterna_private.autonomous_combat_scheduler where bucket<slot_at) then return 0;end if;
 if not pg_try_advisory_xact_lock(7283120) then return 0;end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 update aeterna_private.autonomous_combat_scheduler set bucket=slot_at where bucket<slot_at;
 if not found then return 0;end if;
 for a in select h.*,b.weights,b.id agent_id from homes h join aeterna_private.autonomous_agents b on b.code=h.code and b.active left join aeterna_private.autonomous_combat_state state on state.agent=b.id
 where h.era=(select current_era from aeterna_private.world) and h.owner_id is null
 and wealth.home_life_day(h,t) between 6 and 60 and not military_locked(h.code)
 and not exists(select from military_battles m where m.actor=h.id and m.declared_at>t-interval '12 hours')
 order by state.evaluated_at nulls first,random() limit 3 loop
   insert into aeterna_private.autonomous_combat_state values(a.agent_id,t) on conflict(agent) do update set evaluated_at=excluded.evaluated_at;
   if random()>a.weights[1]::numeric/100 then continue;end if;
   own_power:=(military_snapshot(a.id)->>'power')::bigint;
   choice:=random();
   select h.id,h.code into z from homes h
   where h.id<>a.id and h.era=a.era and wealth.home_life_day(h,t) between 6 and 60
     and (h.owner_id is not null or exists(select from aeterna_private.autonomous_agents b where b.code=h.code and b.active))
     and not military_locked(h.code) and coalesce(military_protected(h.id),'-infinity')<=t
     and ((military_snapshot(h.id)->>'power')::bigint+case when choice>=.10 and choice<.75 then (military_snapshot(h.id)->>'territorial')::bigint+((coalesce((military_snapshot(h.id)->>'raid_fort_attack')::int,0)+coalesce((military_snapshot(h.id)->>'raid_fort_defense')::int,0))/2) else 0 end)*100>=own_power*(cfg->>'honor_pct')::int
     and (military_snapshot(h.id)->>'power')::bigint<=own_power*1.35
     and not exists(select from military_battles m where m.actor=a.id and m.target=h.id and m.declared_at>t-interval '24 hours')
   order by exists(select from military_battles m where m.actor=h.id and m.target=a.id and m.status='resolved' and m.ended_at>t-interval '7 days') desc,
    random()+case when h.owner_id is not null then -0.20 else 0 end limit 1;
   if not found then continue;end if;
   begin
    if choice<.10 then perform duel_declare(a.id,z.id,null,t);
    else perform military_declare(a.id,z.id,case when choice<.75 then 'raid' else 'attack' end,false,t);end if;n:=n+1;
   exception when others then raise warning 'Combate autônomo: %',sqlstate;end;
 end loop;
 return n;
end$function$;

CREATE OR REPLACE FUNCTION aeterna_private.agent_turn(a aeterna_private.autonomous_agents, d integer, t timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 w int[]:=a.weights;
 gain int:=0; kind text; info jsonb; notice text;
 period interval; gained int; rounds int; score int; pick int; scene record; allow_rare boolean; prompt_no int;
 merge_ids text[]; merge_tier int; merge_type text; merge_rune jsonb; drop_rate float:=0; roll float; rarity int; item text; rune jsonb;
 hour_local int:=extract(hour from t at time zone 'America/Sao_Paulo');
 first_today boolean:=a.day<>d;
 farm_weight int:=w[4]+w[5]; explore_weight int:=w[1]+w[2]; mission_weight int:=w[3]+w[2];
begin
 if d not between 1 and 60 or a.due>t or not a.active then return false; end if;
 if first_today then
   a.day:=d; a.rare_used:=false; a.trips:=0; a.echoes:=0; a.mission:=false;
   a.farms:=(a.collecting is not null)::int; a.charges:=5; a.recharge:=null;
 end if;
 period:=make_interval(secs=>600*(100-wealth.rune_utility(a.gear,'Vitalidade'))/100);
 if a.recharge<=t then
   gained:=1+floor(extract(epoch from t-a.recharge)/extract(epoch from period))::int;
   a.charges:=least(5,a.charges+gained);
   a.recharge:=case when a.charges<5 then a.recharge+period*gained end;
 end if;
 if a.collecting is not null then
   if a.collecting>t then return false; end if;
   kind:='coleta'; gain:=10; drop_rate:=.08; a.collecting:=null;
 else
   if random()<w[4]*.0007 then
     update aeterna_private.autonomous_agents set due=t+make_interval(mins=>45+w[4]),activity='descanso',last_at=t where id=a.id;
     return false;
   end if;
   if a.farms>=4 then farm_weight:=0; end if;
   if a.trips>=10 or a.charges=0 then explore_weight:=0; end if;
   if a.mission then mission_weight:=0; end if;
   roll:=random()*(farm_weight+explore_weight+mission_weight);
   if roll<farm_weight then
     if not aeterna_private.agent_collection_reserve(a.id,t,t+interval '150 seconds') then update aeterna_private.autonomous_agents set due=t+interval '30 minutes',activity='descanso' where id=a.id; return false;end if; kind:='campo'; a.farms:=a.farms+1; a.collecting:=t+interval '150 seconds';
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
   select jsonb_set(a.gear,'{equippedRunes}',jsonb_agg(r->'instanceId')) into a.gear from (
     select r from jsonb_array_elements(a.gear->'runeInventory') r
     order by (25*(1<<(r->>'rarity')::int)+case when r->>'type'=any(a.preferences) then 55
       when r->>'type'='Guardião' then (w[4]+w[1])/4 else 0 end) desc,r->>'instanceId' limit 2
   ) best;
   info:=coalesce(info,'{}')||jsonb_build_object('runa',rune);
   if rarity>=2 then notice:='encontrou uma runa de '||item; end if;
 end if;
 -- Convergência de quatro runas livres, mesma raridade.
 if not wealth.military_locked(a.code) then
   select (r->>'rarity')::int into merge_tier
   from jsonb_array_elements(coalesce(a.gear->'runeInventory','[]')) r
   where (r->>'rarity') in ('0','1','2','3','4') and (wealth.military_rules()->'rune_convergence_values') ? (r->>'type')
     and not coalesce(a.gear->'equippedRunes' ? (r->>'instanceId'),false)
   group by (r->>'rarity')::int having count(distinct r->>'instanceId')>=4 order by 1 desc limit 1;
   if found then
     select array_agg(id order by val desc,id) into merge_ids from (
       select r->>'instanceId' id,(wealth.military_rules()->'rune_convergence_values'->>(r->>'type'))::int val
       from jsonb_array_elements(a.gear->'runeInventory') r where r->>'rarity'=merge_tier::text
       and (wealth.military_rules()->'rune_convergence_values') ? (r->>'type')
       and not coalesce(a.gear->'equippedRunes' ? (r->>'instanceId'),false)
       order by val desc,id limit 4) z;
     if cardinality(merge_ids)=4 and (select count(distinct id) from unnest(merge_ids) id)=4 then
       select r->>'type' into merge_type from jsonb_array_elements(a.gear->'runeInventory') r where r->>'instanceId'=merge_ids[1] limit 1;
       merge_rune:=jsonb_build_object('id','runa_'||merge_type,'name','Runa de '||merge_type,'type',merge_type,'rarity',merge_tier+1,'instanceId','r-bot-'||gen_random_uuid()::text,'obtainedAt',floor(extract(epoch from t)*1000)::bigint);
       a.gear:=jsonb_set(a.gear,'{runeInventory}',(select coalesce(jsonb_agg(r),'[]')||jsonb_build_array(merge_rune) from jsonb_array_elements(a.gear->'runeInventory') r where not(r->>'instanceId'=any(merge_ids))));
       info:=coalesce(info,'{}')||jsonb_build_object('convergencia',merge_rune);
     end if;
   end if;
 end if;
 if first_today and d in (6,21,45) then notice:='alcançou '||case d when 6 then 'a Juventude' when 21 then 'a Maioridade' else 'o Limiar' end; end if;
 insert into aeterna_private.autonomous_actions values(a.id,date_bin('15 minutes',t,'2000-01-01'),d,kind,gain,info,notice);
 update aeterna_private.autonomous_agents set steps=a.steps+gain,day=d,charges=a.charges,recharge=a.recharge,
   used=a.used,rare_used=a.rare_used,trips=a.trips,echoes=a.echoes,farms=a.farms,collecting=a.collecting,gear=a.gear,mission=a.mission,
   activity=kind,last_at=t,due=coalesce(a.collecting,t+make_interval(mins=>15+(100-w[5])/2+floor(random()*w[4])::int))
   where id=a.id;
 return true;
end $function$;
-- Verificações de transação: nenhuma publicação se os cálculos centrais falharem.
do $test$
declare atk jsonb:=jsonb_build_object('version','B2-1','style','Sombra','code','test-A','attack',2300,'defense',2306,'power',2303,'territorial',0,'counters','{}'::jsonb);
 def jsonb:=jsonb_build_object('version','B2-1','style','Sombra','code','test-B','attack',700,'defense',1798,'power',1249,'territorial',500,'counters','{}'::jsonb);
 r jsonb;
begin
 r:=wealth.military_result('raid',jsonb_build_array(atk),jsonb_build_array(def));
 if (r->>'honorable')::boolean is not true or (r->>'honor_defense_power')::int<>1749 or (r->>'honor_required_defense_power')::int<>1267 then raise exception 'Regressão da honra territorial';end if;
 r:=wealth.military_result('attack',jsonb_build_array(atk),jsonb_build_array(def));
 if (r->>'honorable')::boolean is not false then raise exception 'Regressão da honra de ataque direto';end if;
 r:=wealth.military_result('duel',jsonb_build_array(atk),jsonb_build_array(def));
 if r->>'honorable' is not null then raise exception 'Regressão em duelo';end if;
 r:=wealth.military_result('raid',jsonb_build_array(atk),jsonb_build_array(def||'{"raid_fort_attack":100,"raid_fort_defense":60}'::jsonb));
 if (r->>'honor_defense_power')::int<>1829 or (r->'defense_team'->>'personal')::int<>2098 then raise exception 'Regressão do bônus pessoal de fortificação';end if;
 if exists(select 1 from wealth.homes where cardinality(forts)<>5) then raise exception 'Migração de estruturas incompleta';end if;
 if (wealth.production_times()->'fort'->>3)::int<>1200 then raise exception 'Tempos de fortificação divergentes';end if;
end $test$;
commit;