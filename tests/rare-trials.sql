-- Run after migration in an isolated transaction; no player records touched.
do $$
declare a aeterna_private.rare_attempts; b aeterna_private.rare_attempts;
 t timestamptz:='2026-01-01 00:00:00+00'; ms bigint:=1767225600000;
 v jsonb; i int;m int;choice int;mirror boolean;pos int; seq int[];
begin
 for m in 1..6 loop
  a.mission:=m;a.game:=aeterna_private.rare_init(m,ms);a.outcome:='active';
  a.turn:=0;a.score:=0;a.reward:=0;a.started_at:=t;a.last_action:=t;a.deadline:=t+interval '120 seconds';
  v:=aeterna_private.rare_view(a,ms);
  if v->'game' is null then raise exception 'No public view %',m;end if;
  if m=6 and ((v->'game' ? 'relic') or (v->'game' ? 'land') or jsonb_array_length(v->'game'->'clues')<>12) then raise exception 'Deduction leaks answers';end if;
  if m=2 and (aeterna_private.rare_view(a,ms+5000)->'game' ? 'reveal') then raise exception 'Memory reveal leaked';end if;
  b:=aeterna_private.rare_step(a,'{"op":"status"}',t+interval '121 seconds',10);
  if b.outcome<>'failed' or b.reward<>0 then raise exception 'Timeout grade %',m;end if;
  b:=aeterna_private.rare_step(a,'{"op":"act","turn":9,"choice":0}',t+interval '1 second',10);
  if b.turn<>0 then raise exception 'Stale turn accepted %',m;end if;
  case m
  when 1 then
   choice:=((a.game->>'target')::int+1)%12;
   a:=aeterna_private.rare_step(a,jsonb_build_object('op','act','choice',choice,'turn',0),t+interval '1 second',10);
   if a.score<>0 or a.deadline<>t+interval '117 seconds' then raise exception 'R1 penalty';end if;
   for i in 1..7 loop
    a:=aeterna_private.rare_step(a,jsonb_build_object('op','act','choice',(a.game->>'target')::int,'turn',a.turn),t+make_interval(secs=>i+1),10);
   end loop;
  when 2 then
   b:=aeterna_private.rare_step(a,jsonb_build_object('op','act','choice',(a.game->'first'->>0)::int,'turn',0),t+interval '1 second',18);
   if b.turn<>0 then raise exception 'Input during reveal accepted';end if;
   for i in 0..11 loop
    choice:=case when i<5 then (a.game->'first'->>i)::int else (a.game->'second'->>(i-5))::int end;
    a:=aeterna_private.rare_step(a,jsonb_build_object('op','act','choice',choice,'turn',a.turn),t+make_interval(secs=>case when i<5 then 5+i else 15+i end),18);
   end loop;
  when 3 then
   for i in 0..8 loop
    a:=aeterna_private.rare_step(a,jsonb_build_object('op','act','choice',(a.game->'target'->>i)::int,'turn',a.turn),t+make_interval(secs=>i+1),28);
   end loop;
  when 4 then
   mirror:=(a.game->>'x')::int=5;
   seq:=case when mirror then array[3,3,3,3,2,2,2,2] else array[1,1,1,1,2,2,2,2] end;
   for i in 1..8 loop
    a:=aeterna_private.rare_step(a,jsonb_build_object('op','act','choice',seq[i],'turn',a.turn),t+make_interval(secs=>i),40);
   end loop;
  when 5 then
   -- Fixed legal intents to exercise defense, counter, special and normal attack.
   a.game:=a.game||'{"intent":0}'::jsonb;
   a:=aeterna_private.rare_step(a,'{"op":"act","choice":1,"turn":0}',t+interval '1 second',48);
   if (a.game->>'hp')::int<>14 or (a.game->>'energy')::int<>5 then raise exception 'Defense wrong';end if;
   a.game:=a.game||'{"intent":2}'::jsonb;
   a:=aeterna_private.rare_step(a,'{"op":"act","choice":2,"turn":1}',t+interval '2 seconds',48);
   a.game:=a.game||'{"intent":0}'::jsonb;
   a:=aeterna_private.rare_step(a,'{"op":"act","choice":3,"turn":2}',t+interval '3 seconds',48);
   a.game:=a.game||'{"intent":1}'::jsonb;
   a:=aeterna_private.rare_step(a,'{"op":"act","choice":0,"turn":3}',t+interval '4 seconds',48);
   a.game:=a.game||'{"intent":2}'::jsonb;
   a:=aeterna_private.rare_step(a,'{"op":"act","choice":2,"turn":4}',t+interval '5 seconds',48);
  when 6 then
   a:=aeterna_private.rare_step(a,jsonb_build_object('op','act','turn',0,'relic',a.game->'relic','land',a.game->'land'),t+interval '1 second',56);
  end case;
  if a.outcome<>'triumph' or a.reward<>(array[10,15,20,25,30,35])[m] then raise exception 'Happy path failed % score % result % game %',m,a.score,a.outcome,a.game;end if;
  b:=aeterna_private.rare_step(a,'{"op":"act","turn":0,"choice":0}',t+interval '110 seconds',56);
  if b.turn<>a.turn or b.reward<>a.reward then raise exception 'Terminal state mutated %',m;end if;
 end loop;
 a.mission:=1;a.score:=4;a:=aeterna_private.rare_grade(a);if a.reward<>6 then raise exception 'Complete reward';end if;
 a.score:=6;a:=aeterna_private.rare_grade(a);if a.reward<>8 then raise exception 'Excellent reward';end if;
end $$;
