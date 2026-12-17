begin;
create or replace function aeterna_private.legacy_board(g int,l int) returns jsonb
language plpgsql set search_path='' as $$
declare layout jsonb; n int:=4+l; a int[]; targets int[]; i int; p int; k int; r int;
begin
 if g=1 then
   select array_agg(x order by random()) into a from generate_series(0,59) x;
   return jsonb_build_object('cells',a);
 elsif g=2 then
   n:=(array[7,8,9,10,12])[l];
   select array_agg(x) into a from (select x from generate_series(0,n*n-1) x order by random() limit (3+l+greatest(0,l-2))) s;
   return jsonb_build_object('cells',a);
 end if;
   -- Mesmo catálogo do treino. Índices de destino começam em zero.
   layout:=($boards$[[["6777155173571515333131351",[24]],
    ["6755153771735735511113551",[24]],
    ["6755153773735515153131351",[24]],
    ["6777151531713537571531311",[24]],
    ["6757353115757157331113551",[24]],
    ["6757157331557715153331311",[24]],
    ["6575373331533737155131131",[24]],
    ["6557177333557115175131351",[24]],
    ["6557175371735335533113131",[24]],
    ["6557175333737155133135131",[24]],
    ["6575173353577355511513511",[24]],
    ["6755353711733515755313511",[24]]],[["657571737173557355515151717333311311",[29,23]],
    ["675573537111737573517151733171135131",[23,29]],
    ["655751771371575133577531557173113111",[11,29]],
    ["657553733511575753571315537711311351",[11,23]],
    ["657771711571753531715373713311351351",[35,11]],
    ["657553717711731353577515553735131111",[17,35]],
    ["657571733331531771771531571771131131",[29,11]],
    ["655551757753715711715353737711111351",[11,29]],
    ["677751515351733573535115757715311311",[29,11]],
    ["657571713131777571517131717571313131",[11,29]],
    ["655751773771515131717551717553313511",[35,29]],
    ["675753533715731711533351717551313551",[35,29]]],[["6557751751177177531335337511715755171135733555111",[13,48]],
    ["6575751737135355755155137735751111175555513555551",[48,34]],
    ["6577773731115553573157511711775375353117153551311",[13,41]],
    ["6777753551173553531557737111511375177717731131111",[48,41]],
    ["6575773737151151713717375373557155555315111351351",[48,41]],
    ["6755773537311571137117553373771711553175153513511",[34,20]],
    ["6777753511533175173337731715553333557171551313111",[48,41]],
    ["6557573751315175751337177735715511571535353135111",[48,41]],
    ["6755571535537375735117151351733755353337313131131",[13,41]],
    ["6775573517511173375715733371557157351731153113511",[48,27]],
    ["6575773733151157537535735711555537155571731113111",[34,20]],
    ["6575573717511173775735553311513177177531331313511",[34,20]]],[["6557577377131151537771337351771151311753777717355113355135511131",[55,23,39]],
    ["6557557377377111555577715515117357177151573533735557111111135551",[23,47,55]],
    ["6557577375333551713111717777713351117535757333557153151531351311",[47,31,15]],
    ["6557555175177573753533557157351173551353551355315777717111113131",[15,39,23]],
    ["6577575371133711757113737177715573157151571171735373315131135131",[39,63,31]],
    ["6577757373553351511711717537717171157333771117355757351113111351",[31,23,47]],
    ["6777555355577715511117117777335355517715557157155131531535513511",[39,47,15]],
    ["6755757157513173537753557113355175511131775575735751315513555111",[15,63,39]],
    ["6775577151373133751175157553373177173573573151115171755331313511",[15,39,63]],
    ["6777575355133715575357355731115155755131513577717773157111131131",[23,31,63]],
    ["6557557375375151715771717151733173331753573717115113375135511351",[15,23,47]],
    ["6555777177511171575551715777533355533735513155157573571131111351",[15,23,55]]],[["657555551737775753551531715571753711573715353551333531575175171577375331111131351",[26,71,80]],
    ["655757771753711533711351335757777115735117735553535515575315315571317715135511311",[17,71,80]],
    ["655777751773551351511137573777713311511773771771555533573115315517513711313551351",[62,35,80]],
    ["657757571711713173771757351573735131511553573753135151713575333755331335351355111",[71,80,62]],
    ["655757553753713511711357553755533511757335771731771133571175531575137331135511351",[35,26,17]],
    ["657577551717113553717755735715753115711333735777373155511153355755171155355135111",[80,17,26]],
    ["677575751557131773513553555757711155731777155573153115517137731713531533355131311",[26,80,35]],
    ["677775773555571111511177553755117731757535533717155731717151531713371771351131131",[44,80,53]],
    ["677555551517777551735517753555311711517553753733515735535535155777313315111351311",[17,44,71]],
    ["655755773773753555511315555755515555755711551771351133575575735537171155313135111",[53,71,80]],
    ["677555553517575731733333133533317511713517753757715715711331735775131551135551131",[44,17,62]],
    ["655775573773575151515137173713537155755117351777711171511357131777537571113113131",[80,35,62]]]]$boards$::jsonb)->(l-1)->floor(random()*12)::int;
   select array_agg(substr(layout->>0,i0,1)::int order by i0) into a from generate_series(1,n*n) i0;
   select array_agg(v::int) into targets from jsonb_array_elements_text(layout->1) e(v);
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
 return jsonb_build_object('base',0,'tiles',a,'targets',targets);
end $$;

create or replace function aeterna_private.legacy_win(g int,l int,b jsonb,m jsonb,elapsed int)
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
 -- Fila SQL de 1 a n². Tabuleiros anteriores à 018 usam destinos de base 1.
 if b->>'base'='0' then
   return (select count(distinct e.v::int)=(array[1,2,2,3,3])[l] and bool_and(e.v::int+1=any(q))
           from jsonb_array_elements_text(b->'targets') e(v));
 end if;
 return to_jsonb(q) @> (b->'targets');
end $$;

do $upgrade$
declare src text:=pg_get_functiondef('public.legacy_play(jsonb)'::regprocedure);
begin
 if position('(case when g=1 then 50 else 65 end)-5*l' in src)=0 then raise exception 'legacy_play incompatível'; end if;
 execute replace(src,'(case when g=1 then 50 else 65 end)-5*l',
  'case when g=3 then 135-15*l else (case when g=1 then 50 else 65 end)-5*l end');
end $upgrade$;
update aeterna_private.vigil set minimum=3,maximum=3,revision=revision+1;
notify pgrst,'reload schema';
commit;
