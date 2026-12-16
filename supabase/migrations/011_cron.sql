begin;
-- pg_cron já instalado no projeto. Repetição também recupera viradas perdidas.
select cron.schedule('aeterna-world','*/5 * * * *','select aeterna_private.roll_world()');
commit;
