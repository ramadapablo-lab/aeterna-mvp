begin;
set local lock_timeout='5s';
-- B1.1: motor determinístico, ainda sem declarar/resolver ataques reais.
update wealth.rules set war=false;
alter table wealth.catalog add column military_defense_points int not null default 0
 check(military_defense_points>=0 and (military_defense_points=0 or (kind='decor' and recipe is not null)));

create function wealth.military_rules() returns jsonb
language sql immutable set search_path=pg_catalog,pg_temp as $$
 select '{
  "version":"B1-1","age_base":500,"age_step":20,"attribute_divisor":6,
  "attack_weights":[3,2,1],"defense_weights":[1,2,3],
  "style_base":60,"style_per_day":2,"gear_multiplier":10,"speed_multiplier":5,
  "counter_multiplier":5,"rune_points":[25,50,100,200,400,800],
  "habitat_points":[100,250,500,1000],"sentinel_points":[40,100,200,400],
  "fort_points":[25,50,100,200],"decor_points":[25,50,100,200,400,800],
  "support_pct":15,"honor_pct":55,"max_members":4,
  "attack_seconds":30,"duel_seconds":60,"alliance_duel_seconds":120,
  "post_attack_seconds":900,"cancel_attack_seconds":900,"duel_retry_seconds":600,
  "ranking_window_seconds":21600,"cowardice_seconds":86400,
  "normal_loot_pct":90,"dishonorable_loot_pct":5,
  "warehouse_protection":[10,20,35,50,65,80],"attack_leader_share":70,
  "inherit_attack_pct":50,"inherit_defense_pct":60
 }'::jsonb
$$;

-- Só runas equipadas, no máximo duas IDs únicas. Raridades inválidas não pontuam.
create function wealth.military_runes(j jsonb) returns jsonb
language sql immutable set search_path=wealth,pg_temp as $$
 with ids as (
  select value,min(ord) ord from jsonb_array_elements_text(
    case when jsonb_typeof(j->'equippedRunes')='array' then j->'equippedRunes' else '[]'::jsonb end
  ) with ordinality e(value,ord) group by value order by min(ord) limit 2
 ), runes as (
  select ids.ord,ids.value id,
    case when r->>'type' in ('Fúria','Guardião','Fortuna','Sabedoria','Vitalidade','Abissal','Divindade') then r->>'type'
      when r->>'id'='runa_muralha' then 'Guardião' when r->>'id'='runa_contragolpe' then 'Fúria' end as typ,
    (r->>'rarity')::int rarity
  from ids cross join lateral (
   select r from jsonb_array_elements(case when jsonb_typeof(j->'runeInventory')='array'
     then j->'runeInventory' else '[]'::jsonb end) with ordinality x(r,idx)
   where r->>'instanceId'=ids.value and r->>'rarity' ~ '^[0-5]$' order by idx limit 1
  ) q
 ), points as (
  select *, (military_rules()->'rune_points'->>rarity)::int p from runes
 )
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'type',typ,'rarity',rarity,'attack',
       case when typ in ('Fúria','Divindade') then p else 0 end,'defense',
       case when typ in ('Guardião','Divindade') then p else 0 end) order by ord),'[]'::jsonb) from points
$$;

-- Base construída diretamente da curva de idade existente; não usa ranking nem
-- atributos enviados pelo navegador. Bônus adicionados uma vez. Herança futura
-- entra somente em pontos permanentes; equipamento e runas ficam fora dela.
create function wealth.military_components(
 style_name text,day_no int,rune_source jsonb,gear jsonb,home_level int,
 armed_levels int[],decor_defense int,legacy_attack bigint default 0,legacy_defense bigint default 0)
returns jsonb language plpgsql immutable set search_path=wealth,pg_temp as $$
declare cfg jsonb:=military_rules(); d int; attr int; sp int; a_base bigint;d_base bigint;magic int;
 style_p int;a_style int:=0;d_style int:=0;territory_style int:=0;
 a_gear bigint;d_gear bigint;a_rune bigint;d_rune bigint;runelist jsonb;
 natural_def int;fort_def int;a_points bigint;d_points bigint;t_points bigint;
begin
 if style_name is null or style_name not in ('Bastião','Sombra','Sentinela','Arcanista') then raise exception 'Estilo inválido';end if;
 d:=greatest(1,least(60,coalesce(day_no,1)));
 attr:=((cfg->>'age_base')::int+(cfg->>'age_step')::int*d)/(cfg->>'attribute_divisor')::int;
 sp:=attr+greatest(0,coalesce((gear->>'speed')::int,0))*(cfg->>'speed_multiplier')::int;
 magic:=case when style_name='Arcanista' then attr else 0 end;
 a_base:=attr*(cfg->'attack_weights'->>0)::int+sp*(cfg->'attack_weights'->>1)::int+attr*(cfg->'attack_weights'->>2)::int;
 d_base:=attr*(cfg->'defense_weights'->>0)::int+sp*(cfg->'defense_weights'->>1)::int+attr*(cfg->'defense_weights'->>2)::int;
 style_p:=(cfg->>'style_base')::int+(cfg->>'style_per_day')::int*d;
 if style_name in ('Sombra','Arcanista') then a_style:=style_p;
 elsif style_name='Bastião' then d_style:=style_p;end if;
 a_gear:=greatest(0,coalesce((gear->>'attack')::int,0))*(cfg->>'gear_multiplier')::int+
   case when style_name='Arcanista' then greatest(0,coalesce((gear->>'focus')::int,0))*(cfg->>'gear_multiplier')::int else 0 end;
 d_gear:=greatest(0,coalesce((gear->>'defense')::int,0))*(cfg->>'gear_multiplier')::int+
   case when style_name<>'Arcanista' then greatest(0,coalesce((gear->>'focus')::int,0))*(cfg->>'gear_multiplier')::int else 0 end;
 runelist:=military_runes(rune_source);
 select coalesce(sum((r->>'attack')::int),0),coalesce(sum((r->>'defense')::int),0)
 into a_rune,d_rune from jsonb_array_elements(runelist) r;
 natural_def:=(cfg->'habitat_points'->>(greatest(1,least(4,coalesce(home_level,1)))-1))::int;
 if style_name='Sentinela' then territory_style:=(cfg->'sentinel_points'->>(greatest(1,least(4,coalesce(home_level,1)))-1))::int;end if;
 select coalesce(sum((cfg->'fort_points'->>(v-1))::int),0) into fort_def
 from unnest(coalesce(armed_levels,'{}'::int[])) v where v between 1 and 4;
 a_points:=a_base+a_style+a_gear+a_rune+greatest(0,coalesce(legacy_attack,0));
 d_points:=d_base+d_style+d_gear+d_rune+greatest(0,coalesce(legacy_defense,0));
 t_points:=natural_def+territory_style+fort_def+greatest(0,coalesce(decor_defense,0));
 return jsonb_build_object('version',cfg->>'version','style',style_name,'day',d,
  'attributes',jsonb_build_object('strength',case when style_name='Arcanista' then 0 else attr end,'magic',magic,'speed',sp,'armor',attr),
  'attack',a_points,'defense',d_points,'territorial',t_points,'power',(a_points+d_points)/2,
  'permanent_attack',a_base-(sp-attr)*(cfg->'attack_weights'->>1)::int+a_style+greatest(0,coalesce(legacy_attack,0)),
  'permanent_defense',d_base-(sp-attr)*(cfg->'defense_weights'->>1)::int+d_style+greatest(0,coalesce(legacy_defense,0)),
  'attack_detail',jsonb_build_object('base',a_base,'style',a_style,'gear',a_gear,'runes',a_rune,'legacy',greatest(0,coalesce(legacy_attack,0))),
  'defense_detail',jsonb_build_object('base',d_base,'style',d_style,'gear',d_gear,'runes',d_rune,'legacy',greatest(0,coalesce(legacy_defense,0))),
  'territorial_detail',jsonb_build_object('natural',natural_def,'style',territory_style,'forts',fort_def,'decor',greatest(0,coalesce(decor_defense,0))),
  'runes',runelist,'counters',coalesce(gear->'counters','{}'::jsonb));
end$$;

-- Snapshot tomado do estado no servidor. Não depende de power do ranking.
create function wealth.military_snapshot(w bigint) returns jsonb
language plpgsql stable set search_path=wealth,pg_temp as $$
declare a homes; j jsonb; style_name text; d int; equipment jsonb; counters jsonb; fortlevels int[];decor int;
begin
 select * into strict a from homes where id=w and era=(select current_era from aeterna_private.world);
 select day into strict d from aeterna_private.calendar_at(now());
 if a.owner_id is null then
   select gear,style into strict j,style_name from aeterna_private.autonomous_agents where code=a.code and active;
 else
   select dados_json,style into strict j,style_name from public.chronicles where owner_id=a.owner_id and chronicle_code=a.code;
 end if;
 select coalesce(jsonb_object_agg(effect,v),'{}') into equipment from (
  select c.effect,sum(greatest(0,c.value)) v from places p join catalog c on c.id=p.item
  where p.h=w and c.kind='gear' and p.slot=c.slot and c.effect in ('attack','defense','speed','focus') group by c.effect
 ) s;
 -- Contrapeso em pontos, maior item por estilo (não empilha dois iguais).
 select coalesce(jsonb_object_agg(effect,v),'{}') into counters from (
  select c.effect,max(greatest(0,c.value))*(military_rules()->>'counter_multiplier')::int v
  from places p join catalog c on c.id=p.item where p.h=w and c.kind='counter'
  and p.slot in ('natural','choice') and c.effect in ('Bastião','Sombra','Sentinela','Arcanista') group by c.effect
 ) s;
 select coalesce(array_agg(a.forts[i]),'{}') into fortlevels from
 (select distinct u i from unnest(a.armed) u where u between 1 and 3) s;
 select coalesce(sum(c.military_defense_points),0)::int into decor from places p join catalog c on c.id=p.item
 where p.h=w and p.slot~'^d[0-9]+$' and c.kind='decor' and c.recipe is not null;
 return military_components(style_name,d,j,equipment||jsonb_build_object('counters',counters),a.home,fortlevels,decor)
  ||jsonb_build_object('code',a.code);
end$$;

-- Agrega membros já congelados. Principal=100%, reforços=15% de seus próprios
-- pontos (arredondamento para baixo); no duelo de aliança todos=100%.
create function wealth.military_team(members jsonb,side_name text,full_team boolean,territorial_allowed boolean)
returns jsonb language plpgsql immutable set search_path=wealth,pg_temp as $$
declare x record;y record;rate int;p bigint;pow bigint;territory bigint:=0;
 total bigint:=0;power bigint:=0;by_style jsonb:='{}';counters jsonb:='{}';detail jsonb:='[]';st text;
begin
 if jsonb_typeof(members) is distinct from 'array' or jsonb_array_length(members) not between 1 and 4
 or side_name not in ('attack','defense') then raise exception 'Participação inválida';end if;
 for x in select value v,ordinality ord from jsonb_array_elements(members) with ordinality loop
   if x.v->>'version' is distinct from military_rules()->>'version' then raise exception 'Versão de combate inválida';end if;
   st:=x.v->>'style';if st is null or st not in ('Bastião','Sombra','Sentinela','Arcanista') then raise exception 'Estilo inválido';end if;
   rate:=case when x.ord=1 or full_team then 100 else (military_rules()->>'support_pct')::int end;
   p:=(x.v->>side_name)::bigint*rate/100;pow:=(x.v->>'power')::bigint*rate/100;
   if p is null or p<0 or pow is null or pow<0 then raise exception 'Pontos inválidos';end if;
   total:=total+p;power:=power+pow;
   by_style:=by_style||jsonb_build_object(st,coalesce((by_style->>st)::bigint,0)+p);
   for y in select key,value from jsonb_each_text(coalesce(x.v->'counters','{}')) loop
     counters:=counters||jsonb_build_object(y.key,coalesce((counters->>y.key)::bigint,0)+greatest(0,y.value::bigint)*rate/100);
   end loop;
   if x.ord=1 and territorial_allowed and side_name='defense' then territory:=greatest(0,(x.v->>'territorial')::bigint);end if;
   detail:=detail||jsonb_build_array(jsonb_build_object('code',x.v->>'code','style',st,'points',p,'power',pow,'principal',x.ord=1));
 end loop;
 return jsonb_build_object('personal',total,'power',power,'territorial',territory,'by_style',by_style,'counters',counters,'members',detail);
end$$;

-- Cada contrapeso contribui uma vez, por estilo contrário existente, sem reduzir
-- outros estilos nem a defesa do habitat. A redução nunca excede os pontos do estilo.
create function wealth.military_counter_loss(target_team jsonb,opponent_team jsonb) returns bigint
language sql immutable set search_path=pg_catalog,pg_temp as $$
 select coalesce(sum(least(value::bigint,coalesce((opponent_team->'counters'->>key)::bigint,0))),0)::bigint
 from jsonb_each_text(target_team->'by_style')
$$;

create function wealth.military_result(mode text,attackers jsonb,defenders jsonb) returns jsonb
language plpgsql immutable set search_path=wealth,pg_temp as $$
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
 return jsonb_build_object('version',cfg->>'version','mode',mode,'outcome',outcome,'attack_points',ap,'defense_points',dp,
  'attack_counter_loss',ac,'defense_counter_loss',dc,'attack_team',a,'defense_team',b,
  'honorable',honor,'honor_power_ok',power_ok,'honor_numbers_ok',numbers_ok,
  'honor_required_defense_power',case when not duel then ceil((a->>'power')::numeric*(cfg->>'honor_pct')::int/100)::bigint end);
end$$;

-- Apenas o próprio perfil, sem parâmetros de alvo e sem expor tabela privada.
create function public.military_self() returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.chronicles; w bigint;d int;p jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict c from public.chronicles where owner_id=auth.uid();
 select day into strict d from aeterna_private.calendar_at(now());
 select id into w from wealth.homes where owner_id=auth.uid() and code=c.chronicle_code
  and era=(select current_era from aeterna_private.world);
 if w is null then p:=wealth.military_components(c.style,d,c.dados_json,'{}',1,'{}',0);
 else p:=wealth.military_snapshot(w);end if;
 return jsonb_build_object('rules',wealth.military_rules(),'profile',p,'war_enabled',false);
end$$;
revoke all on function public.military_self() from public,anon;
grant execute on function public.military_self() to authenticated;
revoke all on function wealth.military_rules(),wealth.military_runes(jsonb),
 wealth.military_components(text,int,jsonb,jsonb,int,int[],int,bigint,bigint),
 wealth.military_snapshot(bigint),wealth.military_team(jsonb,text,boolean,boolean),
 wealth.military_counter_loss(jsonb,jsonb),wealth.military_result(text,jsonb,jsonb)
 from public,anon,authenticated;
commit;
