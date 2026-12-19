begin;
set local lock_timeout='5s';
alter table wealth.rules add column military_enabled boolean not null default false;
alter table wealth.homes add column military_coward_until timestamptz;
alter table wealth.military_battles add column result jsonb,add column loot jsonb;

-- Só o servidor calcula, usando os pontos e o estoque capturados na declaração.
create function wealth.military_resolve_due(t timestamptz) returns int
language plpgsql set search_path=wealth,pg_temp as $$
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
   select jsonb_agg(snapshot order by principal desc,code) into a from military_participants where battle_id=b.id and side='attack';
   select jsonb_agg(snapshot order by principal desc,code) into d from military_participants where battle_id=b.id and side='defense';
   r:=military_result(b.mode,a,d); ap:=(r->>'attack_points')::bigint;dp:=(r->>'defense_points')::bigint;
   fraction:=0;loot_report:='{}';
   if b.mode='raid' and r->>'outcome'='attack' then
     cap:=(cfg->>'normal_loot_pct')::numeric/100;
     fraction:=case when dp=0 then cap else least(cap,cap*(ap-dp)::numeric/dp) end;
     if not (r->>'honorable')::boolean then fraction:=least(fraction,(cfg->>'dishonorable_loot_pct')::numeric/100);end if;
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
   if not (r->>'honorable')::boolean then
     update homes set military_coward_until=t+make_interval(secs=>(cfg->>'cowardice_seconds')::int),revision=revision+1
     where id in(select home_id from military_participants where battle_id=b.id and side='attack');
   end if;
   update homes set shield=greatest(shield,t+make_interval(secs=>(cfg->>'post_attack_seconds')::int)),revision=revision+1 where id=b.target;
   update military_battles set status='resolved',ended_at=t,result=r||jsonb_build_object('loot_fraction',fraction),loot=loot_report where id=b.id;
   update military_participants set active=false where battle_id=b.id;
   perform military_notify(b.id,t);done:=done+1;
 end loop;
 return done;
end$$;

-- Um worker global, sem polling por jogador. A ativação não faz parte da migração.
create function wealth.military_worker() returns int language plpgsql set search_path=wealth,pg_temp as $$
begin
 if (select mode from aeterna_private.vigil for share) is distinct from 'live' then return 0;end if;
 return military_resolve_due(clock_timestamp());
end$$;
create function wealth.military_configure(enabled boolean) returns void language plpgsql set search_path=wealth,pg_temp as $$
begin
 if enabled is null then raise exception 'Configuração inválida';end if;
 perform pg_advisory_xact_lock(7283120);
 if not enabled and exists(select from military_battles where status='preparing') then raise exception 'Existem batalhas em preparação';end if;
 if enabled then
   perform cron.schedule('aeterna-military','5 seconds','select wealth.military_worker()');
 else
   if exists(select from cron.job where jobname='aeterna-military') then perform cron.unschedule('aeterna-military');end if;
 end if;
 update rules set military_enabled=enabled;
end$$;

-- Somente participantes podem consultar o detalhamento. Sem estoque integral,
-- sem atributos congelados além dos pontos necessários para explicar o resultado.
create function public.military_reports() returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.chronicles; reports jsonb;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 select * into strict c from public.chronicles where owner_id=auth.uid();
 select coalesce(jsonb_agg(to_jsonb(q) order by ended_at desc),'[]') into reports from (
 select b.id,b.mode,b.actor_name,b.target_name,b.ended_at,b.result,b.loot,p.side
 from wealth.military_participants p join wealth.military_battles b on b.id=p.battle_id
 join wealth.homes h on h.id=p.home_id
 where h.owner_id=auth.uid() and p.code=c.chronicle_code and b.status='resolved'
 order by b.ended_at desc limit 30) q;
 return reports;
end$$;

-- Entrada autenticada controlada. O cliente nunca escolhe a identidade, relógio
-- ou pontos de combate. Flag desativada até a homologação do pacote inteiro.
create function public.military_action(req jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.chronicles; w bigint; bid uuid; op text:=req->>'op'; t timestamptz;
begin
 perform aeterna_private.gate('wealth');
 if auth.uid() is null or public.pin_ready() is not true then raise insufficient_privilege;end if;
 if op is null or op not in ('declare','reinforce','cancel') then raise exception 'Ação militar inválida';end if;
 perform wealth.military_resolve_due(clock_timestamp());
 perform pg_advisory_xact_lock(7283120);
 perform 1 from aeterna_private.world for share;
 perform pg_advisory_xact_lock(201955);
 if not (select military_enabled from wealth.rules) then raise exception 'Guerra indisponível';end if;
 select * into strict c from public.chronicles where owner_id=auth.uid() for update;
 select id into strict w from wealth.homes where owner_id=auth.uid() and code=c.chronicle_code
 and era=(select current_era from aeterna_private.world);
 t:=clock_timestamp();
 if op<>'cancel' and (req->>'expected')::timestamptz is distinct from c.last_seen then raise exception 'Sessão desatualizada';end if;
 if op='declare' then
   bid:=wealth.military_declare(w,(req->>'target')::bigint,req->>'mode',(req->>'grouped')::boolean,t);
 elsif op='reinforce' then
   bid:=(req->>'battle_id')::uuid;
   perform wealth.military_reinforce(bid,w,req->>'side',t);
   perform wealth.military_notify(bid,t);
 else
   bid:=(req->>'battle_id')::uuid;perform wealth.military_cancel(bid,w,t);
 end if;
 select * into strict c from public.chronicles where owner_id=auth.uid();
 return jsonb_build_object('battle_id',bid,'last_seen',c.last_seen,'shieldExpiresAt',coalesce(c.dados_json->'shieldExpiresAt','0'),
 'shieldDays',coalesce(c.dados_json->'shieldDays','0'),'autoProtHours',coalesce(c.dados_json->'autoProtHours','0'));
end$$;

do $$
declare s text;
begin
 s:=pg_get_functiondef('wealth.bot_economy(bigint)'::regprocedure);
 if strpos(s,'if not found then return; end if;')=0 then raise exception 'bot_economy incompatível';end if;
 execute replace(s,'if not found then return; end if;','if not found then return; end if; if military_locked(a.code) then return;end if;');
 s:=pg_get_functiondef('public.military_status()'::regprocedure);
 execute replace(s,'select * into strict c from public.chronicles','perform wealth.military_resolve_due(clock_timestamp()); select * into strict c from public.chronicles');
end$$;
revoke all on function wealth.military_resolve_due(timestamptz),wealth.military_worker(),wealth.military_configure(boolean) from public,anon,authenticated;
revoke all on function public.military_reports(),public.military_action(jsonb) from public,anon;
grant execute on function public.military_reports(),public.military_action(jsonb) to authenticated;
commit;
