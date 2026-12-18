// O servidor fornece o instante inicial. performance.now evita saltos do relógio local.
const Mundo = (() => {
  const rules=Object.freeze({days:62,child:5,youth:20,adult:44,journey:59,
    capacity:5,limit:10,regen:300000,goal:350,wanderer:100,levelSteps:25,points:Object.freeze({floor:20,standard:30,ceiling:50})});
  let floors={},wallet=0,knownWallet=false,floatTotal=0,floatNode,floatTimer;
  const fmt=n=>Number(n||0).toLocaleString("pt-BR",{maximumFractionDigits:2});
  const rewardValue=n=>fmt(Number(n||0)/10);
  function setGold(n){
   if(n==null)return;
   const next=Number(n);if(!Number.isFinite(next))return;
   const gain=next-wallet;wallet=next;
   document.querySelectorAll("[data-aureos]").forEach(x=>x.textContent=fmt(wallet));
   if(knownWallet&&gain>.001&&!document.hidden&&typeof state!=='undefined'&&state.initialized){
     floatTotal+=gain;
     if(!floatNode?.isConnected){floatNode=document.createElement('div');floatNode.className='aet-gold-float';floatNode.setAttribute('role','status');const node=floatNode;document.body.append(node);requestAnimationFrame(()=>{if(node===floatNode&&node.isConnected){const dialog=Array.from(document.querySelectorAll('dialog[open]')).at(-1);if(dialog)dialog.append(node);}});}
     floatNode.textContent='+'+fmt(floatTotal)+' Áureos';
     clearTimeout(floatTimer);floatTimer=setTimeout(()=>{floatNode?.remove();floatNode=null;floatTotal=0;},850);
   }knownWallet=true;
 }
  const gold=()=>wallet;
  const level=(code,years,expeditions)=>Math.max(1,floors[code]||0,years+Math.floor(expeditions/rules.levelSteps));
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
      floors=data.levels||{};setGold(data.aureos);
      globalThis.Atividades?.receive(data.activities,epoch);
    }finally{loading=false;}
  }
  function watch(){
    const refresh=()=>{if(ascReady&&!document.hidden)sync().catch(()=>showToast('Aguardando o relógio do Reino.'));};
    setInterval(refresh,60000);
    document.addEventListener('visibilitychange',refresh);
  }
  return {rules,level,now,day,tier,sync,watch,fmt,rewardValue,setGold,gold,get era(){return era}};
})();
