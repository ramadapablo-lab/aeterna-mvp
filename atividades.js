globalThis.Atividades=(()=>{
  const el=id=>document.getElementById(id), rail=el('activities'), box=el('legacy');
  const find=q=>box.querySelector(q);
  const {games,tiers,prizes,rules}=Legados;
  let info={},loaded=false,g=1,l=1,run=null,busy=false,frame=0,updated=0;
  const time=ms=>{
    const s=Math.max(0,Math.ceil(ms/1000));
    return (s>=3600?Math.floor(s/3600)+':':'')+String(Math.floor(s/60)%60).padStart(2,'0')+':'+String(s%60).padStart(2,'0');
  };
  function mark(node,kind,label,lock=true){
    if(!node)return;
    if(node.dataset.activity!==kind)node.dataset.activity=kind;
    if(label!=null&&node.textContent!==label)node.textContent=label;
    if(lock)node.disabled=kind==='locked'||kind==='cool';
  }
  function receive(data,ms){
    if(!data||ms<updated)return;
    updated=ms;info=data;loaded=true;
    tick();
  }
  function pulse(p){
    info.pulse={ready:p.token?Date.parse(p.deadline)+150000:p.available,deadline:p.token?p.deadline:null};
    updated=Mundo.now();tick();
  }
  const paused=()=>Vigilia.blocked||Vigilia.notice.includes('em breve');
  function availability(i,level){
    const a=info.games?.[i]||{},wins=a.wins||0,room=200-(info.paid||0);
    const ms=Date.parse(a.deadline)-Mundo.now(),wait=Date.parse(a.ready)-Mundo.now();
    if(!loaded)return ['locked','Aguardando o Reino'];
    if(paused())return ['locked','Atualização do Reino'];
    if(ms>0)return ['active','Em andamento · '+time(ms)];
    if(Mundo.day()>Mundo.rules.journey)return ['locked','Só treino · fim da jornada'];
    if(wins>=10||room<5)return ['locked','Limite · volta às 7h'];
    if(level&&prizes[level-1]>room)return ['locked','Restam '+Mundo.fmt(room/2)+' Áureos · escolha outro nível'];
    if(wait>0)return ['cool',time(wait)];
    if(Object.values(info.games||{}).some(x=>Date.parse(x.deadline)>Mundo.now()))return ['locked','Conclua a partida atual'];
    return [wins?'partial':'ready',(10-wins)+'/10 vitórias disponíveis'];
  }
  function tick(){
    if(!ascReady||isAdminRoute()||!state.initialized)return;
    rail.hidden=false;
    const now=Mundo.now(),end=Mundo.day()>Mundo.rules.journey,s=state;
    const reset=(Math.floor((now-36000000)/86400000)+1)*86400000+36000000;
    const exp=s.expeditionActive?['active','Continuar']:end?['locked','Até os 69 anos']:
      s.expeditionsToday>=10?['locked','Limite · '+time(reset-now)]:
      !s.expeditionCharges?['cool',time(s.expeditionChargeRegenAt-now)]:
      [s.expeditionCharges<5?'partial':'ready',s.expeditionCharges+'/5 cargas'];
    const left=s.farmActive?.endsAt-now;
    const farm=s.farmActive?left>0?['active','Em coleta · '+time(left)]:['ready','Recolher achados']:
      end?['locked','Até os 69 anos']:s.farmSessionsToday>=4?['locked','Limite · '+time(reset-now)]:
      [s.farmSessionsToday?'partial':'ready',(4-s.farmSessionsToday)+'/4 sessões'];
    const a=info.pulse||{},wait=(typeof a.ready==='number'?a.ready:Date.parse(a.ready))-now;
    const map=!loaded?['locked','Aguardando o Reino']:end?['locked','Até os 69 anos']:
      Date.parse(a.deadline)>now?['active','Continuar · '+time(Date.parse(a.deadline)-now)]:
      wait>0?['cool',time(wait)]:['ready','Iniciar Pulso'];
    for(const status of [exp,farm,map])if(paused()&&status[0]!=='active')status.splice(0,2,'locked','Atualização do Reino');
    mark(el('p1Start'),exp[0],'Iniciar expedição · '+exp[1]);
    mark(el('p1Farm'),farm[0],'Campo de Coleta · '+farm[1]);
    mark(el('p1FinishFarm'),farm[0],farm[1],false);
    mark(el('atlasOpen'),map[0],'✧ Pulso de Aeterna · '+map[1],false);
    const daily=!end&&getTodayDailyMissions().some(m=>m.style===s.style&&m.slot===2&&!s.completedDaily.includes(m.id));
    const rare=RARE_MISSIONS.filter(r=>!s.completedRare.includes(r.id)),nr=rare.filter(r=>r.day<=Mundo.day()).length;
    const list=[exp,farm,map,...games.map((_,i)=>availability(i+1)),
      end?[s.raptureTrial?'active':'ready',s.raptureTrial?'Continuar':'Arrebatamento']:
        daily?['ready','Registrar']:['locked','Volta às 7h'],
      nr&&!end?['ready',nr+' disponíveis']:['locked',end?'Até os 69 anos':rare.length?Mundo.age(rare[0].day)+' anos':'Concluídas']];
    list.forEach(([k,t],i)=>mark(rail.children[i],k,rail.children[i].dataset.title+' · '+t,false));
    if(box.open&&!run&&!busy){
      const [k,t]=availability(g,l);
      mark(find('[data-play]'),k,(k==='ready'||k==='partial'?(g===2?'Iniciar escavação':'Jogar')+' · +'+Mundo.fmt(prizes[l-1]/2)+' Áureos · ':'')+t);
      if(k==='active')find('[data-play]').disabled=true;
      if(find('small'))find('small').textContent=Mundo.fmt((info.paid||0)/2)+'/100 Áureos hoje · '+(info.games?.[g]?.wins||0)+'/10 vitórias';
    }
  }
  const names=['Expedição','Coleta','Pulso de Aeterna',...games,'Missões','Raras'];
  names.forEach((name,i)=>{
    const b=document.createElement('button');b.dataset.title=name;b.type='button';
    b.onclick=()=>{
      if(i===2)return el('atlasOpen').click();
      if(i>=3&&i<=5){g=i-2;l=1;menu();box.showModal();tick();return;}
      const tab=i===7?'raras':'missoes';
      document.querySelector('#mainNavTabs [onclick*="'+tab+'"]').click();
      const node=i===0?el('p1Start')||document.querySelector('.p1-active'):i===1?el('p1Farm')||el('p1FinishFarm'):null;
      (node||el('tab-'+tab)).scrollIntoView({block:'center'});
    };
    rail.append(b);
  });
  const tutorialKey=()=> 'aeterna-abismos-'+state.chronicleCode;
  const viewed=new Set();
  function tutorial(){
    let seen=viewed.has(tutorialKey());
    try{seen=seen||localStorage.getItem(tutorialKey())==='1';}catch{}
    return '<details class="abyss-help" '+(seen?'':'open')+'><summary>Como jogar</summary>'+
      '<div><span class="sample" aria-label="Dois cristais vizinhos, um na diagonal">◆ · ·<br>· 2 ◆<br>· · ·</span>'+
      '<p>O <b>2</b> indica dois cristais ◆ ainda escondidos nas oito casas ao redor, inclusive nas diagonais. Ao coletar um, o número diminui.</p></div>'+
      '<p>Se há duas vizinhas fechadas e a pista é 2, escave ambas. Zero não exclui abismos.</p>'+
      '<p><span class="rift"></span> A segunda queda encerra a partida. A primeira escavação é segura e revela pistas extras sem custo.</p></details>';
  }
  function menu(message=''){
    const r=rules(g,l),[img,theme,tint]=Legados.themes[state.creatureId]||Legados.themes.alvor;
    box.style.setProperty('--land',"url('./cenario_"+img+".webp')");
    box.style.setProperty('--accent',tint);
    const help=[
      'Nyxel · Toque as estrelas douradas ✦ e evite os falsos ×. '+r.goal+' acertos, até '+r.errors+' erros. Cada estrela dura '+(r.life/1000).toLocaleString('pt-BR')+' s.',
      r.real+' cristais · '+r.pits+' abismos · '+r.digs+' escavações',
      'Aquaris · Gire as peças para conduzir energia da fonte ◉ até '+r.targets+' destino(s) ◆. Só caminhos iluminados conduzem energia.'
    ];
    box.innerHTML='<button data-close>Fechar</button><b>Legados Ancestrais · '+theme+'</b><h2>'+games[g-1]+(g===2?' · Os Abismos':'')+'</h2>'+
      '<p role="status">Arauto · '+(message||'Vitória recarrega em '+(g===1?3:5)+' min. Derrota em 2min30s.')+'</p>'+
      '<select aria-label="Dificuldade">'+tiers.map((t,i)=>'<option '+(l===i+1?'selected':'')+'>'+t+' · '+Mundo.fmt(prizes[i]/2)+' Áureos</option>').join('')+'</select>'+
      '<p>'+help[g-1]+' • '+r.seconds+' s</p>'+(g===2?tutorial():'')+'<small></small><button data-play>Verificando…</button>'+
      '<button data-train data-activity="ready">'+(g===2?'Iniciar escavação · treino':'Treinar')+' · sem prêmio ou recarga</button>';
    box.scrollTop=0;tick();
  }
  async function rpc(action,extra={}){
    const code=state.chronicleCode;
    const job=ascCloudQueue.then(async()=>{
      if(!ascReady||pendingRetry()||ascCloudConflicts.has(code)||code!==state.chronicleCode)throw Error();
      const {data,error}=await sbClient.rpc('legacy_play',{request:{action,game:g,level:l,code,era:Mundo.era,expected:ascCloudVersions.get(code),...extra}});
      if(error||!data||code!==state.chronicleCode)throw Error();
      if(data.amount){
        pulseCredits.set(code,(pulseCredits.get(code)||0)+data.amount);
        state.steps+=data.amount;Mundo.setGold(Mundo.gold()+data.amount/2);state._cloudLastSeen=data.last_seen;ascCloudVersions.set(code,data.last_seen);
        renderAll(false);
      }
      receive(data.activities,Mundo.now());return data;
    });
    ascCloudQueue=job.catch(()=>{});return job;
  }
  function paint(x){
    const {board:b,r}=x,buttons=x.buttons;
    if(g===1){
      const pos=b.cells[x.moves.length];
      for(const i of x.shown||[])buttons[i].replaceChildren();
      x.shown=[pos,(pos+13)%60,(pos+37)%60];
      x.shown.forEach((i,j)=>{
        const star=document.createElement('span');star.className=j?'fake':'star';star.textContent=j?'×':'✦';
        star.style.width=(98-5*l-20*x.hits/r.goal)+'%';buttons[i].append(star);
      });
      find('strong').textContent=x.hits+'/'+r.goal+' acertos · '+x.errors+'/'+r.errors+' erros';
    }else if(g===2){
      const f=Legados.field(b,x.moves,r.n);
      x.falls=f.falls;
      for(const i of f.open){
        const btn=buttons[i],gem=b.cells.includes(i),crack=f.cracked(i),count=f.count(i);
        btn.disabled=true;
        btn.classList.toggle('lit',gem);
        btn.classList.toggle('rift',crack);
        btn.textContent=String(count);
        btn.dataset.count=count;
        btn.setAttribute('aria-label',(gem?'Cristal. ':crack?'Abismo. ':'')+count+' cristais vizinhos');
      }
      find('strong').textContent='◆ '+(r.real-f.left.length)+'/'+r.real+' · '+(r.digs-x.moves.length)+' escavações · '+(2-f.falls)+' vidas';
      return !f.left.length&&f.falls<2;
    }else{
      const lit=Legados.powered(b.tiles,r.n);
      buttons.forEach((btn,i)=>{
        const mask=b.tiles[i];
        btn.classList.toggle('lit',lit.has(i));
        if(btn.dataset.mask===String(mask))return;
        btn.dataset.mask=mask;
        const lines=['M50 50V0','M50 50H100','M50 50V100','M50 50H0'].filter((_,k)=>mask&(1<<k));
        btn.innerHTML='<svg viewBox="0 0 100 100" aria-hidden="true"><path d="'+lines.join(' ')+'" stroke="currentColor" stroke-width="12" stroke-linecap="round"/></svg>'+
          (!i?'<i>◉</i>':b.targets.includes(i)?'<i>◆</i>':'');
      });
      const n=b.targets.filter(p=>lit.has(p)).length;
      find('.game-3').classList.toggle('complete',n===r.targets);
      find('strong').textContent=n+'/'+r.targets+' destinos conectados';
      return n===r.targets;
    }
  }
  function clockColor(node,left){
    if(node)node.dataset.time=left<=5?'danger':left<=15?'warn':'safe';
  }
  function animate(){
    if(!run)return;
    const now=Mundo.now(),s=Math.ceil((run.deadline-now)/1000);
    if(s<=0)return finish(false);
    if(s!==run.seconds){run.seconds=s;find('output').textContent=time(s*1000);clockColor(find('output'),s);}
    if(g===1&&now-run.at>=run.r.life){
      hit(-1);
      if(!run)return;
    }
    frame=requestAnimationFrame(animate);
  }
  async function start(train){
    if(busy||run||(!train&&Vigilia.stop()))return;
    busy=true;
    try{
      const r=rules(g,l);
      const data=train?{board:Legados.training(g,l),deadline:Mundo.now()+r.seconds*1000}:await rpc('start');
      const deadline=train?data.deadline:Date.parse(data.deadline);
      if(g===2){
        viewed.add(tutorialKey());
        try{localStorage.setItem(tutorialKey(),'1');}catch{}
      }
      const x=run={train,r,deadline,board:data.board,token:data.token,moves:[],hits:0,errors:0,at:deadline-r.seconds*1000};
      box.innerHTML='<button data-close>Desistir</button><output></output><b>'+(train?'Treino · ':'')+games[g-1]+'</b><strong></strong><div class="game-board game-'+g+'"></div>';
      const grid=find('.game-board');grid.style.setProperty('--n',g===1?6:r.n);
      x.buttons=Array.from({length:g===1?60:r.n*r.n},(_,i)=>{
        const btn=document.createElement('button');btn.dataset.cell=i;
        btn.setAttribute('aria-label','Casa '+(i+1));grid.append(btn);return btn;
      });
      paint(x);box.scrollTop=0;animate();
    }catch{menu('Início não confirmado. Confira a sincronização.');}
    finally{busy=false;tick();}
  }
  async function finish(won){
    if(!run)return;
    const x=run;run=null;cancelAnimationFrame(frame);busy=true;
    try{
      if(g===2&&x.falls===2)await new Promise(resolve=>setTimeout(resolve,650));
      const reason=g===2&&x.falls===2?'Segunda queda. ':'';
      if(g===3&&won){
        if(!x.train)x.result=rpc('finish',{token:x.token,moves:x.moves}).then(data=>({data}),()=>({}));
        await new Promise(resolve=>setTimeout(resolve,850));
      }
      if(x.train)menu(reason+(won?'Vitória':'Fim do treino')+' · treinamento sem recompensa.');
      else{
        box.textContent='Arauto · Conferindo a partida…';
        const result=x.result?(await x.result).data:await rpc('finish',{token:x.token,moves:won||g===2?x.moves:[]});
        menu(result.amount?'Vitória · +'+Mundo.fmt(result.amount/2)+' Áureos confirmados.':reason+'Sem recompensa · tente novamente após a recarga.');
      }
    }catch{menu('Resultado não confirmado. Reabra o jogo para consultar o saldo salvo.');}
    finally{busy=false;tick();}
  }
  function hit(i){
    const x=run,now=Mundo.now();
    if(!x||busy)return;
    if(now>=x.deadline)return finish(false);
    if(g===1){
      if(now-x.at<60)return;
      if(now-x.at>x.r.life)i=-1;
      const correct=i===x.board.cells[x.moves.length];
      const elapsed=Math.round(now-x.deadline+x.r.seconds*1000);
      x.moves.push([i,elapsed]);x.at=now;
      if(correct)x.hits++;else x.errors++;
      if(x.hits===x.r.goal||x.errors>x.r.errors)return finish(x.hits===x.r.goal);
      paint(x);
    }else if(g===2){
      if(x.buttons[i].disabled)return;
      x.moves.push(i);
      if(paint(x))return finish(true);
      if(x.falls>=2||x.moves.length>=x.r.digs)finish(false);
    }else if(i){
      x.moves.push(i+1);
      x.board.tiles[i]=Legados.rotate(x.board.tiles[i]);
      if(paint(x))finish(true);
    }
  }
  box.oncancel=e=>{e.preventDefault();if(!busy)run?finish(false):box.close();};
  box.onchange=e=>{if(!busy&&!run){l=e.target.selectedIndex+1;menu();}};
  box.onclick=e=>{
    const b=e.target.closest('button');if(!b||busy||b.disabled)return;
    if(b.hasAttribute('data-close'))return run?finish(false):box.close();
    if(b.hasAttribute('data-cell'))hit(g===1&&!e.target.closest('.star')?-1:Number(b.dataset.cell));
    else start(b.hasAttribute('data-train'));
  };
  return {summary:()=>loaded?"Legados Ancestrais · "+Mundo.fmt((info.paid||0)/2)+"/100 Áureos hoje":"",tick,receive,pulse,mark,clockColor,time};
})();
