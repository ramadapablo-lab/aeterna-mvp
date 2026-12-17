const MundoUI=(()=>{
  const el=id=>document.getElementById(id);
  const active=tab=>el('tab-'+tab)?.classList.contains('active');
  const make=(tag,text)=>Object.assign(document.createElement(tag),{textContent:text});
  const button=(label,fn,disabled=false)=>Object.assign(make('button',label),{type:'button',onclick:fn,disabled});
  const rpc=async(name,args)=>{
    const {data,error}=await sbClient.rpc(name,args);
    if(error)throw error;
    return data;
  };
  let book={},profiles=new Map(),busy=false,loading=false;
  const offers=()=>book.offers||[];
  const invites=()=>book.invites||[];
  const ally=code=>offers().includes(code)&&invites().includes(code);
  const protectedNow=code=>Date.parse(profiles.get(code)?.protection)>Mundo.now();
  const canPlay=()=>state.realDay>5&&state.realDay<=59;
  const remaining=until=>{
    const s=Math.max(0,Math.ceil((Date.parse(until)-Mundo.now())/1000));
    return s?Math.floor(s/60)+'min '+String(s%60).padStart(2,'0')+'s':'inativa';
  };
  function tick(){
    if(document.hidden)return;
    for(const node of document.querySelectorAll('[data-shield-clock]')){const value=remaining(book.shield);if(node.textContent!==value)node.textContent=value;}
  }
  function conflicts(){
    const root=el('conflicts');
    const gain=book.gain||0,loss=book.loss||0;
    root.replaceChildren();
    const stats=make('div','');
    stats.className='mv-grid';
    for(const [label,value] of [['Saques realizados',book.sent||0],['Vitórias',book.wins||0],['Ataques recebidos',book.received||0],
      ['Passos conquistados',gain],['Passos perdidos',loss],['Saldo',gain-loss]]){
      const item=make('div','');
      item.append(make('small',label),make('strong',value.toLocaleString('pt-BR')));
      stats.append(item);
    }
    const shield=make('strong',remaining(book.shield));
    shield.dataset.shieldClock='';
    root.append(stats,'Proteção automática · ',shield);
    if(Date.parse(book.safe)>Mundo.now())root.append(make('p','Proteção total até '+new Date(book.safe).toLocaleString('pt-BR')));
    const recent=make('details','');
    recent.open=Boolean(MundoUI.expanded);
    recent.ontoggle=()=>{MundoUI.expanded=recent.open};
    recent.append(make('summary','Histórico recente'));
    for(const x of book.recent||[]){
      const title=[new Date(x.resolved).toLocaleString('pt-BR'),x.actor+' → '+x.target,x.team?'Equipe':'Solo',
        x.won?'Saque':'Defesa',Math.abs(x.amount)+' Passos'].join(' · ');
      recent.append(make('p',title));
    }
    if(!book.recent?.length)recent.append(make('p','Nenhum conflito registrado.'));
    root.append(recent);
  }
  async function partner(code,enabled){if(globalThis.Vigilia?.stop())return;
    if(busy)return;
    busy=true;
    try{
      await rpc('realm_partner',{my_code:state.chronicleCode,other_code:code,enabled});
      await refresh();
    }catch{showToast('Não foi possível alterar a aliança. Verifique o limite de três parceiros.');}
    finally{busy=false;}
  }
  function alliance(){
    const root=el('allianceOpsGrid');
    root.replaceChildren();
    if(!canPlay())return;
    if(book.legacy){root.textContent='A proteção de transição da Infância ainda está ativa.';return;}
    const confirmed=offers().filter(ally);
    if(confirmed.length)el('allianceHeaderBadge').textContent='Aliados · '+confirmed.join(', ');
    for(const p of cloudChronicles){
      const code=p.chronicle_code;
      if(code===state.chronicleCode)continue;
      const row=make('div','');
      row.className='info-box';
      const sent=offers().includes(code);
      row.dataset.player=p.player_name;
      row.append(make('p',p.player_name+' · '+code+' · '+(ally(code)?'Aliado':sent?'Convite enviado':invites().includes(code)?'Convite recebido':'Disponível')),
        button(sent?(ally(code)?'Encerrar aliança':'Cancelar convite'):invites().includes(code)?'Aceitar':'Convidar',()=>partner(code,!sent)));
      root.append(row);
    }
    Pesquisa.nodes(root);
  }
  async function raid(code,team){if(globalThis.Vigilia?.stop())return;
    if(busy)return;
    busy=true;
    document.body.inert=true;
    try{
      await ascCloudQueue;
      if(pendingRetry()||ascCloudConflicts.has(state.chronicleCode)||state.realDay!==Mundo.day())throw Error();
      const r=await rpc('realm_raid',{my_code:state.chronicleCode,other_code:code,team_mode:team,
        request_id:crypto.randomUUID(),expected:state._cloudLastSeen});
      ascCloudVersions.set(state.chronicleCode,r.last_seen);
      Object.assign(state,r.snapshot,{_cloudLastSeen:r.last_seen});
      renderAll(false);
      showToast(r.won?'Saque vencido! +'+r.amount+' Passos.':'Defesa do adversário · '+r.amount+' Passos.');
      await Promise.all([refresh(),syncFromCloud()]);
    }catch(e){
      showToast(['PT409','40001'].includes(e.code)?'O progresso mudou. Reabra o jogo antes de continuar.':
        'Saque indisponível. Confira a proteção, o limite diário e a conexão.');
    }finally{busy=false;document.body.inert=false;}
  }
  function cards(){
    for(const box of document.querySelectorAll('[data-opponent]')){
      const code=box.dataset.opponent, profile=profiles.get(code);
      const disabled=!canPlay()||!profile||protectedNow(code)||ally(code)||book.legacy||
        book.attacked?.includes(code)||Number(box.dataset.points)<80;
      const why=state.realDay<=5?'Infância protegida':state.realDay>59?'Saques encerrados':
        ally(code)?'Aliado':book.legacy?'Proteção de transição':protectedNow(code)?'Escudo ativo':
        book.attacked?.includes(code)?'Conflito registrado hoje':!profile?'Consultando proteção':'Passos insuficientes';
      box.replaceChildren();
      if(disabled)box.append(button(why,null,true));
      else box.append(button('Solo · '+book.solo+'/3',()=>raid(code,false),book.solo>=3),
        button(book.ready?'Equipe · '+book.team+'/4':offers().some(ally)?'Aliado ausente':'Requer aliança',()=>raid(code,true),book.team>=4||!book.ready));
      if(profile?.traits){
        const details=make('details','');
        details.append(make('summary','Personalidade'),make('p',aeterna23.summary(profile.traits)));
        box.append(details);
      }
    }
  }
  let agentTag=null,agentCache=[];
  async function refresh(){
    if(!ascReady||isAdminRoute()||!state.initialized||document.hidden||loading)return;
    loading=true;
    try{
      const includeAgents=active('perfis');
      const [result,b]=await Promise.all([rpc(includeAgents?'kingdom_profiles':'world_profiles',includeAgents?{known:agentTag}:undefined),rpc('conflict_book')]);
      let list=result;
      if(includeAgents){
        if(result.agents){agentCache=result.agents;agentTag=result.tag;}
        list=result.players.concat(agentCache);
        Autonomos.receive(list);
      }
      profiles=new Map(list.map(x=>[x.code,x]));book=b;
      const defense=book.last_defense;
      if(defense && defense.before===state._cloudLastSeen && !pendingRetry() && !busy){
        state.steps=defense.steps;
        state.defensesWon=defense.defenses;
        state._cloudLastSeen=defense.after;
        ascCloudVersions.set(state.chronicleCode,defense.after);
        renderAll(false);
        showToast('Ataque recebido. Consulte a Crônica dos Conflitos.');
      }
      if(active('perfis')){conflicts();renderRealmProfiles();}
      if(active('alianca'))alliance();
      visibility();
    }catch{el('conflicts').textContent='Não foi possível consultar os conflitos. Tentando novamente.';}
    finally{loading=false;}
  }
  function visibility(){
    const share=el('mvShare');
    if(!share)return;
    const own=profiles.get(state.chronicleCode);
    share.disabled=!own;
    share.textContent=own?.traits?'Revogar visibilidade pública':'Tornar público no Reino';
    share.onclick=async()=>{
      if(Vigilia.stop())return;
      share.disabled=true;
      try{
        await rpc('share_traits',{my_code:state.chronicleCode,visible:!own.traits});
        own.traits=own.traits?null:state.p22.traits;
        showToast(own.traits?'Resumo público no Reino.':'Resumo privado.');
      }catch{showToast('Não foi possível mudar a visibilidade.');}
      finally{visibility();}
    };
  }
  function reveal(){
    const root=el('mvSummary');
    const t=state.p22?.traits||{};
    const text=aeterna23.summary(t);
    root.replaceChildren(make('p',text));
    if(!aeterna23.personality(t).length)return;
    const share=button('Consultar visibilidade',null,true);
    share.id='mvShare';
    root.append(button('Copiar resumo',async()=>{
      try{await navigator.clipboard.writeText(text);showToast('Resumo copiado.');}
      catch{showToast('Selecione o texto para copiar.');}
    }),share);
    visibility();refresh();
  }
  async function history(){
    const root=el('worldHistory');
    try{
      const list=await rpc('world_history');
      root.replaceChildren();
      for(const x of list){
        const row=make('p',`Era ${x.era} · #${x.position} · ${x.name}${x.mine?' (você)':''} · ${x.steps} Passos · ${x.divo?'Amaravati':'Etéreo'} · ${(x.titles||[]).map(id=>HONOR_TITLES_CATALOG.find(t=>t.id===id)?.name||id).join(', ')}`);
        row.dataset.player=x.name;
        root.append(row);
      }
      Pesquisa.nodes(root);
      if(!list.length)root.textContent='A primeira Era ainda está em curso.';
    }catch{root.textContent='Histórico indisponível.';}
  }
  let last;
  function reward(label){
    if(isAdminRoute()||document.hidden)return;
    const node=make('div',label);
    node.className='mv-reward';
    el('mvRewards').replaceChildren(node);
    setTimeout(()=>node.remove(),2500);
  }
  function track(){
    if(!state.initialized)return;
    const runes=state.runeInventory?.length||0;
    if(last?.code===state.chronicleCode){
      const delta=state.steps-last.steps;
      const labels=[];
      if(delta>0)labels.push('+'+delta.toLocaleString('pt-BR')+' Passos');
      if(runes>last.runes)labels.push('+'+(runes-last.runes)+' Runa');
      if(labels.length)reward(labels.join(' · '));
    }
    last={steps:state.steps,code:state.chronicleCode,runes};
  }
  function tab(key){
    if(key==='perfis'){conflicts();cards();}
    if(key==='alianca')alliance();
    if(['perfis','alianca','diario'].includes(key))refresh();
    if(key==='bau')history();
  }
  setInterval(()=>{if(active('perfis')||active('alianca')||canPlay())refresh()},12000);
  setInterval(tick,1000);
  return {tab,refresh,cards,alliance,reveal,track,reward,power:code=>profiles.get(code)?.power};
})();
document.addEventListener('visibilitychange',()=>document.documentElement.classList.toggle('mv-paused',document.hidden));
