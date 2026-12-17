begin;
-- Substituir exclusivamente o ramo dos Cristais nas duas funções da 018.
do $migration$
declare src text; first_pos int; last_pos int;
begin
 src:=pg_get_functiondef('aeterna_private.legacy_board(integer,integer)'::regprocedure);
 first_pos:=strpos(src,' elsif g=2 then');
 last_pos:=strpos(src,' end if;'||chr(10)||'   -- Mesmo catálogo');
 if first_pos=0 or last_pos<=first_pos then raise exception 'legacy_board incompatível'; end if;
 execute left(src,first_pos-1)||$board$
 elsif g=2 then
   declare
     gems int[]; hints int[]:='{}'; pits int[]; witness int; gem int;
     amount int:=(array[3,5,8,12,18])[l];
   begin
     n:=(array[7,8,9,10,12])[l];
     select array_agg(z) into gems from
       (select z from generate_series(0,n*n-1) z order by random() limit 3+l) s;
     -- Cada cristal tem uma pista com todas as vizinhas sem cristal já abertas.
     foreach gem in array gems loop
       select z into strict witness from generate_series(0,n*n-1) z
         where abs(z%n-gem%n)<=1 and abs(z/n-gem/n)<=1 and z<>all(gems)
         order by random() limit 1;
       hints:=hints||array(select z from generate_series(0,n*n-1) z
         where abs(z%n-witness%n)<=1 and abs(z/n-witness/n)<=1
         and z<>all(gems) and z<>all(hints));
     end loop;
     select array_agg(z order by rnd) into pits from
       (select z,random() rnd from generate_series(0,n*n-1) z
        where z<>all(gems) and z<>all(hints) order by rnd limit amount+1) s;
     return jsonb_build_object('cells',gems,'hints',hints,'pits',pits[1:amount],'spare',pits[amount+1]);
   end;
$board$||substr(src,last_pos);

 src:=pg_get_functiondef('aeterna_private.legacy_win(integer,integer,jsonb,jsonb,integer)'::regprocedure);
 first_pos:=strpos(src,' elsif g=2 then');
 last_pos:=strpos(src,' end if;'||chr(10)||' select array_agg(value::int order by ord)');
 if first_pos=0 or last_pos<=first_pos then raise exception 'legacy_win incompatível';end if;
 execute left(src,first_pos-1)||$win$
 elsif g=2 then
   if jsonb_array_length(m)>18+2*l or not(b?'pits') then return false;end if;
   for v in select value from jsonb_array_elements(m) loop
     if jsonb_typeof(v)<>'number' or v::text !~ '^[0-9]{1,3}$' then return false;end if;
     x:=v::text::int;
     if x=any(seen) or x>=(array[49,64,81,100,144])[l] or hits=3+l then return false;end if;
     if cardinality(seen)=0 then
       if b->'pits' @> jsonb_build_array(x) then
         b:=jsonb_set(b,'{pits}',(b->'pits')||jsonb_build_array(b->'spare'));
       end if;
     else
       if b->'hints' @> jsonb_build_array(x) then return false;end if;
       if b->'pits' @> jsonb_build_array(x) then
         miss:=miss+1;
         if miss>=2 then return false;end if;
       end if;
     end if;
     if b->'cells' @> jsonb_build_array(x) then hits:=hits+1;end if;
     seen:=array_append(seen,x);
   end loop;
   return hits=3+l;
$win$||substr(src,last_pos);
end $migration$;
update aeterna_private.vigil set minimum=4,maximum=4,revision=revision+1;
notify pgrst,'reload schema';
commit;
