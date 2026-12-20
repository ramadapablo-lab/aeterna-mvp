-- V10: apenas prazos futuros, fórmula e visibilidade dos relatórios. Não altera inventários, trabalhos existentes ou histórico.
CREATE OR REPLACE FUNCTION wealth.production_times()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
 select '{"craft":[10,20,40,60,120,240],"home":[0,60,180,360],"depot":[0,60,240,600,1440,4320],"equipment":[60,120,240,480,720,1440],"fort":[15,30,60,120]}'::jsonb
$function$;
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
   if r.capacity[a.depot]<(select sum(value::int) from jsonb_each_text(costs)) then raise exception 'Amplie o Armazém primeiro';end if;
 elsif action='depot' and a.depot<6 then
   level:=a.depot+1;jkey:='depot';costs:=depot_recipes()->level::text;
 elsif action='fort' and fort_no between 1 and 4 and a.forts[fort_no]<4 then
   level:=a.forts[fort_no]+1;jkey:=fort_no::text;costs:=jsonb_build_object('rock',r.defense_cost[level]);
 else raise exception 'Produção inválida ou nível máximo';end if;
 if exists(select from production_jobs where h=w and kind=action and job_key=jkey) then raise exception 'Produção já em andamento';end if;
 mins:=(production_times()->(case when action='craft' and c.kind in ('gear','counter') then 'equipment' else action end)->>(level-1))::int;
 if action='craft' and a.owner_id is not null then
   mins:=ceil(mins*(100-coalesce((select wealth.rune_utility(dados_json,'Sabedoria') from public.chronicles where owner_id=a.owner_id),0))/100.0);
 end if;
 if mins is null or mins<=0 or costs is null then raise exception 'Receita indisponível';end if;
 for x in select key,value from jsonb_each_text(costs) order by key loop
   perform put(w,x.key,-x.value::int);
 end loop;
 insert into production_jobs(h,kind,job_key,item,target,due)
 values(w,action,jkey,case when action='craft' then k end,level,
   accelerated_due(t+make_interval(mins=>mins),t,a.production_boost_until));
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
  "fort_points":[50,100,200,400],"decor_points":[25,50,75,100,150,200],
  "support_pct":15,"honor_pct":55,"max_members":4,
  "attack_seconds":30,"duel_seconds":60,"alliance_duel_seconds":120,
  "post_attack_seconds":900,"cancel_attack_seconds":900,"duel_retry_seconds":600,
  "ranking_window_seconds":21600,"cowardice_seconds":86400,
  "normal_loot_pct":90,"dishonorable_loot_pct":20,
  "warehouse_protection":[10,20,35,50,65,80],"attack_leader_share":70,
  "inherit_attack_pct":50,"inherit_defense_pct":60
 }'::jsonb
$function$;
CREATE OR REPLACE FUNCTION wealth.military_components(style_name text, day_no integer, rune_source jsonb, gear jsonb, home_level integer, armed_levels integer[], decor_defense integer, legacy_attack bigint DEFAULT 0, legacy_defense bigint DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare cfg jsonb:=military_rules(); age int:=greatest(1,least(60,coalesce(day_no,1)+9));
 base int; ag bigint; dg bigint; ar bigint; dr bigint; ab bigint; db bigint; ast bigint; dst bigint;
 ap bigint; dp bigint; terr bigint; nat int; fort int; sty int; runes jsonb; raidbase bigint;
 la bigint:=greatest(0,coalesce(legacy_attack,0)); ld bigint:=greatest(0,coalesce(legacy_defense,0));
 ad int:=greatest(1,least(4,coalesce(home_level,1)))-1; dec int:=greatest(0,coalesce(decor_defense,0));
begin
 if style_name is null or style_name not in ('Bastião','Sombra','Sentinela','Arcanista') then raise exception 'Estilo inválido';end if;
 base:=floor(military_curve(cfg->'age_curve',age));
 -- Snapshots equipados já enviam os pontos de ataque/defesa por item.
 -- Compatibilidade com chamadas internas que enviam os quatro efeitos genéricos.
 select greatest(0,coalesce((gear->>'attack')::bigint,0))+sum(points.attack),
        greatest(0,coalesce((gear->>'defense')::bigint,0))+sum(points.defense)
 into ag,dg
 from (values ('speed'),('focus')) x(effect)
 cross join lateral wealth.gear_points(x.effect,coalesce((gear->>x.effect)::int,0),null) points;
 runes:=military_runes(rune_source);
 select coalesce(sum((r->>'attack')::bigint),0),coalesce(sum((r->>'defense')::bigint),0) into ar,dr from jsonb_array_elements(runes) r;
 ab:=base+ag+ar;db:=base+dg+dr;
 ast:=ab*coalesce((cfg->'style_attack'->>style_name)::int,0)/100;
 dst:=db*coalesce((cfg->'style_defense'->>style_name)::int,0)/100;
 ap:=ab+ast+la;dp:=db+dst+ld;
 nat:=(cfg->'habitat_points'->>ad)::int;sty:=case when style_name='Sentinela' then nat*40/100 else 0 end;
 select coalesce(sum((cfg->'fort_points'->>(v-1))::int),0) into fort from (select v from unnest(coalesce(armed_levels,'{}'::int[])) v where v between 1 and 4 order by v desc limit 2) q;
 terr:=nat+sty+fort+dec;
 raidbase:=dp+ap*30/100;
 return jsonb_build_object('version',cfg->>'version','style',style_name,'day',day_no,'age',age,
 'attributes',jsonb_build_object('strength',case when style_name='Arcanista' then 0 else base end,'magic',case when style_name='Arcanista' then base else 0 end,'speed',base,'armor',base),
 'attack',ap,'defense',dp,'territorial',terr,'raid_base',raidbase,'raid_defense',raidbase+terr,'duel',ap+dp*30/100,'offensive',ap+dp*30/100,'defensive',raidbase,'power',(ap+dp)/2,
 'permanent_attack',base+base*coalesce((cfg->'style_attack'->>style_name)::int,0)/100+la,
 'permanent_defense',base+base*coalesce((cfg->'style_defense'->>style_name)::int,0)/100+ld,
 'attack_detail',jsonb_build_object('base',base,'style',ast,'gear',ag,'runes',ar,'legacy',la),
 'defense_detail',jsonb_build_object('base',base,'style',dst,'gear',dg,'runes',dr,'legacy',ld),
 'territorial_detail',jsonb_build_object('natural',nat,'style',sty,'forts',fort,'decor',dec),
 'runes',runes,'counters',coalesce(gear->'counters','{}'::jsonb));
end$function$;
CREATE OR REPLACE FUNCTION wealth.military_team(members jsonb, side_name text, full_team boolean, territorial_allowed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare x record;y record;rate int;p bigint;pow bigint;territory bigint:=0;
 total bigint:=0;power bigint:=0;by_style jsonb:='{}';counters jsonb:='{}';detail jsonb:='[]';st text;
begin
 if jsonb_typeof(members) is distinct from 'array' or jsonb_array_length(members) not between 1 and 4
 or side_name not in ('attack','defense','duel') then raise exception 'Participação inválida';end if;
 for x in select value v,ordinality ord from jsonb_array_elements(members) with ordinality loop
   if x.v->>'version' is distinct from military_rules()->>'version' then raise exception 'Versão de combate inválida';end if;
   st:=x.v->>'style';if st is null or st not in ('Bastião','Sombra','Sentinela','Arcanista') then raise exception 'Estilo inválido';end if;
   rate:=case when x.ord=1 or full_team then 100 else (military_rules()->>'support_pct')::int end;
   p:=(case when side_name in ('attack','duel') then (x.v->>'attack')::bigint+(x.v->>'defense')::bigint*30/100
          else (x.v->>'defense')::bigint+(x.v->>'attack')::bigint*30/100 end)*rate/100;pow:=(x.v->>'power')::bigint*rate/100;
   if p is null or p<0 or pow is null or pow<0 then raise exception 'Pontos inválidos';end if;
   total:=total+p;power:=power+pow;
   by_style:=by_style||jsonb_build_object(st,coalesce((by_style->>st)::bigint,0)+p);
   for y in select key,value from jsonb_each_text(coalesce(x.v->'counters','{}')) loop
     counters:=counters||jsonb_build_object(y.key,coalesce((counters->>y.key)::bigint,0)+greatest(0,y.value::bigint)*rate/100);
   end loop;
   if x.ord=1 and territorial_allowed and side_name='defense' then territory:=greatest(0,(x.v->>'territorial')::bigint);end if;
   detail:=detail||jsonb_build_array(jsonb_build_object('code',x.v->>'code','portrait_variant',x.v->>'portrait_variant','portrait_tier',x.v->'portrait_tier','portrait_people',x.v->>'portrait_people','generation',coalesce((x.v->>'generation')::int,0),'style',st,'points',p,'attack',(x.v->>'attack')::bigint,'defense',(x.v->>'defense')::bigint,'rate',rate,'power',pow,'principal',x.ord=1));
 end loop;
 return jsonb_build_object('personal',total,'power',power,'territorial',territory,'by_style',by_style,'counters',counters,'members',detail);
end$function$;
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
   power_ok:=(b->>'power')::bigint*100 >= (a->>'power')::bigint*(cfg->>'honor_pct')::int;
   numbers_ok:=not(a_count>=3 and b_count=1);honor:=power_ok and numbers_ok;
 end if;
 return jsonb_build_object('version',cfg->>'version','formula','100+30','mode',mode,'outcome',outcome,'attack_points',ap,'defense_points',dp,
  'attack_counter_loss',ac,'defense_counter_loss',dc,'attack_team',a,'defense_team',b,
  'honorable',honor,'honor_power_ok',power_ok,'honor_numbers_ok',numbers_ok,
  'honor_required_defense_power',case when not duel then ceil((a->>'power')::numeric*(cfg->>'honor_pct')::int/100)::bigint end);
end$function$;
CREATE OR REPLACE FUNCTION public.military_reports()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.chronicles; reports jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict c from public.chronicles where owner_id=auth.uid();
 select coalesce(jsonb_agg(to_jsonb(q) order by ended_at desc),'[]') into reports from (
 select b.id,b.mode,b.actor_name,b.target_name,(select z.people from wealth.homes z where z.id=b.actor) as actor_people,(select z.people from wealth.homes z where z.id=b.target) as target_people,b.ended_at,b.arena,b.recognition,(select jsonb_build_object('delta',aw.delta,'gloria',aw.gloria,'result',aw.result) from wealth.military_awards aw where aw.battle_id=b.id and aw.owner_id=auth.uid()) as reward,(b.result - 'loot_fraction' - 'warehouse_protection') as result,
 (select coalesce(jsonb_object_agg(x.key,jsonb_build_object('amount',
   case when p.side='attack' then coalesce((x.value->'distribution'->p.code->>'amount')::int,0)
        when p.home_id=b.target then -coalesce((x.value->>'taken')::int,0) else 0 end,
   'waiting',case when p.side='attack' then coalesce((x.value->'distribution'->p.code->>'waiting')::int,0) else 0 end)),'{}'::jsonb)
  from jsonb_each(b.loot) x where
   case when p.side='attack' then coalesce((x.value->'distribution'->p.code->>'amount')::int,0)>0
        when p.home_id=b.target then coalesce((x.value->>'taken')::int,0)>0 else false end) as loot,p.side,p.code as participant_code,(select coalesce(jsonb_object_agg(cat.id,cat.label),'{}'::jsonb) from wealth.catalog cat where b.loot ? cat.id and case when p.side='attack' then coalesce((b.loot->cat.id->'distribution'->p.code->>'amount')::int,0)>0 when p.home_id=b.target then coalesce((b.loot->cat.id->>'taken')::int,0)>0 else false end) as labels
 from wealth.military_participants p join wealth.military_battles b on b.id=p.battle_id
 join wealth.homes h on h.id=p.home_id
 where h.owner_id=auth.uid() and p.code=c.chronicle_code and b.status='resolved'
 order by b.ended_at desc limit 30) q;
 return reports;
end$function$;
