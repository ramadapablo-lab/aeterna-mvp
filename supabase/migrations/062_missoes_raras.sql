-- Private, one-shot trials. Release switch is deliberately off until coordinated rollout.
create table aeterna_private.rare_release(
 singleton boolean primary key default true check(singleton), activated_at timestamptz
);
insert into aeterna_private.rare_release(singleton) values(true);
create table aeterna_private.rare_attempts(
 owner_id uuid not null, code text not null, mission int not null check(mission between 1 and 6),
 started_at timestamptz not null, deadline timestamptz not null, last_action timestamptz not null,
 turn int not null default 0, score int not null default 0, outcome text not null default 'active'
 check(outcome in ('active','failed','complete','excellent','triumph')),
 game jsonb not null, reward numeric(10,2) not null default 0, narrative_choice int check(narrative_choice between 0 and 1),
 primary key(owner_id,code,mission)
);
alter table aeterna_private.rare_release enable row level security;
alter table aeterna_private.rare_attempts enable row level security;
revoke all on aeterna_private.rare_release,aeterna_private.rare_attempts from public,anon,authenticated;

create function aeterna_private.rare_shuffle(n int) returns jsonb
language sql volatile set search_path='' as $$
 select jsonb_agg(i order by random()) from generate_series(0,n-1) i;
$$;
create function aeterna_private.rare_init(m int, ms bigint) returns jsonb
language plpgsql volatile set search_path='' as $$
declare v jsonb; w jsonb; z jsonb; board text[]:=array['#######','#S...K#','#.#.#.#','#T#...#','#.#P#.#','#P...E#','#######'];
begin
 case m
 when 1 then return jsonb_build_object('target',floor(random()*12)::int,'options',aeterna_private.rare_shuffle(12));
 when 2 then
   select jsonb_agg(value) into v from (select value from jsonb_array_elements(aeterna_private.rare_shuffle(12)) limit 5) q;
   select jsonb_agg(value) into w from (select value from jsonb_array_elements(aeterna_private.rare_shuffle(12)) limit 7) q;
   return jsonb_build_object('first',v,'second',w,'show_until',ms+4000,'options',aeterna_private.rare_shuffle(12));
 when 3 then
   v:=aeterna_private.rare_shuffle(24);
   select jsonb_agg(value) into w from (select value from jsonb_array_elements(v) limit 9) q;
   return jsonb_build_object('target',w,'options',aeterna_private.rare_shuffle(24),'used','[]'::jsonb);
 when 4 then
   if random()<0.5 then select array_agg(reverse(line) order by ord) into board from unnest(board) with ordinality b(line,ord);end if;
   return jsonb_build_object('map',to_jsonb(board),'x',strpos(board[2],'S')-1,'y',1,'key',false,'moves',0,'portal',false,'traps',0);
 when 5 then return jsonb_build_object('hp',14,'enemy',20,'energy',4,'intent',floor(random()*3)::int);
 when 6 then
   v:=aeterna_private.rare_shuffle(6);w:=aeterna_private.rare_shuffle(6);
   return jsonb_build_object('relic',v,'land',w);
 else raise exception 'Prova inválida';
 end case;
end $$;

-- Only these fields are projected to a player. R2 sequences disappear after
-- the reveal; R6's solutions are replaced by solvable adjacency clues.
create function aeterna_private.rare_view(a aeterna_private.rare_attempts, ms bigint) returns jsonb
language plpgsql stable set search_path='' as $$
declare g jsonb:=a.game; v jsonb; clues jsonb:='[]'; i int; j int; k int;
begin
 if a.outcome='active' then
 case a.mission
 when 1,3,4,5 then v:=g;
 when 2 then
   v:=jsonb_build_object('options',g->'options','length',case when a.turn<5 then 5 else 7 end,'show_until',g->'show_until');
   if ms<(g->>'show_until')::bigint then v:=v||jsonb_build_object('reveal',case when a.turn<5 then g->'first' else g->'second' end);end if;
 when 6 then
   -- Each column is a permutation (0..5). Anchor + directed successor
   -- relationships uniquely determine every value without returning answers.
   for k in 0..1 loop
     for i in 0..5 loop
       v:=case when k=0 then g->'relic' else g->'land' end;
       select ord::int-1 into j from jsonb_array_elements_text(v) with ordinality x(value,ord) where value::int=i;
       if i=0 then clues:=clues||jsonb_build_array(jsonb_build_object('kind',k,'anchor',j));
       else
         clues:=clues||jsonb_build_array(jsonb_build_object('kind',k,'after',j,'before',(select ord::int-1 from jsonb_array_elements_text(v) with ordinality x(value,ord) where value::int=i-1)));
       end if;
     end loop;
   end loop;
   select jsonb_agg(value order by (value->>'kind')::int, (value->>'after')::int nulls first) into clues from jsonb_array_elements(clues);
   v:=jsonb_build_object('clues',clues);
 end case;
 end if;
 return jsonb_build_object('mission',a.mission,'outcome',a.outcome,'turn',a.turn,'score',a.score,'reward',a.reward,'narrative_choice',a.narrative_choice,'now',ms,'deadline',floor(extract(epoch from a.deadline)*1000)::bigint,'game',v);
end $$;

create function aeterna_private.rare_grade(a aeterna_private.rare_attempts) returns aeterna_private.rare_attempts
language plpgsql stable set search_path='' as $$
declare limits int[]; base numeric;
begin
 limits:=case a.mission when 1 then array[4,6,7] when 2 then array[7,10,12] when 3 then array[6,8,9] when 4 then array[1,2,3] when 5 then array[1,2,3] when 6 then array[8,10,12] end;
 a.outcome:=case when a.score>=limits[3] then 'triumph' when a.score>=limits[2] then 'excellent' when a.score>=limits[1] then 'complete' else 'failed' end;
 base:=(array[10,15,20,25,30,35])[a.mission];
 a.reward:=base*case a.outcome when 'triumph' then 1 when 'excellent' then 0.8 when 'complete' then 0.6 else 0 end;
 return a;
end $$;

create function aeterna_private.rare_step(a aeterna_private.rare_attempts, req jsonb, t timestamptz, d int)
returns aeterna_private.rare_attempts language plpgsql volatile set search_path='' as $$
declare m int:=a.mission; ms bigint:=floor(extract(epoch from t)*1000)::bigint; op text:=req->>'op';
g jsonb; choice int; target int; penalty int:=0; finish boolean:=false;
x int;y int;cell text;rowtext text;hp int;enemy int;energy int;intent int;i int;
rr jsonb;ll jsonb;
begin
 if a.outcome<>'active' then return a;end if;
 if t>=a.deadline or d>60 then finish:=true;
 elsif op in ('start','status') then return a;
 elsif op='act' then
   if coalesce(req->>'turn','') !~ '^[0-9]{1,2}$' or (req->>'turn')::int<>a.turn then return a;end if;
   if t<a.last_action+interval '200 milliseconds' then return a;end if;
   g:=a.game;
   if m<>6 then
     if coalesce(req->>'choice','') !~ '^[0-9]{1,2}$' then raise exception 'Ação inválida';end if;
     choice:=(req->>'choice')::int;
   end if;
   case m
   when 1 then
     if choice>11 then raise exception 'Runa inválida';end if;
     if choice=(g->>'target')::int then a.score:=a.score+1;else penalty:=3;end if;
     a.turn:=a.turn+1;finish:=a.score=7 or a.turn>=30;
     g:=jsonb_build_object('target',floor(random()*12)::int,'options',aeterna_private.rare_shuffle(12));
   when 2 then
     if choice>11 then raise exception 'Runa inválida';end if;
     if ms<(g->>'show_until')::bigint then return a;end if;
     target:=case when a.turn<5 then (g->'first'->>a.turn)::int else (g->'second'->>(a.turn-5))::int end;
     if choice=target then a.score:=a.score+1;else penalty:=3;end if;
     a.turn:=a.turn+1;finish:=a.turn=12;
     if a.turn=5 then g:=g||jsonb_build_object('show_until',ms+5000,'options',aeterna_private.rare_shuffle(12));end if;
   when 3 then
     if choice>23 or g->'used' @> jsonb_build_array(choice) then raise exception 'Fragmento inválido';end if;
     if choice=(g->'target'->>a.score)::int then
       a.score:=a.score+1;g:=g||jsonb_build_object('used',g->'used'||jsonb_build_array(choice));
     else penalty:=3;end if;
     a.turn:=a.turn+1;finish:=a.score=9 or a.turn>=35;
   when 4 then
     if choice>3 then raise exception 'Movimento inválido';end if;
     x:=(g->>'x')::int+case choice when 1 then 1 when 3 then -1 else 0 end;
     y:=(g->>'y')::int+case choice when 2 then 1 when 0 then -1 else 0 end;
     cell:=substr(g->'map'->>y,x+1,1);
     if cell is null or cell='' or cell='#' or (cell='E' and not (g->>'key')::boolean) then raise exception 'Caminho bloqueado';end if;
     if cell='K' then g:=g||'{"key":true}'::jsonb;end if;
     if cell='T' then penalty:=5;g:=g||jsonb_build_object('traps',(g->>'traps')::int+1);end if;
     if cell='P' and not(g->>'portal')::boolean then
       for i in 0..6 loop rowtext:=g->'map'->>i;
         if strpos(rowtext,'P')>0 and i<>y then x:=strpos(rowtext,'P')-1;y:=i;exit;end if;
       end loop;
       g:=g||'{"portal":true}'::jsonb;
     end if;
     a.turn:=a.turn+1;g:=g||jsonb_build_object('x',x,'y',y,'moves',a.turn);
     if cell='E' then a.score:=case when a.turn<=10 and (g->>'traps')::int=0 then 3 when a.turn<=15 then 2 else 1 end;finish:=true;
     elsif a.turn>=22 then finish:=true;end if;
   when 5 then
     if choice>3 then raise exception 'Ação inválida';end if;
     hp:=(g->>'hp')::int;enemy:=(g->>'enemy')::int;energy:=(g->>'energy')::int;intent:=(g->>'intent')::int;
     if choice=3 and energy<3 or choice=2 and energy<1 then raise exception 'Energia insuficiente';end if;
     -- 0 attack, 1 defense (recharges), 2 counter, 3 special.
     case choice
     when 0 then enemy:=enemy-case intent when 1 then 1 else 4 end; energy:=least(5,energy+1);
     when 1 then energy:=least(5,energy+2);
     when 2 then enemy:=enemy-case intent when 2 then 6 when 0 then 4 else 1 end;energy:=energy-1;
     when 3 then enemy:=enemy-case intent when 1 then 3 else 8 end;energy:=energy-3;
     end case;
     if enemy>0 then hp:=hp-case intent when 0 then case choice when 1 then 0 when 2 then 1 else 4 end
       when 1 then 0 else case choice when 2 then 0 when 1 then 2 else 5 end end;end if;
     a.turn:=a.turn+1;
     g:=jsonb_build_object('hp',greatest(0,hp),'enemy',greatest(0,enemy),'energy',energy,'intent',floor(random()*3)::int);
     if enemy<=0 then a.score:=case when hp>=10 then 3 when hp>=5 then 2 else 1 end;finish:=true;
     elsif hp<=0 or a.turn>=16 then finish:=true;end if;
   when 6 then
     rr:=req->'relic';ll:=req->'land';
     if jsonb_typeof(rr) is distinct from 'array' or jsonb_typeof(ll) is distinct from 'array' then raise exception 'Associações inválidas';end if;
     if jsonb_array_length(rr)<>6 or jsonb_array_length(ll)<>6 or
        exists(select 1 from jsonb_array_elements(rr||ll) v where jsonb_typeof(v)<>'number' or v::text !~ '^[0-5]$') or
        (select count(distinct v) from jsonb_array_elements(rr) v)<>6 or (select count(distinct v) from jsonb_array_elements(ll) v)<>6 then raise exception 'Use cada relíquia e território uma única vez';end if;
     for i in 0..5 loop
       if rr->i=g->'relic'->i then a.score:=a.score+1;end if;
       if ll->i=g->'land'->i then a.score:=a.score+1;end if;
     end loop;
     a.turn:=1;finish:=true;
   end case;
   a.game:=g;a.last_action:=t;a.deadline:=a.deadline-make_interval(secs=>penalty);
   if t>=a.deadline then finish:=true;end if;
 end if;
 if finish then a:=aeterna_private.rare_grade(a);end if;
 return a;
end $$;

-- RPC logic: database clock, row lock, sequence check and terminal results.
-- Internal state cannot be written by clients; only legal actions advance it.
create function public.rare_trial(req jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); c public.chronicles; a aeterna_private.rare_attempts;
 m int; d int; due int; dur int; release timestamptz; t timestamptz; ms bigint; op text;
 status text; idx int; tries jsonb:='[]';
begin
 if u is null or req is null or jsonb_typeof(req)<>'object' or octet_length(req::text)>4096 then raise insufficient_privilege;end if;
 op:=req->>'op';
 if op not in ('list','start','status','act','claim') or op is null then raise exception 'Operação inválida';end if;
 perform aeterna_private.gate(case when op='start' then 'rare' else 'status' end,null);
 if op in ('start','act','claim') then perform wealth.military_guard();end if;
 perform aeterna_private.roll_world();
 perform 1 from aeterna_private.world for share;
 select * into c from public.chronicles where owner_id=u;
 if not found or c.is_divo or c.is_eternal then raise exception 'Crônica indisponível';end if;
 t:=clock_timestamp();ms:=floor(extract(epoch from t)*1000)::bigint;
 select activated_at into release from aeterna_private.rare_release where singleton;
 if release is null then return jsonb_build_object('enabled',false);end if;
 d:=aeterna_private.life_day(c.chronicle_code,t);
 if d is null then raise exception 'Calendário indisponível';end if;
 if op='list' then
   for idx in 1..6 loop
     due:=(array[10,18,28,40,48,56])[idx];
     select * into a from aeterna_private.rare_attempts where owner_id=u and code=c.chronicle_code and mission=idx;
     status:=case when coalesce(c.dados_json->'completedRare','[]') ? ('r'||idx) then 'claimed'
      when found then case when a.outcome='active' and t>=a.deadline then 'active' else a.outcome end
      when d<due then 'future'
      when d=due or (d>due and d<=60 and t<release+interval '24 hours' and aeterna_private.life_day(c.chronicle_code,release)>=due) then 'available' else 'expired' end;
     tries:=tries||jsonb_build_array(jsonb_build_object('mission',idx,'status',status,'reward',coalesce(a.reward,0),'narrative_choice',a.narrative_choice));
   end loop;
   return jsonb_build_object('enabled',true,'missions',tries);
 end if;
 if coalesce(req->>'mission','') !~ '^[1-6]$' then raise exception 'Prova inválida';end if;
 m:=(req->>'mission')::int;due:=(array[10,18,28,40,48,56])[m];dur:=(array[30,60,60,75,90,120])[m];
 -- Serialize starts and all subsequent actions, including simultaneous devices.
 perform pg_advisory_xact_lock(hashtextextended(u::text||':'||c.chronicle_code||':'||m,0));
 t:=clock_timestamp();ms:=floor(extract(epoch from t)*1000)::bigint;d:=aeterna_private.life_day(c.chronicle_code,t);
 select * into a from aeterna_private.rare_attempts where owner_id=u and code=c.chronicle_code and mission=m for update;
 if not found then
   if op<>'start' then raise exception 'Tentativa ainda não iniciada';end if;
   if coalesce(c.dados_json->'completedRare','[]') ? ('r'||m) or d>60 or not(d=due or (d>due and t<release+interval '24 hours' and aeterna_private.life_day(c.chronicle_code,release)>=due)) then raise exception 'Missão indisponível';end if;
   insert into aeterna_private.rare_attempts(owner_id,code,mission,started_at,deadline,last_action,game)
     values(u,c.chronicle_code,m,t,t+make_interval(secs=>dur),t,aeterna_private.rare_init(m,ms)) returning * into a;
   return aeterna_private.rare_view(a,ms);
 end if;
 if op='claim' then
   if a.outcome not in ('complete','excellent','triumph') then raise exception 'Conquista indisponível';end if;
   if coalesce(req->>'choice','') !~ '^[01]$' then raise exception 'Escolha narrativa inválida';end if;
   if a.narrative_choice is null then a.narrative_choice:=(req->>'choice')::int;
     update aeterna_private.rare_attempts set narrative_choice=a.narrative_choice where owner_id=u and code=c.chronicle_code and mission=m;
   end if;
   return aeterna_private.rare_view(a,ms);
 end if;
 a:=aeterna_private.rare_step(a,req,t,d);
 update aeterna_private.rare_attempts set deadline=a.deadline,last_action=a.last_action,turn=a.turn,score=a.score,outcome=a.outcome,game=a.game,reward=a.reward where owner_id=u and code=c.chronicle_code and mission=m;
 return aeterna_private.rare_view(a,ms);
end $$;

revoke all on function public.rare_trial(jsonb) from public,anon;
grant execute on function public.rare_trial(jsonb) to authenticated;
revoke all on function aeterna_private.rare_shuffle(int),aeterna_private.rare_init(int,bigint),
 aeterna_private.rare_view(aeterna_private.rare_attempts,bigint),aeterna_private.rare_grade(aeterna_private.rare_attempts),aeterna_private.rare_step(aeterna_private.rare_attempts,jsonb,timestamptz,int) from public,anon,authenticated;

-- Existing save_world is kept intact. This guard only rejects new rare IDs
-- lacking a successful official attempt after activation; old completions stay.
create function aeterna_private.rare_guard() returns trigger
language plpgsql security definer set search_path='' as $$
declare k text; prior jsonb:='[]'; enabled timestamptz;
begin
 select activated_at into enabled from aeterna_private.rare_release where singleton;
 if enabled is null or new.owner_id is null then return new;end if;
 if tg_op='UPDATE' and old.owner_id=new.owner_id and old.chronicle_code=new.chronicle_code then prior:=coalesce(old.dados_json->'completedRare','[]');end if;
 for k in select value from jsonb_array_elements_text(coalesce(new.dados_json->'completedRare','[]')) where not prior ? value loop
   if k !~ '^r[1-6]$' or not exists(select 1 from aeterna_private.rare_attempts a where a.owner_id=new.owner_id and a.code=new.chronicle_code and a.mission=right(k,1)::int and a.outcome in ('complete','excellent','triumph') and a.narrative_choice is not null) then
     raise exception 'RARE_PROOF_REQUIRED';
   end if;
 end loop;
 return new;
end $$;
revoke all on function aeterna_private.rare_guard() from public,anon,authenticated;
create trigger rare_proof before insert or update of dados_json on public.chronicles for each row execute function aeterna_private.rare_guard();

-- Preserve all reward branches except the rare amount, which is server-derived.
CREATE OR REPLACE FUNCTION wealth.chronicle_rewards()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'wealth', 'pg_temp'
AS $function$
declare j jsonb:=coalesce(new.dados_json,'{}'); o jsonb; d int; daykey text; k text; n int; p int; cap int; item jsonb; olditem jsonb; active jsonb;
begin
 if new.owner_id is null then return new;end if;
 d:=least(63,coalesce(aeterna_private.life_day(new.chronicle_code,now()),1));
 daykey:=case when coalesce((select legacy_anchor from aeterna_private.chronicle_life where code=new.chronicle_code),false) then d::text else 'civil:'||((now() at time zone 'UTC'-interval '10 hours')::date)::text end||':';
 if tg_op='INSERT' then
   if new.steps=120 then perform earn(new.chronicle_code,'pioneer',12);end if;
   return new;
 end if;
 if old.owner_id is distinct from new.owner_id or new.chronicle_code is distinct from old.chronicle_code then return new;end if;
 o:=coalesce(old.dados_json,'{}');
 if d<=60 then
   if coalesce((j->>'expeditionsTotal')::int,0)=coalesce((o->>'expeditionsTotal')::int,0)+1
     and o#>>'{expeditionActive,id}' is not null and j#>>'{expeditionHistory,0,id}'=o#>>'{expeditionActive,id}' then
     p:=case j#>>'{expeditionHistory,0,outcome}' when 'ceiling' then 50 when 'standard' then 30 else 20 end;
     -- Sabedoria agora reduz fabricação, não concede Áureos.
     if coalesce((j#>>'{p22,echoCount}')::int,0) between 1 and 2 and j#>>'{p22,echoKey}'=j->>'dailyResetKey'
        and (j#>>'{p22,echoKey}' is distinct from o#>>'{p22,echoKey}' or coalesce((j#>>'{p22,echoCount}')::int,0)=coalesce((o#>>'{p22,echoCount}')::int,0)+1) then p:=p+10;end if;
     perform earn(new.chronicle_code,'exp:'||(j->>'expeditionsTotal'),p::numeric/10);
   end if;
   if o#>>'{farmActive,startedAt}' is not null and
     (j#>>'{farmActive,startedAt}' is null or (
       j#>>'{farmActive,startedAt}' is distinct from o#>>'{farmActive,startedAt}'
       and j->>'dailyResetKey'=o->>'dailyResetKey'
       and (j->>'farmSessionsToday')::int=(o->>'farmSessionsToday')::int+1
       and (j->>'farmSessionsToday')::int<=4
       and (j#>>'{farmActive,startedAt}')::bigint >= (o#>>'{farmActive,endsAt}')::bigint
       and (j#>>'{farmActive,startedAt}')::bigint<=extract(epoch from clock_timestamp())*1000+3000
       and (j#>>'{farmActive,endsAt}')::bigint-(j#>>'{farmActive,startedAt}')::bigint=150000
       and (j->>'farmStepsToday')::int=(o->>'farmStepsToday')::int+10))
     and (o#>>'{farmActive,endsAt}')::bigint<=extract(epoch from clock_timestamp())*1000
     and coalesce((o->>'farmSessionsToday')::int,0) between 1 and 4 then
     perform earn(new.chronicle_code,daykey||'farm:'||(o->>'farmSessionsToday'),1);
   end if;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedDaily','[]')) where value ~ '^c[0-2]_(b|s|se|a)[12]$' loop
     if left(k,2)='c'||((((select day from aeterna_private.calendar_at(now()))-1)%2)+1)::text and (not (coalesce(o->'completedDaily','[]') ? k) or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
       if right(k,1)='2' and substring(k from 4 for length(k)-4)=(case new.style when 'Bastião' then 'b' when 'Sombra' then 's' when 'Sentinela' then 'se' else 'a' end) then
         perform earn(new.chronicle_code,daykey||'daily:style',5);
       end if;
     end if;
   end loop;
   for k in select distinct value from jsonb_array_elements_text(coalesce(j->'completedRare','[]')) where value ~ '^r[1-6]$' loop
     n:=right(k,1)::int;
     if d>=(array[10,18,28,40,48,56])[n] and not(coalesce(o->'completedRare','[]') ? k) then perform earn(new.chronicle_code,'rare:'||k,case when (select activated_at from aeterna_private.rare_release where singleton) is null then (array[10,15,20,25,30,35])[n] else coalesce((select reward from aeterna_private.rare_attempts where owner_id=new.owner_id and code=new.chronicle_code and mission=n),0) end);end if;
   end loop;
   if d between 45 and 60 and jsonb_array_length(coalesce(j->'apprentices','[]'))>jsonb_array_length(coalesce(o->'apprentices','[]')) then
     perform earn(new.chronicle_code,'apprentice:'||least(2,jsonb_array_length(j->'apprentices')),1.5);
   end if;
   if j->>'familyBonusToday'='true' and (o->>'familyBonusToday' is distinct from 'true' or j->>'dailyResetKey' is distinct from o->>'dailyResetKey') then
     perform earn(new.chronicle_code,daykey||'family',3);
   end if;
 end if;
 for n in select distinct value::int from jsonb_array_elements_text(coalesce(j->'celebratedBirthdays','[]')) where value ~ '^[0-9]{1,2}$' loop
   if n between 11 and least(new.years,72) and not(coalesce(o->'celebratedBirthdays','[]') @> jsonb_build_array(n)) then perform earn(new.chronicle_code,'birthday:'||n,5);end if;
 end loop;
 if d=63 and j->>'eraBonusClaimed'='true' and o->>'eraBonusClaimed' is distinct from 'true' then perform earn(new.chronicle_code,'era_blessing',50);end if;
 for item in select value from jsonb_array_elements(coalesce(j->'chestItems','[]')) where value->>'type'='steps_100' and value->>'used'='true' loop
   select value into olditem from jsonb_array_elements(coalesce(o->'chestItems','[]')) where value->>'id'=item->>'id' limit 1;
   if olditem is not null and olditem->>'used' is distinct from 'true' then perform earn(new.chronicle_code,'gift:'||(item->>'id'),10);end if;
 end loop;
 if d between 61 and 63 then
   n:=d-60;
   if j->'raptureCompletedDays' @> jsonb_build_array(n) and not(coalesce(o->'raptureCompletedDays','[]') @> jsonb_build_array(n)) and o#>>'{raptureTrial,start}' is not null then
     p:=case j->'raptureResults'->n::text->>'tier' when '2' then 300 when '1' then 200 else 150 end;
     if j->'raptureResults'->n::text->>'vowOK'='false' then p:=150;
     elsif p=300 and o#>>'{raptureTrial,vow}' in ('silence','precision') and j->'raptureResults'->n::text->>'vowOK'='true' then p:=345;end if;
     perform earn(new.chronicle_code,'trial:'||n,p::numeric/10);
   end if;
   active:=o#>'{p21,session}';k:=active->>'k';
   if k in ('fenda','espectro','ancestral','oraculo') and j#>>'{p21,session,k}' is null and j#>>'{p21,key}'=o#>>'{p21,key}' then
     n:=coalesce((o->'p21'->'counts'->>k)::int,0);
     if n between 1 and (case when k in ('fenda','espectro') then 3 else 1 end) then
       p:=least(case k when 'ancestral' then 50 when 'oraculo' then 30 else 60 end,greatest(0,new.steps-old.steps));
       perform earn(new.chronicle_code,d::text||':eternal:'||k||':'||n,p::numeric/10);
     end if;
   end if;
 end if;
 return new;
end$function$;
