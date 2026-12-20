begin;
set local lock_timeout='5s';
-- Não misturar snapshots de versões distintas. Executar em manutenção, sem batalhas pendentes.
select pg_advisory_xact_lock(7283120);
select pg_advisory_xact_lock(201955);
do $$begin
 if exists(select from wealth.military_battles where status='preparing') then raise exception 'Aguarde o encerramento dos combates ativos';end if;
end$$;
update wealth.catalog set value=(array[50,100,200,400,800,1600])[tier],
 recipe=jsonb_build_object('wood',(array[150,350,800,1800,4000,8000])[tier],
 'iron',(array[100,250,600,1200,3000,6000])[tier],
 'dust',(array[20,40,80,160,350,700])[tier]) where kind='gear' and tier between 1 and 6;
update wealth.catalog set value=(tier-2)*100 where kind='counter' and tier between 3 and 6;
create or replace function wealth.military_rules() returns jsonb
language sql immutable set search_path=pg_catalog,pg_temp as $$
 select '{
  "version":"B2-1","age_curve":[[1,100],[10,250],[15,400],[20,500],[30,600],[40,550],[50,450],[60,350]],"loot_curve":[[50,0],[60,2],[70,5],[80,10],[90,15],[100,20],[110,30],[125,45],[150,60],[175,75],[200,90]],
  "attack_weights":[3,2,1],"defense_weights":[1,2,3],
  "style_attack":{"Sombra":20,"Arcanista":15},"style_defense":{"Bastião":20,"Arcanista":5},"gear_multiplier":1,"speed_multiplier":1,
  "counter_multiplier":1,"rune_points":[50,100,200,400,800,1600],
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
$$;

create function wealth.military_curve(nodes jsonb,x numeric) returns numeric
language sql immutable set search_path=pg_catalog,pg_temp as $$
 with p as (select (v->>0)::numeric a,(v->>1)::numeric b from jsonb_array_elements(nodes) v),
 lo as (select * from p order by case when a<=x then 0 else 1 end,case when a<=x then -a else a end limit 1),
 hi as (select * from p order by case when a>=x then 0 else 1 end,case when a>=x then a else -a end limit 1)
 select case when lo.a=hi.a then lo.b else lo.b+(x-lo.a)*(hi.b-lo.b)/(hi.a-lo.a) end from lo,hi
$$;
revoke all on function wealth.military_curve(jsonb,numeric) from public,anon,authenticated;
create or replace function wealth.military_runes(j jsonb) returns jsonb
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
       case when typ='Divindade' then p/2 when typ='Fúria' then p else 0 end,'defense',
       case when typ='Divindade' then p/2 when typ='Guardião' then p else 0 end) order by ord),'[]'::jsonb) from points
$$;

create or replace function wealth.military_components(
 style_name text,day_no int,rune_source jsonb,gear jsonb,home_level int,
 armed_levels int[],decor_defense int,legacy_attack bigint default 0,legacy_defense bigint default 0)
returns jsonb language plpgsql immutable set search_path=wealth,pg_temp as $$
declare cfg jsonb:=military_rules(); age int:=greatest(1,least(60,coalesce(day_no,1)+9));
 base int; ag bigint; dg bigint; ar bigint; dr bigint; ab bigint; db bigint; ast bigint; dst bigint;
 ap bigint; dp bigint; terr bigint; nat int; fort int; sty int; runes jsonb; raidbase bigint;
 la bigint:=greatest(0,coalesce(legacy_attack,0)); ld bigint:=greatest(0,coalesce(legacy_defense,0));
 ad int:=greatest(1,least(4,coalesce(home_level,1)))-1; dec int:=greatest(0,coalesce(decor_defense,0));
begin
 if style_name is null or style_name not in ('Bastião','Sombra','Sentinela','Arcanista') then raise exception 'Estilo inválido';end if;
 base:=floor(military_curve(cfg->'age_curve',age));
 ag:=greatest(0,coalesce((gear->>'attack')::bigint,0))+
 (greatest(0,coalesce((gear->>'speed')::bigint,0))+greatest(0,coalesce((gear->>'focus')::bigint,0)))/2;
 dg:=greatest(0,coalesce((gear->>'defense')::bigint,0))+
 (greatest(0,coalesce((gear->>'speed')::bigint,0))+greatest(0,coalesce((gear->>'focus')::bigint,0)))/2;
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
end$$;
CREATE OR REPLACE FUNCTION wealth.military_snapshot(w bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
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
  select c.effect,greatest(0,c.value) v
  from places p join catalog c on c.id=p.item where p.h=w and c.kind='counter'
  and p.slot in ('natural','choice') and c.effect in ('Bastião','Sombra','Sentinela','Arcanista') order by c.value desc,p.slot,c.id limit 1
 ) s;
 select coalesce(array_agg(a.forts[i]),'{}') into fortlevels from
 (select distinct u i from unnest(a.armed) u where u between 1 and 3) s;
 select coalesce(sum(v),0)::int into decor from (select c.military_defense_points v from places p join catalog c on c.id=p.item where p.h=w and p.slot~'^d[0-9]+$' and c.kind='decor' and c.recipe is not null order by v desc limit 4) q;
 return military_components(style_name,d,j,equipment||jsonb_build_object('counters',counters),a.home,fortlevels,decor,a.inherited_attack,a.inherited_defense)
  ||jsonb_build_object('code',a.code,'generation',a.generation);
end$function$
;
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
   p:=(x.v->>case when x.ord=1 and territorial_allowed and side_name='defense' then 'raid_base' else side_name end)::bigint*rate/100;pow:=(x.v->>'power')::bigint*rate/100;
   if p is null or p<0 or pow is null or pow<0 then raise exception 'Pontos inválidos';end if;
   total:=total+p;power:=power+pow;
   by_style:=by_style||jsonb_build_object(st,coalesce((by_style->>st)::bigint,0)+p);
   for y in select key,value from jsonb_each_text(coalesce(x.v->'counters','{}')) loop
     counters:=counters||jsonb_build_object(y.key,coalesce((counters->>y.key)::bigint,0)+greatest(0,y.value::bigint)*rate/100);
   end loop;
   if x.ord=1 and territorial_allowed and side_name='defense' then territory:=greatest(0,(x.v->>'territorial')::bigint);end if;
   detail:=detail||jsonb_build_array(jsonb_build_object('code',x.v->>'code','generation',coalesce((x.v->>'generation')::int,0),'style',st,'points',p,'power',pow,'principal',x.ord=1));
 end loop;
 return jsonb_build_object('personal',total,'power',power,'territorial',territory,'by_style',by_style,'counters',counters,'members',detail);
end$function$
;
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
 a:=military_team(attackers,case when duel then 'duel' else 'attack' end,mode='alliance_duel',false);
 b:=military_team(defenders,case when duel then 'duel' else 'defense' end,mode='alliance_duel',mode='raid');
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
end$function$
;
CREATE OR REPLACE FUNCTION wealth.military_resolve_due(t timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare b military_battles; r jsonb; cfg jsonb:=military_rules(); a jsonb; d jsonb;
 ap bigint; dp bigint; fraction numeric; cap numeric; protection int; x record; share record;
 exposed int; n int; deposited int; supports int; loot_report jsonb; distribution jsonb; done int:=0;
begin
 if not (select military_enabled from rules) then return 0;end if;
 if not exists(select from military_battles where status='preparing' and deadline<=t) then return 0;end if;
 if not pg_try_advisory_xact_lock(7283120) then return 0;end if;
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 for b in select * from military_battles where status='preparing' and deadline<=t order by deadline,id limit 25 for update loop
   if b.era<>(select current_era from aeterna_private.world) then
     update military_battles set status='cancelled',ended_at=t where id=b.id;
     update military_participants set active=false where battle_id=b.id;
     continue;
   end if;
   if b.mode in ('duel','alliance_duel') and b.accepted_at is null then
 update military_battles set status='cancelled',ended_at=t where id=b.id;
 update military_participants set active=false where battle_id=b.id;
 perform military_notify(b.id,t);done:=done+1;continue;end if;
 select jsonb_agg(snapshot order by principal desc,code) into a from military_participants where battle_id=b.id and side='attack';
   select jsonb_agg(snapshot order by principal desc,code) into d from military_participants where battle_id=b.id and side='defense';
   r:=military_result(b.mode,a,d); ap:=(r->>'attack_points')::bigint;dp:=(r->>'defense_points')::bigint;
   fraction:=0;loot_report:='{}';
   if b.mode='raid' then
     cap:=(cfg->>'normal_loot_pct')::numeric/100;
     fraction:=case when dp=0 then case when ap>0 then cap else 0 end else military_curve(cfg->'loot_curve',ap::numeric*100/dp)/100 end;
     if b.mode not in ('duel','alliance_duel') and not (r->>'honorable')::boolean then fraction:=least(fraction,(cfg->>'dishonorable_loot_pct')::numeric/100);end if;
     select (cfg->'warehouse_protection'->>(depot-1))::int into protection from homes where id=b.target;
     select count(*)-1 into supports from military_participants where battle_id=b.id and side='attack';
     for x in select e.key item,c.kind,least(greatest(0,(e.value->>'free')::int),greatest(0,free_qty(b.target,e.key))) eligible
       from jsonb_each(b.target_stock) e join catalog c on c.id=e.key
       where c.kind='material' or (c.kind='decor' and c.recipe is not null and c.price is null) order by e.key
     loop
       exposed:=greatest(0,x.eligible-ceil(x.eligible::numeric*protection/100)::int);
       n:=floor(exposed*fraction)::int;distribution:='{}';
       if n>0 then
         perform put(b.target,x.item,-n);
         -- Maior resto fracionário; em empate principal primeiro, depois código.
         for share in with weighted as (
           select home_id,code,principal,case when supports=0 then 100 when principal then (cfg->>'attack_leader_share')::int*supports else 100-(cfg->>'attack_leader_share')::int end weight
           from military_participants where battle_id=b.id and side='attack'
         ), shares as (
           select *,n::bigint*weight/(100*greatest(supports,1)) base,n::bigint*weight%(100*greatest(supports,1)) remainder from weighted
         ) select *, (base+case when row_number() over(order by remainder desc,principal desc,code)<=n-sum(base) over() then 1 else 0 end)::int amount from shares
         loop
           deposited:=case when x.kind='material' then least(share.amount,greatest(0,room(share.home_id))) else share.amount end;
           perform put(share.home_id,x.item,deposited);
           if share.amount>deposited then
             insert into stock(h,item,qty,waiting) values(share.home_id,x.item,0,share.amount-deposited)
             on conflict(h,item) do update set waiting=stock.waiting+excluded.waiting;
           end if;
           distribution:=distribution||jsonb_build_object(share.code,jsonb_build_object('amount',share.amount,'waiting',share.amount-deposited));
         end loop;
       end if;
       loot_report:=loot_report||jsonb_build_object(x.item,jsonb_build_object('eligible',x.eligible,'protected',x.eligible-exposed,'exposed',exposed,'taken',n,'distribution',distribution));
     end loop;
     r:=r||jsonb_build_object('warehouse_protection',protection);
   end if;
   if b.mode not in ('duel','alliance_duel') and not (r->>'honorable')::boolean then
     update homes set military_coward_until=t+make_interval(secs=>(cfg->>'cowardice_seconds')::int),revision=revision+1
     where id in(select home_id from military_participants where battle_id=b.id and side='attack');
   end if;
   if b.mode not in ('duel','alliance_duel') then update homes set shield=greatest(shield,t+make_interval(secs=>(cfg->>'post_attack_seconds')::int)),revision=revision+1 where id=b.target;end if;
   update military_battles set status='resolved',ended_at=t,result=r||jsonb_build_object('loot_fraction',fraction),loot=loot_report where id=b.id; perform military_recognize(b.id,t);
   update military_participants set active=false where battle_id=b.id;
   perform military_notify(b.id,t);done:=done+1;
 end loop;
 return done;
end$function$
;
commit;
