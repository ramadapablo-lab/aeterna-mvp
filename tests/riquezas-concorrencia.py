"""Duas sessões PostgreSQL em laboratório descartável, sem rede e sem cron."""
import os,subprocess,threading
from concurrent.futures import ThreadPoolExecutor
assert not os.getenv('PGHOSTADDR') and os.environ['PGHOST'].startswith('/tmp/leg.')
def run(s,check=True):
    return subprocess.run(['psql','-XqAt','-v','ON_ERROR_STOP=1'],input=s,text=True,check=check,capture_output=True)
def query(s):return run(s).stdout.strip()
assert query('show listen_addresses;show cron.launch_active_jobs;')=='off'
assert query('select count(*) from wealth.homes')=='0'
query("""begin;
update aeterna_private.vigil set mode='live';
update wealth.rules set enabled=true,market=true;
select wealth.sync_homes((select current_era from aeterna_private.world));
do $$declare seller bigint;begin
 select min(id) into seller from wealth.homes where owner_id is not null;
 perform wealth.put(seller,'iron',1);
 perform wealth.sell(seller,'iron',1,20);
 update wealth.homes set gold=20 where id<>seller and owner_id is not null;
end$$;commit;""")
ids=query('select id from wealth.homes where gold=20 order by id limit 2').splitlines()
assert len(ids)==2
barrier=threading.Barrier(2)
def purchase(i):
    barrier.wait()
    res=run(f"""begin;
    do $$begin
    perform set_config('request.jwt.claims',(select jsonb_build_object('sub',u.owner_id,'session_id',sid)::text
      from aeterna_private.unlocked u join wealth.homes h using(owner_id) where h.id={int(i)} limit 1),true);
    perform set_config('request.headers','{{"x-client-info":"aeterna/5"}}',true);
    perform set_config('test.order',(select min(id)::text from wealth.orders),true);
    end$$;
    set local role authenticated;
    select public.riches(jsonb_build_object('home',{int(i)},'rev',0,'id',current_setting('test.order'),'op','buy','qty',1))->'room';
    commit;""",False)
    if res.returncode:assert 'no rows' in res.stderr,res.stderr
    return res.returncode==0
with ThreadPoolExecutor() as pool:assert sorted(pool.map(purchase,ids))==[False,True]
assert query("""select count(*)=1 and sum(tax)=1 and (select sum(qty) from wealth.stock)=1
 and (select sum(gold) from wealth.homes)=20*((select count(*) from wealth.homes where owner_id is not null)-1)-1 from wealth.trades""")=='t'
print('OK • dois compradores, uma unidade, uma venda e um Áureo retirado')
