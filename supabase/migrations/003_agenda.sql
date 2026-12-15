-- Exige pg_cron habilitado. Preserva os jobs do scanner de alianças.
select cron.schedule('aeterna-sentinela-gratuito','*/5 * * * *','select public.asc_scan()');
