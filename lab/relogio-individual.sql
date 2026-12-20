-- Protótipo de homologação, NÃO é uma migração liberada para produção.
-- A idade fica no servidor, separada do calendário da Era.
begin;
create table aeterna_private.chronicle_life (
 code text primary key references public.chronicles(chronicle_code) on delete cascade,
 born_at timestamptz not null,
 legacy_anchor boolean not null default false
);
alter table aeterna_private.chronicle_life enable row level security;
revoke all on aeterna_private.chronicle_life from public,anon,authenticated;

-- As crônicas existentes conservam a maior idade entre a registrada e
-- o tempo decorrido desde a criação aprovada pelo servidor; nunca a idade global.
with origins as (
 select chronicle_code,greatest(1,least(63,coalesce(real_day,1))) saved,
 least(now(),case when dados_json->>'createdAt' ~ '^[0-9]{10,16}$'
 then to_timestamp((dados_json->>'createdAt')::bigint/1000.0) else coalesce(created_at,now()) end) origin
 from public.chronicles where owner_id is not null
)
insert into aeterna_private.chronicle_life(code,born_at,legacy_anchor)
select chronicle_code,origin-greatest(0,saved-(1+floor(extract(epoch from (now()-origin))/86400)::int))*interval '24 hours',false
from origins;

-- Conserva a unicidade das recompensas civis já concedidas pelo calendário antigo.
update wealth.reward_grants set event='civil:'||((at at time zone 'UTC'-interval '10 hours')::date)::text||':'||
 case when event ~ '^[0-9]+:daily:' then 'daily:style' else regexp_replace(event,'^[0-9]+:','') end
where event ~ '^[0-9]+:(farm:[0-9]+|daily:.*|family|epoch)$';

create function aeterna_private.start_chronicle_life() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.owner_id is not null then
  insert into aeterna_private.chronicle_life(code,born_at)
  values(new.chronicle_code,clock_timestamp());
 end if;
 return new;
end$$;
create trigger start_chronicle_life after insert on public.chronicles
for each row execute function aeterna_private.start_chronicle_life();
revoke all on function aeterna_private.start_chronicle_life() from public,anon,authenticated;

-- Tempo corrido no servidor: 24 horas completas para cada ano de vida.
-- 1..60: jornada, 61..63: arrebatamento; 64: apto a encerrar a existência.
-- Nenhuma dependência do dia/ano da Era. Não retornar data de nascimento
-- no perfil público, somente a fase quando os pontos de leitura forem adaptados.
create function aeterna_private.life_day(code_in text,at_time timestamptz) returns int
language sql stable set search_path='' as $$
 select least(64,greatest(1,1+floor(extract(epoch from (at_time-born_at))/86400)::int))
 from aeterna_private.chronicle_life where code=code_in
$$;
create function aeterna_private.life_phase(life_day int) returns text
language sql immutable set search_path='' as $$
 select case when life_day is null then null
 when life_day<=5 then 'Infância' when life_day<=20 then 'Juventude'
 when life_day<=44 then 'Maioridade' when life_day<=60 then 'Limiar'
 when life_day<=63 then 'Arrebatamento' else 'Fim da existência' end
$$;
revoke all on function aeterna_private.life_day(text,timestamptz),aeterna_private.life_phase(int) from public,anon,authenticated;
commit;
