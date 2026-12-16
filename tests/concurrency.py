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
# Progressão em duas conexões, no cluster descartável.
import json
def pulse(action,**kw):
    req=json.dumps(dict(code='AET-AAA1',era=1,action=action,**kw))
    return query(f"""set role authenticated; set mock.uid='aaaaaaaa-1111-1111-1111-111111111111';
      select pulse('{req}'::jsonb)""",False)
def reset_timer():
    query("update aeterna_private.pulses set available=now()-interval '1 second'")
assert 'ERROR' in pulse('start',region=3,level=1)
assert 'ERROR' in pulse('start',region=1,level=6)
a=json.loads(pulse('start',region=2,level=1))
assert 'ERROR' in pulse('start',region=1,level=1)
assert json.loads(pulse('finish',token=a['token'],expected=a['last_seen'],answer=[],amount=999))['amount']==0
reset_timer()
a=json.loads(pulse('start',region=2,level=1))
query("update aeterna_private.pulses set deadline=now()-interval '1 second'")
assert 'ERROR' in pulse('finish',token=a['token'],expected=a['last_seen'],answer=[])
assert json.loads(pulse('status'))['outcome']=='expired'
for level,count in enumerate([3,5,5,7,1],1):
    for i in range(count):
        reset_timer()
        assert 'ERROR' in pulse('start',region=1,level=level+1)
        a=json.loads(pulse('start',region=1,level=level))
        assert len(a['pieces'])==[6,10,15,21,30][level-1]
        assert len(a['clues'])==[2,3,4,5,7][level-1]
        def answer(_):
            return pulse('finish',token=a['token'],expected=a['last_seen'],
                answer=[1+(v-1+a['shift'])%len(a['pieces']) for v in a['clues']],amount=999)
        with ThreadPoolExecutor(2) as pool: pair=list(pool.map(answer,[1,2]))
        wins=[json.loads(r) for r in pair if 'ERROR' not in r]
        assert len(wins)==1 and wins[0]['amount']==2 and wins[0]['wins'][level-1]==i+1,pair
        assert 'ERROR' in pulse('start',region=1,level=1)
assert query('select sum(steps) from chronicles')=='1542'
print('Pulso: progressão, expiração, concorrência e limites OK',flush=True)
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
