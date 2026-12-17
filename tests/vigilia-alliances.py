"""Somente clone descartável na 015, com o módulo legado e cron inativo."""
import os
import subprocess
import time
from pathlib import Path

host = os.environ.get('PGHOST', '')
if not host.startswith('/tmp/alliances.') or os.getenv('PGDATABASE') != 'postgres' or os.getenv('PGHOSTADDR') or os.getenv('PGSERVICE'):
    raise SystemExit('Use um socket local de laboratório /tmp/alliances.*')
cmd = ['psql','-XqAt','-v','ON_ERROR_STOP=1','-h',host,'-d','postgres']

def sql(query):
    return subprocess.run(cmd,input=query,text=True,stdout=subprocess.PIPE,check=True,timeout=12).stdout.strip()

assert sql("show listen_addresses; show cron.launch_active_jobs") == 'off'
assert sql("select enabled from aeterna_private.autonomous_settings") == 'f'
assert sql("select to_regclass('aeterna_private.vigil') is null") == 't'
scan = 'select aeterna_internal.scan_alliances();'
meta = """select to_jsonb(p)-'prosrc' from pg_proc p
          where oid='aeterna_internal.scan_alliances()'::regprocedure"""
jobs = "select jobname,schedule,active,command from cron.job where jobname in ('aeterna-sentinela-alliances','aeterna-sentinela-gratuito','aeterna-world') order by jobname"
expected = ['aeterna-sentinela-alliances|*/5 * * * *|t|'+scan,
            'aeterna-sentinela-gratuito|*/5 * * * *|t|select public.asc_scan()',
            'aeterna-world|*/5 * * * *|t|select aeterna_private.roll_world()']
assert sql(jobs).splitlines() == expected
before = sql(meta)
definition = "select pg_get_functiondef('aeterna_internal.scan_alliances()'::regprocedure)"
original = sql(definition)
migration = Path('supabase/migrations/016_vigilia.sql').read_text().strip()
assert migration.endswith('commit;')
sql(migration[:-7]+'rollback;')
assert sql(definition)==original and sql(meta)==before
assert sql("select to_regclass('aeterna_private.vigil') is null")=='t'
print('Rollback da 016 e definição original OK')
sql(migration)
assert sql(meta)==before and sql(jobs).splitlines()==expected
assert sql("select mode from aeterna_private.vigil")=='maintenance'
mode = "update aeterna_private.vigil set mode="
alerts = "select subject,details->>'members' from aeterna_security_alerts where kind='alliance_capacity' and subject like 'LAB-%' order by subject"
def members(code,n):
    sql(f"insert into alliance_members select gen_random_uuid(), 'LAB-{code}' from generate_series(1,{n})")
members('A',4)
members('B',5)
commands=';'.join(row.split('|')[-1] for row in expected)
audit = """select md5(string_agg(to_jsonb(a)::text,'' order by id)) from aeterna_security_alerts a;
           select to_jsonb(w) from aeterna_private.world w;
           select md5(string_agg(to_jsonb(c)::text,'' order by chronicle_code)) from chronicles c"""
baseline=sql(audit)
sql(commands)
assert sql(audit)==baseline
assert not sql(alerts)
sql(mode+"'live';"+commands)
assert sql(alerts)=='LAB-B|5'
members('A',1)
sql(mode+"'prepare';"+commands)
assert sql(alerts)=='LAB-A|5\nLAB-B|5'
print('Três comandos, metadados, manutenção inicial, limite e preparação OK')

# Manter a transação aberta após a função retornar. Confirmar bloqueio real
# pelo PID antes de liberar, sem depender de uma duração arbitrária.
def contend(first,second,end):
    with subprocess.Popen(cmd,stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True) as holder:
        holder.stdin.write("begin;"+first+"select pg_backend_pid();\n")
        holder.stdin.flush()
        pid=next(int(line) for line in holder.stdout if line.strip())
        with subprocess.Popen(cmd,stdin=subprocess.PIPE,text=True) as waiter:
            waiter.stdin.write("set lock_timeout='8s';"+second+"\n")
            waiter.stdin.close()
            try:
                for _ in range(40):
                    if sql(f"select exists(select from pg_stat_activity where {pid}=any(pg_blocking_pids(pid)))")=='t':
                        break
                    time.sleep(.05)
                else:
                    raise AssertionError('A operação concorrente não aguardou a barreira')
            finally:
                holder.stdin.write(end+';\n')
                holder.stdin.close()
            assert holder.wait(5)==waiter.wait(10)==0

close=mode+"'maintenance';"
members('B',1)
contend(scan,close,'commit')
assert sql(alerts)=='LAB-A|5\nLAB-B|6'
members('B',1)
members('C',5)
digest="select md5(string_agg(to_jsonb(a)::text,'' order by id)) from aeterna_security_alerts a"
frozen=sql(digest)
sql(scan)
assert sql(digest)==frozen
sql(mode+"'live'")
contend(close,scan,'commit')
assert sql(digest)==frozen
sql(mode+"'live'")
contend(close,scan,'rollback')
assert sql(alerts)=='LAB-A|5\nLAB-B|7\nLAB-C|5'
sql(close+scan)
sql(mode+"'live';"+commands)
assert sql(alerts)=='LAB-A|5\nLAB-B|7\nLAB-C|5'
assert sql(meta)==before and sql(jobs).splitlines()==expected
assert sql("select enabled from aeterna_private.autonomous_settings")=='f'
print('Drenagem, concorrência inversa, INSERT/UPDATE, rollback e reabertura OK')
