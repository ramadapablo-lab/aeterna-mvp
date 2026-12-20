begin;
-- Metadado exclusivamente visual: jogadores antigos mantêm a arte anterior
-- até escolherem. Uma sessão antiga não apaga uma escolha já gravada.
create function aeterna_private.preserve_portrait() returns trigger
language plpgsql set search_path='' as $$
declare prior text; chosen text:=new.dados_json->>'portraitVariant';
begin
 if chosen is not null and chosen not in ('m','f') then raise exception 'Aparência inválida'; end if;
 if tg_op='UPDATE' and old.chronicle_code=new.chronicle_code then
  prior:=old.dados_json->>'portraitVariant';
  if prior in ('m','f') then
   if chosen is null then new.dados_json:=jsonb_set(new.dados_json,'{portraitVariant}',to_jsonb(prior));
   elsif chosen<>prior and (case when old.dados_json->>'createdAt' ~ '^[0-9]{10,16}$'
      then floor(extract(epoch from now())*1000)-(old.dados_json->>'createdAt')::bigint>=86400000 else true end)
   then raise exception 'A aparência já foi escolhida'; end if;
  end if;
 end if;
 return new;
end$$;
create trigger preserve_portrait before insert or update of dados_json on public.chronicles
for each row execute function aeterna_private.preserve_portrait();
revoke all on function aeterna_private.preserve_portrait() from public,anon,authenticated;

create function wealth.portrait_variant(z wealth.homes) returns text
language sql stable set search_path='' as $$
 select case when z.owner_id is null then case when right(md5(z.code),1) in ('0','2','4','6','8','a','c','e') then 'm' else 'f' end
 else (select case when c.dados_json->>'portraitVariant' in ('m','f') then c.dados_json->>'portraitVariant' end
 from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code) end
$$;
create function wealth.portrait_tier(d int) returns int
language sql immutable set search_path='' as $$
 select case when d<=5 then 1 when d<=20 then 2 when d<=44 then 3 else 4 end
$$;
revoke all on function wealth.portrait_variant(wealth.homes),wealth.portrait_tier(int) from public,anon,authenticated;

create or replace view public.aeterna_public_profiles as
 select chronicle_code,player_name,creature_id,style,real_day,0 as years,0 as steps,
 raids_won,defenses_won,rares_completed,is_eternal,is_divo,
 case when dados_json->>'portraitVariant' in ('m','f') then dados_json->>'portraitVariant' end as portrait_variant
 from public.chronicles where owner_id is not null;

do $$
declare s text; t text;
begin
 s:=pg_get_functiondef('wealth.map_profile(wealth.homes,wealth.homes,integer)'::regprocedure);
 t:=replace(s,'jsonb_build_object(''coward_until'',','jsonb_build_object(''portrait_variant'',wealth.portrait_variant(z),''portrait_tier'',case when exists(select from public.chronicles c where c.owner_id=z.owner_id and c.chronicle_code=z.code and (c.is_eternal or c.is_divo)) then 4 else wealth.portrait_tier(d) end,''coward_until'',');
 if s=t then raise exception 'Perfil incompatível';end if;execute t;
 s:=pg_get_functiondef('wealth.military_snapshot(bigint)'::regprocedure);
 t:=replace(s,'''code'',a.code,''generation'',a.generation','''code'',a.code,''generation'',a.generation,''portrait_variant'',wealth.portrait_variant(a),''portrait_tier'',wealth.portrait_tier(d),''portrait_people'',a.people');
 if s=t then raise exception 'Snapshot incompatível';end if;execute t;
 s:=pg_get_functiondef('wealth.military_team(jsonb,text,boolean,boolean)'::regprocedure);
 t:=replace(s,'''code'',x.v->>''code''','''code'',x.v->>''code'',''portrait_variant'',x.v->>''portrait_variant'',''portrait_tier'',x.v->''portrait_tier'',''portrait_people'',x.v->>''portrait_people''');
 if s=t then raise exception 'Relatório incompatível';end if;execute t;
end$$;
notify pgrst,'reload schema';
commit;
