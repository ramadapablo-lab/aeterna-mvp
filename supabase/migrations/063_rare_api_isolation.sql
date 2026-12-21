-- Isolate elevated implementation in a dedicated, non-exposed schema.
-- The public RPC is now SECURITY INVOKER; only authenticated callers can invoke it.
create schema aeterna_rare_api;
revoke all on schema aeterna_rare_api from public,anon,authenticated;
grant usage on schema aeterna_rare_api to authenticated;
alter function public.rare_trial(jsonb) set schema aeterna_rare_api;
revoke all on function aeterna_rare_api.rare_trial(jsonb) from public,anon,authenticated;
grant execute on function aeterna_rare_api.rare_trial(jsonb) to authenticated;
create function public.rare_trial(req jsonb) returns jsonb
language sql security invoker set search_path='' as $$
 select aeterna_rare_api.rare_trial(req);
$$;
revoke all on function public.rare_trial(jsonb) from public,anon,authenticated;
grant execute on function public.rare_trial(jsonb) to authenticated;
