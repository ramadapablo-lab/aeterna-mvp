// Catálogo regional. Os índices são IDs estáveis do protocolo do Pulso.
(() => {
  const zones = [
    [1,'Vale da Origem','cristal','Sob as pedras claras, uma trilha desperta.','Afinar cristais'],
    [6,'Floresta dos Ecos','floresta','Os galhos repetem cada som um tom acima.','Decifrar ecos'],
    [12,"Ruínas de Kael'Thar",'montanhas','Inscrições quebradas guardam uma língua perdida.','Restaurar inscrições'],
    [21,'Terras de Vharon','vulcao','A lava risca caminhos no chão escuro.','Traçar correntes'],
    [35,'Desfiladeiro dos Espectros','sombras','Sombras percorrem as paredes do cânion.','Seguir rastros'],
    [45,'Abismo de Nyth','abismo','Na escuridão, pontos de luz marcam o caminho.','Recompor runas'],
    [63,'Amaravati','amaravati','O horizonte se abre para as existências consagradas.','Contemplar o Selo']
  ];
  const levels=['Aprendiz','Intermediário','Avançado','Ancestral','Lendário'];
  const goals=[3,5,5,7];
  const labels={entrada:'entrou no Reino',juventude:'chegou à Juventude',maioridade:'atingiu a Maioridade',
    limiar:'chegou ao Limiar',arrebatamento:'iniciou o Arrebatamento',eterno:'ascendeu ao Eterno',divo:'alcançou Amaravati'};
  const open=document.getElementById('atlasOpen');
  const box=document.createElement('dialog');
  box.id='atlas';box.setAttribute('aria-label','Pulso de Aeterna');
  document.body.append(box);
  const find=s=>box.querySelector(s);
  let anchor,p,zone=1,level=1,picks=[],events=[],timer,busy=false;
  const now=()=>p.ms+performance.now()-anchor;
  const remaining=()=>Math.max(0,Math.ceil((Date.parse(p.token?p.deadline:p.available)-now())/1000)||0);
  const accessible=i=>i===7?p.qualified:p.day>=zones[i-1][0];
  const button=(label,attr,blocked=false)=>`<button type="button" ${attr} ${blocked?'disabled':''}>${label}</button>`;
  function herald(){
    const notices=new Set();
    if(Vigilia.notice)notices.add(Vigilia.notice);
    if(Atividades.summary())notices.add(Atividades.summary());
    if(p.outcome==='won')notices.add(Desafios.names[p.region-1]+' · Concluído · +'+(1+p.difficulty)+' Áureos');
    if(p.outcome==='lost')notices.add('Resposta incorreta. Tente novamente.');
    if(p.outcome==='expired')notices.add('O tempo se esgotou.');
    if(p.unlocked)notices.add('Desbloqueado · '+levels[p.unlocked-1]);
    for(const title of state.unlockedTitles||[])if(typeof title==='string')notices.add('Conquista · '+(HONOR_TITLES_CATALOG.find(t=>t.id===title)?.name||title));
    for(const e of events){
      const text=labels[e.milestone]||Autonomos.news(e.milestone)||(/^rara-/.test(e.milestone)?'concluiu uma missão rara':'');
      if(text)notices.add(e.player_name+' '+text);
    }
    find('ul').replaceChildren(...Array.from(notices,text=>{
      const li=document.createElement('li');li.textContent=text;return li;
    }));
  }
  function clock(){
    if(document.hidden||!box.open||!p||!find('output'))return;
    const t=remaining();
    if(p.token&&p.board?.flash)draw();
    const reveal=p.token&&p.region===2&&now()<p.board?.hideAt;
    find('output').textContent=reveal?'Memorize · '+Math.ceil((p.board.hideAt-now())/1000)+'s':p.day>Mundo.rules.journey?'Pulso encerrado nesta Era':t?
      (p.token?'Tempo restante · ':'Novo Pulso em ')+[Math.floor(t/3600),Math.floor(t/60)%60,t%60].map(n=>String(n).padStart(2,'0')).join(':'):
      p.token?'Tempo esgotado':'Nova atividade disponível · +'+(1+level)+' Áureos';
    Atividades.clockColor(find('output'),t);
    if(!p.token){
      const wait=Atividades.time(t*1000);
      Atividades.mark(find('[data-start]'),t?'cool':'ready',t?'Pulso · '+wait:'Iniciar Pulso');
      box.querySelectorAll('[data-zone]').forEach(btn=>{
        const i=Number(btn.dataset.zone);
        const blocked=!accessible(i)||p.day>Mundo.rules.journey&&i<7;
        Atividades.mark(btn,blocked?'locked':i<7&&t?'cool':'ready',null,false);
        if(!blocked&&i<7)btn.querySelector('small').textContent=t?wait:'Disponível';
      });
    }
    const newDay=Math.floor((now()-36000000)/86400000)>Math.floor((p.ms-36000000)/86400000);
    if(!busy && (newDay || (p.token&&!t)))request('status');
  }
  function render(){
    box.classList.toggle('playing',!!(p.token&&p.board));
    if(p.token&&p.board){
      box.innerHTML=Desafios.layout(p,button);
      box.scrollTop=0;
      draw();clock();return;
    }
    const [,name,img,desc,activity]=zones[zone-1];
    const map=zones.map(([day,n,image],i)=>button(`<b>${i+1} · ${n}</b><small>${accessible(i+1)?(p.day>Mundo.rules.journey&&i<6?'Encerrado':'Disponível'):i===6?'4 critérios + 3 provações':Mundo.age(day)+' anos'}</small>`,
      `data-zone="${i+1}" aria-pressed="${zone===i+1}" style="--land:url('./cenario_${image}.webp')"`)).join('');
    const tiers=levels.map((n,i)=>`<option value="${i+1}" ${level===i+1?'selected':''} ${i&&p.wins[i-1]<goals[i-1]?'disabled':''}>${n} · ${p.wins[i]}${goals[i]?'/'+goals[i]:''} vitórias</option>`).join('');
    const play=p.token?`
      <p>Para cada pista, ${p.shift>0?'avance':'recue'} <b>${Math.abs(p.shift)}</b> na roda de 1 a ${p.pieces.length}. ${p.shift>0?'Depois do último vem o 1.':'Antes do 1 vem o último.'}</p>
      <strong>Pistas · ${p.clues.join('  ›  ')}</strong>
      <p id="sequence"></p><div class="tiles">${p.pieces.map(v=>button(v,'data-piece='+v)).join('')}</div>
      ${button('Desfazer','data-back')}${button('Confirmar','data-finish',true)}`:
      zone===7?(p.qualified?'O Selo de Amaravati brilha em sua crônica.':'Requer os quatro critérios e as três provações.'):
      !accessible(zone)?'Disponível a partir dos '+Mundo.age(zones[zone-1][0])+' anos':
      p.day>Mundo.rules.journey?'As provações do Arrebatamento estão em curso.':`
      <p>${Desafios.help[zone-1]} Uma atividade por vez em todo o mapa. A próxima dificuldade exige as vitórias indicadas na anterior.</p>
      <select aria-label="Dificuldade">${tiers}</select>${button('Iniciar Pulso','data-start',remaining()>0)}`;
    box.innerHTML=`${button('Fechar','data-close')}<h2>Pulso de Aeterna</h2>
      ${p.token?'':'<div class="lands">'+map+'</div>'}
      <article style="--land:url('./cenario_${img}.webp')"><h3>${name}</h3>${p.token?'':desc}
      <h4>${Desafios.names[zone-1]||activity}</h4><output></output>${play}</article>
      <h3>Arauto de Aeterna</h3><ul></ul>`;
    herald();clock();if(p.token)draw();
  }
  function draw(){
    if(p.board)return Desafios.draw(box,p,picks,now());
    find('#sequence').textContent='Resposta · '+p.clues.map((_,i)=>picks[i]||'—').join(' · ');
    find('[data-finish]').disabled=picks.length!==p.clues.length;
    box.querySelectorAll('[data-piece]').forEach(b=>b.disabled=picks.includes(+b.dataset.piece)||picks.length===p.clues.length);
  }
  async function request(action){
    if(busy||Vigilia.blocked||(action==='start'&&Vigilia.stop()))return;
    busy=true;
    const code=state.chronicleCode,era=Mundo.era;
    const job=ascCloudQueue.then(async()=>{
      if(!ascReady||action!=='status'&&pendingRetry()||state.chronicleCode!==code||ascCloudConflicts.has(code))throw Error();
      const {data,error}=await sbClient.rpc('pulse',{request:{action,era,code,region:zone,level,
        expected:ascCloudVersions.get(code),token:p?.token,answer:picks}});
      if(error||!data||state.chronicleCode!==code)throw Error();
      if(data.amount){
        pulseCredits.set(code,(pulseCredits.get(code)||0)+data.amount);
        state.steps+=data.amount;Mundo.setGold(data.aureos);
        ascCloudVersions.set(code,data.last_seen);
        state._cloudLastSeen=data.last_seen;
        renderAll(false);
      }
      p=data;Atividades.pulse(p);anchor=performance.now();picks=[];
      if(action==='status'){events=p.events||[];}
      if(p.token){zone=p.region;level=p.difficulty;}
      render();
    });
    ascCloudQueue=job.catch(()=>{});
    try{await job;}catch{
      p=null;box.classList.remove('playing');box.innerHTML=button('Fechar','data-close')+'<p>Não foi possível sincronizar. Reabra o mapa ou recarregue o jogo.</p>';
    }finally{busy=false;}
  }
  open.onclick=()=>{
    if(!ascReady||!state.initialized||busy)return;
    zone=level=1;p=null;
    box.textContent='Consultando o Arauto…';box.showModal();
    timer=setInterval(clock,1000);request('status');
  };
  box.onclose=()=>clearInterval(timer);
  box.onchange=e=>{level=Number(e.target.value);clock();};
  box.onclick=e=>{
    const b=e.target.closest('button');
    if(!b||busy||b.disabled)return;
    const d=b.dataset;
    if('close' in d)box.close();
    else if(d.zone){zone=+d.zone;render();find('article').scrollIntoView({block:'nearest'});}
    else if('start' in d)request('start');
    else if('finish' in d)request('finish');
    else if(d.piece){picks.push(+d.piece);draw();}
    else if('back' in d){picks.pop();draw();}
  };
})();
