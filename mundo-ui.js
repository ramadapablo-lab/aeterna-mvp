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
  const canPlay=()=>state.realDay>5&&state.realDay<=Mundo.rules.journey;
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
    for(const [label,value] of [['Saques realizados',book.sent||0],['Vitórias',book.wins||0],['Ataques recebidos',book.received||0]]){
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
        x.won?'Saque':'Defesa'].join(' · ');
      recent.append(make('p',title));
    }
    if(!book.recent?.length)recent.append(make('p','Nenhum conflito registrado.'));
    root.append(recent);
  }
  // Aliança nomeada. Sem polling adicional; Realtime apenas enquanto a aba está visível.
  let room=null,roomBusy=false,roomLoading=false,roomChannel=null,roomGroup=null,roomOpen=false,roomEpoch=0,roomRequest=0,roomSignature='',roomDraft='';
  const roomVisible=()=>active('alianca')&&!document.hidden&&ascReady&&!isAdminRoute()&&state.initialized;
  function disconnectRoom(){
    if(roomChannel){sbClient.removeChannel(roomChannel);roomChannel=null;}
    roomGroup=null;
  }
  function closeRoom(){
    if(!roomOpen&&!roomChannel)return;
    roomOpen=false;roomEpoch++;roomLoading=false;roomBusy=false;
    disconnectRoom();room=null;roomSignature='';roomDraft='';
    el('allianceOpsGrid')?.replaceChildren();
  }
  function subscribeRoom(group){
    if(!roomVisible()||!group){disconnectRoom();return;}
    if(roomGroup===group.id&&roomChannel)return;
    disconnectRoom();
    roomGroup=group.id;
    const id=group.id, epoch=roomEpoch;
    roomChannel=sbClient.channel('alliance-room-'+id).on('postgres_changes',{
      event:'INSERT',schema:'public',table:'named_alliance_chat',filter:'alliance_id=eq.'+id
    },({new:row})=>{
      if(!roomVisible()||epoch!==roomEpoch||room?.group?.id!==id||row.alliance_id!==id)return;
      const messages=room.group.messages;
      if(messages.some(x=>String(x.id)===String(row.id)))return;
      room.group.messages=[...messages,{id:row.id,sender:row.sender_name,body:row.body,created_at:row.created_at,generation:row.generation,coward_until:row.coward_until}]
        .sort((a,b)=>Number(a.id)-Number(b.id)).slice(-100);
      drawMessages();
    }).subscribe(status=>{
      if(status==='SUBSCRIBED'&&roomVisible()&&epoch===roomEpoch)readRoom();
    });
  }
  const roomError=e=>{
    const msg=e?.message||'';
    if(msg.includes('CHAT_RATE_LIMIT'))return 'Aguarde três segundos entre mensagens.';
    if(msg.includes('TEAM_FULL'))return 'A aliança já está completa ou tem convites pendentes.';
    if(msg.includes('ALREADY_MEMBER'))return 'Este jogador já pertence a uma aliança.';
    if(msg.includes('INVALID_NAME'))return 'Escolha um nome de 1 a 40 caracteres.';
    if(msg.includes('INVALID_MESSAGE'))return 'Digite uma mensagem de até 300 caracteres.';
    if(msg.includes('UPDATE_REQUIRED'))return 'Atualize a página para continuar.';
    return 'Não foi possível concluir a ação. Atualize a aliança e tente novamente.';
  };
  async function roomAction(op,args={}){
    if(globalThis.Vigilia?.stop()||roomBusy||!roomVisible())return;
    roomBusy=true;roomRequest++;
    const epoch=roomEpoch;
    try{
      const next=await rpc('named_alliance_room',{req:{op,...args}});
      if(epoch!==roomEpoch||!roomVisible())return;
      if(op==='send'){roomDraft='';const input=el('allianceChatText');if(input){input.value='';input.oninput?.();}}
      room=next;renderRoom();subscribeRoom(room.group);
      if(op!=='send')await refresh();
    }catch(e){if(epoch===roomEpoch)showToast(roomError(e));}
    finally{if(epoch===roomEpoch)roomBusy=false;}
  }
  async function readRoom(){
    if(!roomVisible()||roomLoading||roomBusy)return;
    roomOpen=true;roomLoading=true;
    const epoch=roomEpoch,request=++roomRequest,code=state.chronicleCode;
    try{
      const next=await rpc('named_alliance_room',{req:{op:'read'}});
      if(epoch!==roomEpoch||request!==roomRequest||!roomVisible()||code!==state.chronicleCode)return;
      room=next;renderRoom();subscribeRoom(room.group);
    }catch(e){
      if(epoch===roomEpoch&&roomVisible()&&!room){el('allianceOpsGrid').textContent='Não foi possível consultar a aliança. Reabra a aba.';}
    }finally{if(epoch===roomEpoch)roomLoading=false;}
  }
  function namedForm(label,value,submit){
    const form=make('form',''), input=make('input',''), send=make('button',label);
    input.type='text';input.maxLength=40;input.required=true;input.value=value||'';
    input.placeholder='Nome da aliança';input.setAttribute('aria-label','Nome da aliança');
    send.type='submit';form.append(input,send);
    form.onsubmit=e=>{e.preventDefault();const name=input.value.trim();if(name)submit(name);};
    return form;
  }
  function drawMessages(){
    const list=el('allianceChatMessages');
    if(!list||!room?.group)return;
    const nearBottom=list.scrollHeight-list.scrollTop-list.clientHeight<50;
    list.replaceChildren();
    if(!room.group.messages.length)list.append(make('p','Nenhuma mensagem ainda.'));
    for(const m of room.group.messages){
      const item=make('div','');item.className='info-box';
      const stamp=new Date(m.created_at).toLocaleString('pt-BR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'});
      const body=make('p',m.body);body.style.whiteSpace='pre-wrap';body.style.overflowWrap='anywhere';
      item.append(make('strong',m.sender+(globalThis.Militar?.identity(m.generation,m.coward_until)||'')+' · '+stamp),body);list.append(item);
    }
    if(nearBottom)list.scrollTop=list.scrollHeight;
  }
  function renderRoom(){
    if(!roomVisible()||!room)return;
    const root=el('allianceOpsGrid'), group=room.group;
    // Atualiza mensagens sem reconstruir o formulário ou interromper sua digitação.
    const signature=JSON.stringify({eligible:room.eligible,me:room.me,invites:room.invites,group:group&&{
      id:group.id,name:group.name,leader:group.leader,members:group.members,pending:group.pending,candidates:cloudChronicles.map(p=>p.chronicle_code)}});
    if(roomSignature===signature){drawMessages();alliance();return;}
    const oldInput=el('allianceChatText');if(oldInput)roomDraft=oldInput.value;
    const oldGroup=root.dataset.group||'';
    if(oldGroup!==(group?.id||''))roomDraft='';
    root.dataset.group=group?.id||'';roomSignature=signature;
    root.replaceChildren();
    if(!room.eligible){root.append(make('p','Alianças disponíveis dos 15 aos 69 anos.'));alliance();return;}
    if(!group){
      const create=make('div','');create.className='info-box';
      create.append(make('h3','Criar Aliança'),namedForm('Criar aliança','',name=>roomAction('create',{name})));
      root.append(create);
      for(const i of room.invites||[]){
        const invite=make('div','');invite.className='info-box';
        invite.append(make('strong',i.name),make('p','Convite de '+i.leader),
          button('Aceitar',()=>roomAction('accept',{alliance_id:i.id})),
          button('Recusar',()=>roomAction('decline',{alliance_id:i.id})));
        root.append(invite);
      }
      alliance();return;
    }
    const leader=group.leader===room.me;
    const members=make('div','');members.className='info-box';
    members.append(make('h3',group.name),make('p',group.members.length+'/4 integrantes'));
    for(const m of group.members){
      const line=make('div','');line.append(make('p',m.name+(m.code===group.leader?' · Fundador':'')));
      if(leader&&m.code!==room.me)line.append(button('Remover',()=>{if(confirm('Remover '+m.name+' da aliança?'))roomAction('remove',{target:m.code});}));
      members.append(line);
    }
    if(leader){
      members.append(namedForm('Alterar nome',group.name,name=>roomAction('rename',{name})));
      for(const p of group.pending||[]){
        const row=make('div','');row.append(make('p',p.name+' · Convite pendente'),button('Cancelar',()=>roomAction('cancel',{target:p.code})));
        members.append(row);
      }
      if(group.members.length+(group.pending||[]).length<4){
        const known=new Set([...group.members,...group.pending].map(x=>x.code));
        const candidates=cloudChronicles.filter(p=>!known.has(p.chronicle_code)&&!p.is_eternal&&!p.is_divo);
        if(candidates.length){
          const picker=make('select','');picker.setAttribute('aria-label','Jogador para convidar');
          for(const p of candidates){const option=make('option',p.player_name+' · '+p.chronicle_code);option.value=p.chronicle_code;picker.append(option);}
          members.append(picker,button('Convidar',()=>roomAction('invite',{target:picker.value})));
        }else members.append(make('p','Nenhum outro jogador elegível para convidar.'));
      }
      members.append(button('Dissolver aliança',()=>{if(confirm('Dissolver a aliança e encerrar seus vínculos?'))roomAction('dissolve');}));
    }else members.append(button('Sair da aliança',()=>{if(confirm('Sair da aliança?'))roomAction('leave');}));
    const chat=make('div','');chat.className='info-box';chat.append(make('h3','Chat privado da aliança'));
    const list=make('div','');list.id='allianceChatMessages';list.style.maxHeight='40vh';list.style.overflowY='auto';
    const form=make('form',''), input=make('textarea',''), send=make('button','Enviar');
    input.id='allianceChatText';input.maxLength=300;input.required=true;input.rows=2;
    input.placeholder='Combine ataques ou peça ajuda…';input.value=roomDraft;input.setAttribute('aria-label','Mensagem privada de aliança');
    const count=make('small',input.value.length+'/300');input.oninput=()=>{roomDraft=input.value;count.textContent=input.value.length+'/300';};
    send.type='submit';form.append(input,count,send);form.onsubmit=e=>{e.preventDefault();const body=input.value.trim();if(body)roomAction('send',{body});};
    chat.append(list,form,make('small','Últimas 100 mensagens · somente texto.'));
    root.append(members,chat);drawMessages();list.scrollTop=list.scrollHeight;alliance();
  }
  function alliance(){
    const header=el('allianceHeaderBadge'), summary=el('allianceContainer');
    if(!header||!summary)return;
    if(Mundo.day()<6||Mundo.day()>Mundo.rules.journey){
      header.textContent='Sem Aliança';summary.textContent=Mundo.day()<6?'Proteção da Infância ativa (10–14 anos).':'Alianças encerradas no Arrebatamento.';
      closeRoom();return;
    }
    const confirmed=offers().filter(ally);
    const title=room?.group?.name||book.alliance_name;
    header.textContent=title?'Aliança: '+title:confirmed.length?'Com aliança':'Sem Aliança';
    summary.textContent=room?.group?'Sua aliança protege todos os integrantes contra saques entre si.':'Crie uma aliança ou aceite um convite.';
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
      showToast(r.won?'Saque vencido!':'Defesa do adversário.');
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
        book.attacked?.includes(code);
      const why=state.realDay<=5?'Infância protegida':state.realDay>Mundo.rules.journey?'Saques encerrados':
        ally(code)?'Aliado':book.legacy?'Proteção de transição':protectedNow(code)?'Escudo ativo':
        book.attacked?.includes(code)?'Conflito registrado hoje':!profile?'Consultando proteção':'Indisponível';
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
  let directory=[];
  async function refresh(){
    if(!ascReady||isAdminRoute()||!state.initialized||document.hidden||loading)return;
    loading=true;
    try{
      const includeAgents=active('perfis');
      const [result,b,rich]=await Promise.all([rpc('world_profiles'),rpc('conflict_book'),includeAgents?rpc('riches',{req:{op:'read',view:'map',init:'no'}}):Promise.resolve(null)]);
      if(rich)directory=(rich.people||[]).filter(x=>x.relation!=='self');
      profiles=new Map(result.map(x=>[x.code,x]));book=b;
      for(const x of directory)if(!profiles.has(x.code))profiles.set(x.code,x);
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
      alliance();if(active('alianca'))readRoom();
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
        const row=make('p',`Era ${x.era} · #${x.position} · ${x.name}${x.mine?' (você)':''} · ${x.divo?'Amaravati':'Etéreo'} · ${(x.titles||[]).map(id=>HONOR_TITLES_CATALOG.find(t=>t.id===id)?.name||id).join(', ')}`);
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

      if(runes>last.runes)labels.push('+'+(runes-last.runes)+' Runa');
      if(labels.length)reward(labels.join(' · '));
    }
    last={steps:state.steps,code:state.chronicleCode,runes};
  }
  function tab(key){
    if(key==='perfis'){conflicts();cards();}
    if(key==='alianca'){alliance();readRoom();}else closeRoom();
    if(['perfis','alianca','diario'].includes(key))refresh();
    if(key==='bau')history();
  }
  setInterval(()=>{if(active('perfis')||active('alianca')||canPlay())refresh()},60000);
  setInterval(tick,1000);
  document.addEventListener("visibilitychange",()=>{if(document.hidden)closeRoom();else if(active("alianca"))readRoom();});
  return {tab,refresh,cards,alliance,reveal,track,reward,directory:()=>directory,isAlly:ally,power:code=>profiles.get(code)?.power};
})();
document.addEventListener('visibilitychange',()=>document.documentElement.classList.toggle('mv-paused',document.hidden));

