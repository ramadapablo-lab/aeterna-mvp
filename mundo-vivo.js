// O servidor fornece o instante inicial. performance.now evita saltos do relógio local.
const Mundo = (() => {
  const rules=Object.freeze({days:63,child:5,youth:20,adult:44,journey:60,
    capacity:5,limit:10,regen:600000,goal:350,wanderer:100,levelSteps:25,points:Object.freeze({floor:20,standard:30,ceiling:50})});
  let floors={},wallet=0,knownWallet=false,floatTotal=0,floatNode,floatTimer;
  const fmt=n=>Number(n||0).toLocaleString("pt-BR",{maximumFractionDigits:2});
  const rewardValue=n=>fmt(Number(n||0)/10);
  function setGold(n,silent=false){
   if(n==null)return;
   const next=Number(n);if(!Number.isFinite(next))return;
   const gain=next-wallet;wallet=next;
   document.querySelectorAll("[data-aureos]").forEach(x=>x.textContent=fmt(wallet));
   if(!silent&&knownWallet&&gain>.001&&!document.hidden&&typeof state!=='undefined'&&state.initialized){
     floatTotal+=gain;
     if(!floatNode?.isConnected){floatNode=document.createElement('div');floatNode.className='aet-gold-float';floatNode.setAttribute('role','status');const node=floatNode;document.body.append(node);requestAnimationFrame(()=>{if(node===floatNode&&node.isConnected){const dialog=Array.from(document.querySelectorAll('dialog[open]')).at(-1);if(dialog)dialog.append(node);}});}
     floatNode.textContent='+'+fmt(floatTotal)+' Áureos';
     clearTimeout(floatTimer);floatTimer=setTimeout(()=>{floatNode?.remove();floatNode=null;floatTotal=0;},1600);
   }knownWallet=true;
 }
  function showPurchaseCredit(n){
   if(!Number.isFinite(Number(n))||Number(n)<=0)return;
   clearTimeout(floatTimer);floatNode?.remove();floatTotal=0;
   const node=document.createElement('div');node.className='aet-gold-float';node.setAttribute('role','status');node.textContent='+'+fmt(n)+' Áureos creditados';document.body.append(node);
   setTimeout(()=>node.remove(),1600);
  }
  const gold=()=>wallet;
  const age=d=>Math.max(10,Math.min(73,9+Number(d||1)));
  const legacyAge=(d,bonus=0)=>Math.min(18,Math.floor((Math.round(Number(d||1)*6570/59)+Number(bonus||0))/365));
  const level=(code,years,expeditions)=>Math.max(1,floors[code]||0,years+Math.floor(expeditions/rules.levelSteps));
  let epoch,anchor,era,absolute,nextBirthday,globalEra,globalDay,loading=false,amaravatiState={goal:null,insignias:null,finalized:null};
  function receiveAmaravati(data,partial=false){
    if(!data||!Number.isInteger(Number(data.goal))||Number(data.goal)<=0||data.insignias==null||!Number.isFinite(Number(data.insignias)))return;
    const old=amaravatiState;
    amaravatiState={...(partial?old:data),goal:Number(data.goal),insignias:Number(data.insignias)};
    for(const el of document.querySelectorAll('[data-amaravati-goal]'))el.textContent=fmt(amaravatiState.goal)+' Insígnias';
    if(old.goal!==amaravatiState.goal||old.insignias!==amaravatiState.insignias||JSON.stringify(old.finalized)!==JSON.stringify(amaravatiState.finalized))document.dispatchEvent(new Event('aeterna-military-progress'));
  }
  const amaravati=()=>({...amaravatiState});

  const now=()=>epoch==null?Date.now():Math.floor(epoch+performance.now()-anchor);
  const day=()=>Math.min(rules.days,(absolute||1)+(Number.isFinite(nextBirthday)&&now()>=nextBirthday?1+Math.floor((now()-nextBirthday)/86400000):0));
  const lifeDeadline=()=>Number.isFinite(nextBirthday)?nextBirthday+Math.max(0,1+Math.floor((now()-nextBirthday)/86400000))*86400000:null;
  const worldElapsed=()=>Math.max(0,(globalDay||1)-1+Math.floor((now()-36000000)/86400000)-Math.floor(((epoch||now())-36000000)/86400000));
  const worldDay=()=>worldElapsed()%rules.days+1;
  const worldEra=()=>(globalEra||era||1)+Math.floor(worldElapsed()/rules.days);
  const tier=d=>d<=rules.child?1:d<=rules.youth?2:d<=rules.adult?3:4;
  async function sync(silentGold=false){
    if(loading)return;
    loading=true;
    try{
      const {data,error}=await sbClient.rpc('world_clock');
      if(error||!data?.era||!data?.day||!data?.ms)throw Error('Calendário indisponível');
      Vigilia.receive(data.vigil);
      globalThis.Riquezas?.listen(data.wealth||{});
      if(globalThis.Militar?.enabled?.())globalThis.Militar.signal();
      if(era && era!==data.era){location.reload();return;}
      epoch=Number(data.ms);anchor=performance.now();era=data.era;absolute=data.life?.lifeDay??data.day;nextBirthday=data.life?.nextBirthday==null?null:Number(data.life.nextBirthday);globalEra=data.life?.worldEra??data.era;globalDay=data.life?.worldDay??data.day;
      floors=data.levels||{};setGold(data.aureos,silentGold);receiveAmaravati(data.amaravati);
      if(typeof ascReady!=='undefined'&&ascReady&&typeof state!=='undefined'&&state.initialized&&!data.amaravati?.active_code&&data.amaravati?.finalized?.code===state.chronicleCode){location.reload();return;}
      globalThis.Atividades?.receive(data.activities,epoch);
    }finally{loading=false;}
  }
  function watch(){
    const refresh=()=>{if(ascReady&&!document.hidden)sync().catch(()=>showToast('Aguardando o relógio do Reino.'));};
    setInterval(refresh,60000);
    document.addEventListener('visibilitychange',refresh);
  }
  return {rules,lifeDeadline,worldDay,worldEra,amaravati,receiveAmaravati,age,legacyAge,level,now,day,tier,sync,watch,fmt,rewardValue,setGold,showPurchaseCredit,gold,get era(){return era}};
})();
