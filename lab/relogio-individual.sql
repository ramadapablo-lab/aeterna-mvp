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

-- Preserva a idade que o personagem já possuía na regra global.
-- Para antigos, mantém a próxima virada no horário que já conheciam.
with ref as (
 select (date_trunc('day',now() at time zone 'UTC'-interval '10 hours') at time zone 'UTC')+interval '10 hours' as midnight,
 (select day from aeterna_private.calendar_at(now())) as era_day
)
insert into aeterna_private.chronicle_life(code,born_at,legacy_anchor)
select c.chronicle_code, ref.midnight - (greatest(1,least(63,greatest(coalesce(c.real_day,1),ref.era_day)))-1)*interval '24 hours',true
from public.chronicles c cross join ref
where c.owner_id is not null;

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
