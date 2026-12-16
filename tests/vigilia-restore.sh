#!/usr/bin/env bash
# Laboratório local do pacote. Nunca usar credenciais, roles ou endpoints hospedados.
set -euo pipefail
umask 077
[[ $PGHOST == /tmp/vig.* && $PGDATABASE == postgres && $PGPORT == 55440 ]]
[[ -z ${PGSERVICE:-} && -z ${PGHOSTADDR:-} ]]
sql(){ psql -XqAt -v ON_ERROR_STOP=1 -c "$1"; }
[[ -z $(sql 'show listen_addresses') && $(sql 'show cron.launch_active_jobs') == off ]]
[[ $(sql 'select mode from aeterna_private.vigil') == maintenance ]]
src=$PGHOST
tmp=$(mktemp -d /tmp/vig.XXXXXX)
echo "Laboratório $tmp"
export GNUPGHOME="$tmp/keys"
mkdir -m700 "$GNUPGHOME"
# Chave efêmera exclusiva de ensaio. Em operação, usar destinatário externo ao host.
openssl rand -hex 32 > "$tmp/key"
cipher(){ gpg --quiet --batch --pinentry-mode loopback --passphrase-file "$tmp/key" "$@"; }
pg_dump -Fc | cipher --symmetric --cipher-algo AES256 > "$tmp/lab.gpg"
sha256sum "$tmp/lab.gpg" > "$tmp/check"
sha256sum -c "$tmp/check"
export PGHOST=$tmp
initdb -D "$tmp/cluster" -A trust >/dev/null
cat >> "$tmp/cluster/postgresql.conf" <<EOF
unix_socket_directories='$tmp'
listen_addresses=''
port=55440
shared_preload_libraries='pg_cron'
cron.database_name='postgres'
cron.launch_active_jobs=off
cron.use_background_workers=on
EOF
pg_ctl -D "$tmp/cluster" -l "$tmp/log" start
trap 'pg_ctl -D "$tmp/cluster" stop -m fast' EXIT
sql 'create role postgres;create role anon;create role authenticated;create role service_role bypassrls'
cipher --decrypt "$tmp/lab.gpg" | pg_restore --exit-on-error --single-transaction -d postgres
manifest(){
  # A definição lógica inclui funções, gatilhos, ACL, RLS e políticas.
  pg_dump -s | sed -E '/^\\(un)?restrict /d' | sha256sum
  sql "select format('select %L,count(*),md5(coalesce(string_agg(to_jsonb(t)::text,'''' order by to_jsonb(t)::text),'''')) from %I.%I t;',schemaname||'.'||tablename,schemaname,tablename)
    from pg_tables where schemaname not in ('pg_catalog','information_schema') order by 1" |
    psql -XqAt -v ON_ERROR_STOP=1
  sql "select schemaname,sequencename,last_value from pg_sequences order by 1,2"
  sql "select rolname,rolsuper,rolcanlogin,rolbypassrls from pg_roles order by 1"
  sql "select extname,extversion from pg_extension order by 1"
}
PGHOST=$src manifest > "$tmp/before"
manifest > "$tmp/after"
diff -u "$tmp/before" "$tmp/after"
grep -E '^(auth.users|auth.sessions|public.chronicles|cron.job|aeterna_private.autonomous_agents)\|' "$tmp/after" | cut -d'|' -f1,2
sql "select count(*) from aeterna_private.agent_profiles(); select aeterna_private.agent_tick();select * from aeterna_private.calendar_at(now())"
# Ensaio de rollback transacional, sem alterar origem nem excluir histórico.
sql "begin;update aeterna_private.vigil set mode='live';update aeterna_private.autonomous_settings set enabled=true;select aeterna_private.agent_tick(now()+interval '30 minutes');rollback"
manifest > "$tmp/reverted"
cmp "$tmp/after" "$tmp/reverted"
echo 'Restauração e reversão conferidas'
