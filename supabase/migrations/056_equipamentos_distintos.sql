-- B2-1 revisão de equipamentos: diferencia as oito escolhas sem mudar valor total,
-- receitas, raridades, tempos, inventários ou slots. Nenhuma migração de itens.
CREATE OR REPLACE FUNCTION wealth.military_rules()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
 select '{
  "version":"B2-1","age_curve":[[1,100],[10,250],[15,400],[20,500],[30,600],[40,550],[50,450],[60,350]],"loot_curve":[[50,0],[60,2],[70,5],[80,10],[90,15],[100,20],[110,30],[125,45],[150,60],[175,75],[200,90]],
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
CREATE OR REPLACE FUNCTION wealth.gear_points(effect_name text, item_value integer, people_name text)
 RETURNS TABLE(attack bigint, defense bigint)
 LANGUAGE sql IMMUTABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
 select a, v-a from (
   select v, v*coalesce((military_rules()->'gear_attack_pct'->(case when people_name is null then 'generic' else 'racial' end)->>effect_name)::int,0)/100 a
   from (select greatest(0,coalesce(item_value,0))::bigint v) s
 ) p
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
 raidbase:=(db+ld)*case when style_name='Sentinela' then 110 else 65 end/100;
 return jsonb_build_object('version',cfg->>'version','style',style_name,'day',day_no,'age',age,
 'attributes',jsonb_build_object('strength',case when style_name='Arcanista' then 0 else base end,'magic',case when style_name='Arcanista' then base else 0 end,'speed',base,'armor',base),
 'attack',ap,'defense',dp,'territorial',terr,'raid_base',raidbase,'raid_defense',raidbase+terr,'duel',(ap*40+dp*60)/100,'power',(ap+dp)/2,
 'permanent_attack',base+base*coalesce((cfg->'style_attack'->>style_name)::int,0)/100+la,
 'permanent_defense',base+base*coalesce((cfg->'style_defense'->>style_name)::int,0)/100+ld,
 'attack_detail',jsonb_build_object('base',base,'style',ast,'gear',ag,'runes',ar,'legacy',la),
 'defense_detail',jsonb_build_object('base',base,'style',dst,'gear',dg,'runes',dr,'legacy',ld),
 'territorial_detail',jsonb_build_object('natural',nat,'style',sty,'forts',fort,'decor',dec),
 'runes',runes,'counters',coalesce(gear->'counters','{}'::jsonb));
end$function$;
CREATE OR REPLACE FUNCTION wealth.military_snapshot(w bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare a homes; j jsonb; style_name text; d int; equipment jsonb; counters jsonb; fortlevels int[];decor int;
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
 (select distinct u i from unnest(a.armed) u where u between 1 and 3) s;
 select coalesce(sum(v),0)::int into decor from (select c.military_defense_points v from places p join catalog c on c.id=p.item where p.h=w and p.slot~'^d[0-9]+$' and c.kind='decor' and c.recipe is not null order by v desc limit 4) q;
 return military_components(style_name,d,j,equipment||jsonb_build_object('counters',counters),a.home,fortlevels,decor,a.inherited_attack,a.inherited_defense)
  ||jsonb_build_object('code',a.code,'generation',a.generation,'portrait_variant',wealth.portrait_variant(a),'portrait_tier',wealth.portrait_tier(d),'portrait_people',a.people);
end$function$;

-- Garantias de catálogo e combate; somente leitura.
do $test$
declare invalid int; total int; distinct_count int; style text; test_tier int; base jsonb; result jsonb; points record; row record;
begin
 select count(*) into invalid from wealth.catalog c cross join lateral wealth.gear_points(c.effect,c.value,c.people) p
 where c.kind='gear' and (p.attack+p.defense<>c.value or p.attack<0 or p.defense<0);
 if invalid<>0 then raise exception 'Equipamento com total alterado';end if;
 for test_tier in 1..6 loop
  select count(*),count(distinct (p.attack,p.defense)) into total,distinct_count
  from wealth.catalog c cross join lateral wealth.gear_points(c.effect,c.value,c.people) p
  where c.kind='gear' and c.tier=test_tier and (c.people is null or c.people='coralim');
  if total<>8 or distinct_count<>8 then raise exception 'Equipamentos indistintos na raridade %',test_tier;end if;
 end loop;
 foreach style in array array['Bastião','Sombra','Sentinela','Arcanista'] loop
   base:=wealth.military_components(style,8,'{"runeInventory":[],"equippedRunes":[]}'::jsonb,'{}',1,'{}',0);
   for row in select c.effect,c.value,c.people,p.attack,p.defense from wealth.catalog c cross join lateral wealth.gear_points(c.effect,c.value,c.people) p where c.kind='gear' loop
     result:=wealth.military_components(style,8,'{"runeInventory":[],"equippedRunes":[]}'::jsonb,jsonb_build_object('attack',row.attack,'defense',row.defense),1,'{}',0);
     if (result#>>'{attack_detail,gear}')::bigint<>row.attack or (result#>>'{defense_detail,gear}')::bigint<>row.defense then raise exception 'Pontos fora da fórmula';end if;
   end loop;
 end loop;
end $test$;
