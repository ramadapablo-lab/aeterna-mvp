begin;
set local lock_timeout='5s';
-- Só examina batalhas já resolvidas, sem consultar o cliente, sem cron adicional.
-- Índice por par evita varrer o histórico completo em cada resolução.
create index military_pair_review on wealth.military_battles
 (era,least(actor,target),greatest(actor,target),ended_at desc) where status='resolved';
create index military_actor_review on wealth.military_battles(era,actor,ended_at desc) where status='resolved';

create function wealth.sentinela_review_battle() returns trigger
language plpgsql security definer set search_path=wealth,pg_temp as $$
declare lo bigint; hi bigint; pair_count int; duel_count int; win_lo int;win_hi int;
 raid_count int; raid_opponents int; evidence jsonb; key text; reason text; who text; bucket text;
begin
 if new.status<>'resolved' or new.recognition is null or old.recognition is not null
    or new.result->>'outcome' not in ('attack','defense') then return new;end if;
 -- Autônomos não geram reconhecimento; não suspeitar de jogadores por enfrentá-los.
 if exists(select from military_participants p join homes h on h.id=p.home_id where p.battle_id=new.id and h.owner_id is null) then return new;end if;
 lo:=least(new.actor,new.target);hi:=greatest(new.actor,new.target);
 select code into who from homes where id=new.actor;
 bucket:=floor(extract(epoch from new.ended_at)/21600)::bigint::text;
 if new.mode='duel' then
   select count(*),count(*) filter(where mode='duel'),
    count(*) filter(where mode='duel' and winner=lo),count(*) filter(where mode='duel' and winner=hi),
    jsonb_agg(jsonb_build_object('battle',id,'mode',mode,'ended',ended_at,'winner_home',winner,
       'attack_points',result->'attack_points','defense_points',result->'defense_points','recognition',recognition) order by ended_at)
   into pair_count,duel_count,win_lo,win_hi,evidence from (
     select b.*,case when b.result->>'outcome'='attack' then b.actor else b.target end winner
     from military_battles b where b.era=new.era and least(b.actor,b.target)=lo and greatest(b.actor,b.target)=hi
       and b.status='resolved' and b.ended_at between new.ended_at-interval '6 hours' and new.ended_at
       and b.result->>'outcome' in ('attack','defense')
     order by b.ended_at desc,b.id limit 30
   ) q;
   if duel_count>=4 and win_lo>=2 and win_hi>=2 then
     reason:='Sentinela militar · vitórias alternadas em duelos (revisar)';
     key:='military/duel/'||new.era||'/'||lo||'/'||hi||'/'||bucket;
   end if;
 elsif new.mode='raid' and new.result->>'outcome'='attack' then
   -- Repetir um saque é permitido. Apenas sinalizar séries de saques
   -- desonrosos vencidos contra vários alvos humanos; não alegar fraude.
   select count(*),count(distinct q.target),jsonb_agg(jsonb_build_object('battle',q.id,'target',q.target,'ended',q.ended_at,
     'attack_points',q.result->'attack_points','defense_points',q.result->'defense_points','loot',q.loot) order by q.ended_at)
   into raid_count,raid_opponents,evidence from (
     select b.* from military_battles b join homes h on h.id=b.target and h.owner_id is not null
     where b.era=new.era and b.actor=new.actor and b.mode='raid' and b.status='resolved'
       and b.ended_at between new.ended_at-interval '6 hours' and new.ended_at
       and b.result->>'outcome'='attack' and b.result->>'honorable'='false'
     order by b.ended_at desc,b.id limit 30
   ) q;
   if raid_count>=6 and raid_opponents>=3 then
     reason:='Sentinela militar · série de saques desonrosos a vários alvos (revisar)';
     key:='military/raid/'||new.era||'/'||new.actor||'/'||bucket;
   end if;
 end if;
 if reason is not null then
   -- Reutiliza o tipo de alerta, RLS e painel administrativo existentes.
   insert into public.aeterna_security_alerts(kind,subject,asc_key,created_at,chronicle_code,reason,evidence)
    values('asc_progress',key,key,new.ended_at,who,reason,
     jsonb_build_object('review_only',true,'era',new.era,'period_hours',6,'battles',evidence))
   on conflict(asc_key) do nothing;
 end if;
 return new;
end$$;
revoke all on function wealth.sentinela_review_battle() from public,anon,authenticated;
create trigger sentinela_military_review after update of recognition on wealth.military_battles
 for each row execute function wealth.sentinela_review_battle();
commit;
