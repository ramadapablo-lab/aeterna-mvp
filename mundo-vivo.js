// O servidor fornece o instante inicial. performance.now evita saltos do relógio local.
const Mundo = (() => {
  const rules=Object.freeze({days:62,child:5,youth:20,adult:44,journey:59,
    capacity:5,limit:10,regen:300000,goal:30000,wanderer:4615,levelSteps:1231,points:Object.freeze({floor:9,standard:14,ceiling:19})});
  let floors={};
  const level=(code,years,steps)=>Math.max(1,floors[code]||0,years+Math.floor(steps/rules.levelSteps));
  let epoch,anchor,era,absolute,loading=false;
  const now=()=>epoch==null?Date.now():Math.floor(epoch+performance.now()-anchor);
  const day=()=>Math.min(62,absolute+Math.floor((now()-36000000)/86400000)-Math.floor((epoch-36000000)/86400000));
  const tier=d=>d<=rules.child?1:d<=rules.youth?2:d<=rules.adult?3:4;
  async function sync(){
    if(loading)return;
    loading=true;
    try{
      const {data,error}=await sbClient.rpc('world_clock');
      if(error||!data?.era||!data?.day||!data?.ms)throw Error('Calendário indisponível');
      Vigilia.receive(data.vigil);
      globalThis.Riquezas?.listen(data.wealth||{});
      if(era && era!==data.era){location.reload();return;}
      epoch=Number(data.ms);anchor=performance.now();era=data.era;absolute=data.day;
      floors=data.levels||{};
      globalThis.Atividades?.receive(data.activities,epoch);
    }finally{loading=false;}
  }
  function watch(){
    const refresh=()=>{if(ascReady&&!document.hidden)sync().catch(()=>showToast('Aguardando o relógio do Reino.'));};
    setInterval(refresh,60000);
    document.addEventListener('visibilitychange',refresh);
  }
  return {rules,level,now,day,tier,sync,watch,get era(){return era}};
})();
