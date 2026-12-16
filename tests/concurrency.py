"""Executar apenas após cluster.sql em PostgreSQL isolado e descartável."""
import subprocess, time, os
from concurrent.futures import ThreadPoolExecutor
assert os.getenv('PGHOST','').startswith('/tmp/') and os.getenv('PGDATABASE')=='postgres'
def query(sql,check=True):
    p=subprocess.run(['psql','-XqAt','-v','ON_ERROR_STOP=1','-c',sql],text=True,capture_output=True)
    if check and p.returncode: raise RuntimeError(p.stderr)
    return p.stdout.strip() if not p.returncode else p.stderr
assert query('select count(*) from auth.users')=='3'
def raid(i):
    return query(f"""begin; set role authenticated; set mock.uid='aaaaaaaa-1111-1111-1111-11111111111{i}';
      select realm_raid('AET-AAA{i}','AET-AAA3',false,gen_random_uuid(),
        (select last_seen from chronicles where chronicle_code='AET-AAA{i}'))->>'won';
      select pg_sleep(.35); commit""",False)
with ThreadPoolExecutor(2) as pool: results=list(pool.map(raid,[1,2]))
assert sum('protected' in s for s in results)==1,results
assert query('select count(*) from aeterna_private.conflicts')=='1'
assert query('select sum(steps) from chronicles')=='1500'
print('Disputa de duas conexões OK',flush=True)
query("""update aeterna_private.world set origin=origin-interval '119 days';
  select cron.schedule('aeterna-world','2 seconds','select aeterna_private.roll_world()')""")
for _ in range(25):
    time.sleep(1)
    if query('select count(*) from aeterna_private.era_end')=='2':break
assert query('select count(*) from aeterna_private.finalists')=='3'
assert query('select current_era from aeterna_private.world')=='3'
assert query('select count(*) from chronicles where owner_id is not null')=='0'
query("select cron.unschedule('aeterna-world')")
print('Virada pg_cron sem login e recuperação OK')
