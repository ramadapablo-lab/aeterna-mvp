// Mesmo relógio do Reino. Nenhum temporizador ou credencial adicional.
globalThis.Vigilia=(()=>{
  const version=10;
  const messages={
    prepare:'O Reino passará por uma atualização em breve. Conclua suas atividades pendentes.',
    maintenance:'O Reino está temporariamente em manutenção.',
    update:'Uma nova versão de Aeterna está disponível. Atualize a página para continuar.',
    live:'O Reino voltou a funcionar normalmente.'
  };
  const el=id=>document.getElementById(id);
  let current,notice='',blocked=false;
  function receive(v){
    if(!v||version<v.minimum||version>v.maximum||!messages[v.mode])v={...v,mode:'update'};
    if(current && v.revision<current.revision)return;
    const previous=current?.mode;
    current=v;
    blocked=['maintenance','update'].includes(v.mode);
    if(previous!==v.mode){
      notice=previous||v.mode!=='live'?messages[v.mode]:'';
      const banner=el('vigilNotice');
      banner.textContent=notice?'Arauto de Aeterna · '+notice:'';
      banner.hidden=!notice;
      if(!isAdminRoute()){
        const dialog=el('vigilPause');
        dialog.oncancel=e=>e.preventDefault();
        dialog.querySelector('p').textContent=notice;
        if(blocked&&!dialog.open)dialog.showModal();
        if(!blocked&&dialog.open)dialog.close();
        if(previous&&v.mode==='live'&&pendingRetry())ascCloudQueue.then(()=>{if(pendingRetry())pushChronicleToCloud();});
      }
    }
    el('vigilState').textContent=({live:'Operacional',prepare:'Preparando atualização',maintenance:'Em manutenção',update:'Atualize a página'})[v.mode];
  }
  function stop(){
    if(current?.mode==='live')return false;
    showToast(notice||'Aguardando o Arauto.');
    return true;
  }
  async function change(target){
    if(!adminUnlocked||!current||current.mode==='update'||!confirm('Arauto · '+messages[target]))return;
    const observed=current.revision;
    try{
      const {data,error}=await sbClient.rpc('vigil_admin',{target,observed});
      if(error||!data)throw Error();
      receive(data);
    }catch{
      showToast('Mudança não confirmada. Confira o estado atual.');
      await Mundo.sync().catch(()=>{});
    }
  }
  // Uma chave por página. Uma aba nunca apaga o rascunho de outra.
  const page=crypto.randomUUID();
  const key=owner=>STORAGE_KEY+'_pending_'+owner+'_'+page;
  function recover(owner,row,era){
    const base=STORAGE_KEY+'_pending_'+owner;
    const keys=Object.keys(localStorage).filter(k=>k===base||k.startsWith(base+'_'));
    const matches=[];
    for(const k of keys){
      const raw=localStorage.getItem(k);
      if(!raw)continue;
      let draft;
      try{draft=JSON.parse(raw);}catch{}
      if(draft&&draft._worldEra===era&&(!row?!draft._cloudLastSeen:
        draft.chronicleCode===row.chronicle_code&&draft._cloudLastSeen===row.last_seen)){
        matches.push([k,raw]);
      }else archive(k,owner,raw);
    }
    if(matches.length>1){
      for(const [k,raw] of matches)archive(k,owner,raw);
      showToast('Há versões locais concorrentes. Cópias preservadas para revisão.');
      return;
    }
    if(!matches.length){
      if(keys.length)showToast('A nuvem mudou. Cópia local preservada para revisão.');
      return;
    }
    const [k,raw]=matches[0];
    localStorage.setItem(key(owner),raw);
    if(k!==key(owner)&&localStorage.getItem(k)===raw)localStorage.removeItem(k);
    return raw;
  }
  function archive(k,owner,raw=localStorage.getItem(k)){
    if(!raw)return;
    localStorage.setItem(STORAGE_KEY+'_conflict_'+owner+'_'+crypto.randomUUID(),raw);
    if(localStorage.getItem(k)===raw)localStorage.removeItem(k);
  }
  return {version,receive,change,stop,key,recover,archive,get blocked(){return blocked},get notice(){return notice}};
})();

