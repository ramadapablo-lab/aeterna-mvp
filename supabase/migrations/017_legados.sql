begin;
-- Uma linha por jogo e conta, reutilizada entre dias e Eras. O Pulso
-- serializa sua linha inteira para o cliente, por isso fica separado.
create table aeterna_private.legacies(
 owner_id uuid references auth.users(id) on delete cascade,
 game int check(game between 1 and 3), era int not null, code text not null,
 cycle date not null, wins int not null default 0 check(wins between 0 and 10),
 paid int not null default 0, level int check(level between 1 and 5),
 token uuid, started timestamptz, deadline timestamptz, available timestamptz,
 board jsonb, primary key(owner_id,game)
);
alter table aeterna_private.legacies enable row level security;
revoke all on aeterna_private.legacies from public,anon,authenticated;

-- Máscara N=1, L=2, S=4, O=8. Cada pai reduz a distância até a fonte.
create function aeterna_private.legacy_board(g int,l int) returns jsonb
language plpgsql set search_path='' as $$
declare n int:=4+l; a int[]; targets int[]; i int; p int; k int; r int;
begin
 if g=1 then
   select array_agg(x order by random()) into a from generate_series(0,59) x;
   return jsonb_build_object('cells',a);
 elsif g=2 then
   n:=(array[7,8,9,10,12])[l];
   select array_agg(x) into a from (select x from generate_series(0,n*n-1) x order by random() limit (3+l+greatest(0,l-2))) s;
   return jsonb_build_object('cells',a);
 end if;
   a:=array_fill(0,array[n*n]);
   for i in 2..n*n loop
     if i<=n or ((i-1)%n<>0 and random()<0.5) then
       p:=i-1; a[i]:=8; a[p]:=a[p]|2;
     else
       p:=i-n; a[i]:=1; a[p]:=a[p]|4;
     end if;
   end loop;
   select array_agg(x*n) into targets from (select x from generate_series(2,n) x order by random()
     limit (array[1,2,2,3,3])[l]) s;
   for i in 2..n*n loop
     r:=floor(random()*4)::int;
     a[i]:=((a[i]<<r)|(a[i]>>(4-r)))&15;
   end loop;
   -- A fonte tem uma ou duas saídas. Fechar ambas inicialmente.
   foreach i in array array[2,n+1] loop
     for k in 1..3 loop
       exit when (a[i] & (case when i=2 then 8 else 1 end))=0;
       a[i]:=((a[i]<<1)|(a[i]>>3))&15;
     end loop;
   end loop;
 return jsonb_build_object('tiles',a,'targets',targets);
end $$;

create function aeterna_private.legacy_win(g int,l int,b jsonb,m jsonb,elapsed int)
returns boolean language plpgsql immutable set search_path='' as $$
declare
 i int:=0; x int; v jsonb; hits int:=0; miss int:=0; t int; prev int:=0;
 n int:=l+4; a int[]; seen int[]:='{}'; q int[]:='{1}'; j int; d int; r int;
begin
 if jsonb_typeof(m) is distinct from 'array' or jsonb_array_length(m) not between 1 and 400 then return false; end if;
 if g=1 then
   for v in select value from jsonb_array_elements(m) loop
     if jsonb_typeof(v)<>'array' or jsonb_array_length(v)<>2 or (v->>0) is null or (v->>1) is null then return false;end if;
     x:=(v->>0)::int; t:=(v->>1)::int;
     if t-prev<60 or t>elapsed+100 or t-prev>1700-200*l+100 then return false;end if;
     if x=(b->'cells'->>i)::int and t-prev<=1700-200*l then hits:=hits+1;
     else miss:=miss+1;end if;
     prev:=t; i:=i+1;
   end loop;
   return hits=20+5*l and miss<=(array[5,4,3,3,2])[l];
 elsif g=2 then
   if jsonb_array_length(m)>18+2*l then return false;end if;
   for v in select value from jsonb_array_elements(m) loop
     x:=v::text::int;
     if x=any(seen) or x<0 or x>=(array[49,64,81,100,144])[l] then return false; end if;
     seen:=array_append(seen,x);
   end loop;
   for i in 0..2+l loop
     if not ((b->'cells'->>i)::int=any(seen)) then return false;end if;
   end loop;
   return true;
 end if;
 select array_agg(value::int order by ord) into a from jsonb_array_elements_text(b->'tiles') with ordinality t(value,ord);
 for v in select value from jsonb_array_elements(m) loop
   x:=v::text::int;
   if x<2 or x>n*n then return false;end if;
   a[x]:=((a[x]<<1)|(a[x]>>3))&15;
 end loop;
 -- Aceitar inclusive caminhos alternativos que conectem todos os destinos.
 while i<cardinality(q) loop
   i:=i+1; x:=q[i];
   for d in 0..3 loop
     j:=x+(array[-n,1,n,-1])[d+1];
     if j between 1 and n*n and not(j=any(q))
       and not (d=1 and x%n=0 or d=3 and x%n=1)
       and (a[x]&(1<<d))<>0 and (a[j]&(1<<((d+2)%4)))<>0 then q:=array_append(q,j);end if;
   end loop;
 end loop;
 return to_jsonb(q) @> (b->'targets');
end $$;

-- Registrar o patamar já conquistado sem regravar as crônicas.
alter table aeterna_private.legacies add column floor_level int not null default 0;
insert into aeterna_private.legacies(owner_id,game,era,code,cycle,floor_level)
 select c.owner_id,1,w.current_era,c.chronicle_code,(now() at time zone 'UTC'-interval '10 hours')::date,
        greatest(1,c.years+c.steps/800)
 from public.chronicles c cross join aeterna_private.world w where c.owner_id is not null;

create function aeterna_private.activity_state(u uuid,e int,t timestamptz) returns jsonb
language sql stable set search_path='' as $$
 with games as (
   select game,case when cycle=(t at time zone 'UTC'-interval '10 hours')::date then wins else 0 end wins,
          case when cycle=(t at time zone 'UTC'-interval '10 hours')::date then paid else 0 end paid,
          case when token is null then available else deadline+interval '150 seconds' end ready,
          case when token is not null then deadline end deadline,level
   from aeterna_private.legacies where owner_id=u and era=e
 )
 select jsonb_build_object('games',(select jsonb_object_agg(game,to_jsonb(g)) from games g),
    'paid',coalesce((select sum(paid) from games),0),
    'pulse',(select jsonb_build_object('ready',case when token is null then available else deadline+interval '150 seconds' end,
       'deadline',case when token is not null then deadline end)
       from aeterna_private.pulses where owner_id=u and era=e))
$$;

create function public.legacy_play(request jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); act text:=request->>'action'; g int:=(request->>'game')::int;
 l int:=(request->>'level')::int; ts timestamptz; today date; cal record;
 c public.chronicles; p aeterna_private.legacies; amount int:=0; prize int; paid_today int;
 won boolean:=false; result jsonb:='{}';
begin
 if act is null or act not in ('start','finish') or g is null or g not between 1 and 3
   or u is null or octet_length(request::text)>10000 then raise exception 'invalid request';end if;
 perform aeterna_private.gate(act);
 perform 1 from aeterna_private.world for share;
 -- Serializa também vitórias simultâneas em jogos diferentes e créditos do Pulso.
 select * into strict c from public.chronicles where owner_id=u for update;
 ts:=clock_timestamp();today:=(ts at time zone 'UTC'-interval '10 hours')::date;
 select * into cal from aeterna_private.calendar_at(ts);
 if c.chronicle_code is distinct from request->>'code' or cal.era is distinct from (request->>'era')::int
    or cal.era<>(select current_era from aeterna_private.world)
    or c.last_seen is distinct from (request->>'expected')::timestamptz then
   raise sqlstate 'PT409' using message='STALE_STATE';
 end if;
 insert into aeterna_private.legacies(owner_id,game,era,code,cycle) values(u,g,cal.era,c.chronicle_code,today)
   on conflict do nothing;
 select * into strict p from aeterna_private.legacies where owner_id=u and game=g for update;
 if p.era<>cal.era or p.code<>c.chronicle_code then
   p.era:=cal.era;p.code:=c.chronicle_code;p.floor_level:=0;p.token:=null;p.available:=null;p.wins:=0;p.paid:=0;
 end if;
 if p.cycle<>today then p.cycle:=today;p.wins:=0;p.paid:=0;end if;
 select coalesce(sum(paid),0) into paid_today from aeterna_private.legacies
   where owner_id=u and cycle=today and era=cal.era;
 if act='start' then
   if l is null or l not between 1 and 5 or cal.day>=60 or p.wins>=10
     or paid_today+(array[5,8,12,16,20])[l]>200 or ts<p.available
     or (p.token is not null and ts<p.deadline+interval '150 seconds') then raise exception 'unavailable';end if;
   if exists(select from aeterna_private.legacies where owner_id=u and era=cal.era and token is not null and deadline>ts)
      then raise exception 'in progress';end if;
   p.level:=l;p.token:=gen_random_uuid();p.started:=ts;
   p.deadline:=ts+make_interval(secs=>(case when g=1 then 50 else 65 end)-5*l);
   p.board:=aeterna_private.legacy_board(g,l);
   result:=jsonb_build_object('board',p.board,'token',p.token,'deadline',p.deadline);
 else
   if p.token is null or p.token is distinct from (request->>'token')::uuid then
     raise sqlstate 'PT409' using message='CLOSED';
   end if;
   prize:=(array[5,8,12,16,20])[p.level];
   if ts<p.deadline and cal.day<60 and p.wins<10 and paid_today+prize<=200 then
     won:=aeterna_private.legacy_win(g,p.level,p.board,request->'moves',floor(extract(epoch from ts-p.started)*1000)::int);
   end if;
   if won then
     amount:=prize;p.wins:=p.wins+1;p.paid:=p.paid+amount;
     p.available:=ts+make_interval(mins=>case when g=1 then 3 else 5 end);
     update public.chronicles set steps=steps+amount,last_seen=ts,
       dados_json=jsonb_set(dados_json,'{steps}',to_jsonb(steps+amount)) where owner_id=u returning * into c;
   else p.available:=least(ts,p.deadline)+interval '150 seconds';end if;
   p.token:=null;p.board:=null;
 end if;
 update aeterna_private.legacies set era=p.era,code=p.code,cycle=p.cycle,wins=p.wins,paid=p.paid,
  level=p.level,started=p.started,deadline=p.deadline,available=p.available,board=p.board,token=p.token,
  floor_level=p.floor_level where owner_id=u and game=g;
 return result||jsonb_build_object('amount',amount,'last_seen',c.last_seen,
   'activities',aeterna_private.activity_state(u,cal.era,ts));
end $$;
revoke all on function aeterna_private.activity_state(uuid,int,timestamptz),
 aeterna_private.legacy_board(int,int),aeterna_private.legacy_win(int,int,jsonb,jsonb,int),
 public.legacy_play(jsonb) from public,anon,authenticated;
grant execute on function public.legacy_play(jsonb) to authenticated;

create or replace function public.world_clock() returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if public.pin_ready() is not true then raise insufficient_privilege; end if;
 perform aeterna_private.roll_world();
 return (select jsonb_build_object('era',era,'day',day,'ms',floor(extract(epoch from now())*1000),
   'activities',aeterna_private.activity_state(auth.uid(),era,now()),
   'levels',(select jsonb_object_agg(code,floor_level) from aeterna_private.legacies
              where game=1 and floor_level>1 and legacies.era=cal.era),
   'vigil',to_jsonb(v)-'singleton') from aeterna_private.calendar_at(now()) cal cross join aeterna_private.vigil v);
end $$;

-- Preservar os controles de acesso e as demais validações existentes.
do $migration$
declare src text;
begin
 src:=pg_get_functiondef('public.pulse(jsonb)'::regprocedure);
 if position('aeterna_private.gate' in src)=0 or position('2 hours' in src)=0 then raise exception 'Revisar pulse';end if;
 execute replace(replace(src,'interval ''1 minute''','interval ''150 seconds'''),
    'interval ''2 hours''','make_interval(mins=>3+2*lvl)');
 src:=pg_get_functiondef('public.save_world(jsonb,timestamptz,integer)'::regprocedure);
 if position('aeterna_private.gate' in src)=0 or position('600000-30000*least(6' in src)=0
   or position('next_due:=coalesce' in src)=0 then raise exception 'Revisar save_world';end if;
 src:=replace(src,'600000-30000*least(6','300000-30000*least(5');
 src:=replace(src,$q$snapshot->>'part1Version' is distinct from '4'$q$,$q$snapshot->>'part1Version' is distinct from '5'$q$);
 execute replace(src,'next_due:=coalesce',$q$
  if due>0 and j->>'part1Version'='4' then
    due:=due-(case when aeterna_private.rune_bonus(j,'Vitalidade')>=6 then 270000 else 300000 end);
  end if;
  next_due:=coalesce$q$);
 src:=pg_get_functiondef('aeterna_private.qualified(jsonb)'::regprocedure);
 if position('19500' in src)=0 then raise exception 'Revisar qualified';end if;
 execute replace(src,'19500','30000');
 src:=pg_get_functiondef('public.asc_scan()'::regprocedure);
 src:=replace(src,$q$j->>'part1Version'='4'$q$,$q$j->>'part1Version' in ('4','5')$q$);
 execute replace(src,'max_steps:=24+', $q$max_steps:=24+
   coalesce((select sum(paid) from aeterna_private.legacies where code=r.chronicle_code and cycle=r.cycle),0)+$q$);
end $migration$;
update aeterna_private.pulses set available=available-interval '2 hours'+make_interval(mins=>3+2*difficulty)
 where token is null and outcome='won' and available>now();
update aeterna_private.pulses set available=available+interval '90 seconds'
 where token is null and outcome in ('lost','expired') and available>now();
update aeterna_private.vigil set minimum=2,maximum=2,revision=revision+1;
notify pgrst,'reload schema';
commit;
