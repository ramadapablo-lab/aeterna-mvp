-- Fechamento da Loja: mantém contratos de pedidos existentes e protege materiais.
create table aeterna_private.release10_store_recovery (name text primary key,definition text not null);
alter table aeterna_private.release10_store_recovery enable row level security;
revoke all on aeterna_private.release10_store_recovery from public,anon,authenticated,service_role;
insert into aeterna_private.release10_store_recovery values
 ('riches',pg_get_functiondef('public.riches(jsonb)'::regprocedure)),('mp_aureos_create',pg_get_functiondef('public.mp_aureos_create(uuid,text)'::regprocedure));
do $update$
declare d text; old_pack_text text := $existing$jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5,'bonus',0),jsonb_build_object('name','Algibeira de Áureos','gold',500,'brl',10,'bonus',0),jsonb_build_object('name','Baú de Áureos','gold',1050,'brl',20,'bonus',5),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',50,'bonus',10),jsonb_build_object('name','Tesouro de Amaravati','gold',5750,'brl',100,'bonus',15),jsonb_build_object('name','Tesouro Ancestral','gold',12000,'brl',200,'bonus',20))$existing$;
 new_pack_text text := $new$jsonb_build_array(jsonb_build_object('name','Bolsa de Áureos','gold',250,'brl',5,'bonus',0),jsonb_build_object('name','Algibeira de Áureos','gold',500,'brl',10,'bonus',0),jsonb_build_object('name','Baú de Áureos','gold',1050,'brl',20,'bonus',5),jsonb_build_object('name','Cofre de Áureos','gold',1575,'brl',30,'bonus',5),jsonb_build_object('name','Tesouro de Aeterna','gold',2750,'brl',50,'bonus',10),jsonb_build_object('name','Tesouro de Amaravati','gold',5750,'brl',100,'bonus',15))$new$;
begin
 select definition into strict d from aeterna_private.release10_store_recovery where name='riches';
 if strpos(d,old_pack_text)=0 or strpos(d,$guard$kind in ('material','decor','aspect','use')$guard$)=0 then raise exception 'Definição da Loja divergente';end if;
 d:=replace(d,old_pack_text,new_pack_text);
 d:=replace(d,$guard$kind in ('material','decor','aspect','use')$guard$,$guard$kind in ('decor','aspect','use')$guard$);
 execute d;
 select definition into strict d from aeterna_private.release10_store_recovery where name='mp_aureos_create';
 if strpos(d,$old$('1050',1050,2000),('2750',2750,5000)$old$)=0 then raise exception 'Catálogo do pagamento divergente';end if;
 d:=replace(d,$old$('1050',1050,2000),('2750',2750,5000)$old$,$new$('1050',1050,2000),('1575',1575,3000),('2750',2750,5000)$new$);
 execute d;
end $update$;
revoke all on function public.mp_aureos_create(uuid,text) from public,anon,authenticated;
grant execute on function public.mp_aureos_create(uuid,text) to service_role;

