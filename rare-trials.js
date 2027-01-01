/* Server-authoritative rare trials. The client renders only the returned state. */
globalThis.RareTrials=(()=>{
 const names=['Lâmina e Calma','Memória Ancestral','Selo Fragmentado','Labirinto do Destino','Confronto Estratégico','Julgamento da Existência'];
 const durations=[30,60,60,75,90,120];
 const instructions=[
  'Observe a runa central e encontre sua correspondente no círculo em movimento. Acerte sete vezes. Cada erro retira três segundos; a velocidade aumenta com os acertos.',
  'Memorize primeiro cinco runas (4 segundos) e depois sete (5 segundos). Quando desaparecerem, reconstrua a sequência na ordem. Cada erro consome três segundos e avança uma posição.',
  'Reconstrua as nove posições do selo, da esquerda para a direita e de cima para baixo. As 24 peças têm símbolos e orientações diferentes. Compare com a matriz; cada erro retira três segundos.',
  'Conduza sua existência até a saída depois de recolher a chave. Use até 22 movimentos. Armadilhas retiram cinco segundos; o primeiro portal transporta você ao outro. Uma rota curta e segura melhora o resultado.',
  'Leia a intenção do guardião a cada turno. Ataque recupera energia; defender recupera mais; contra-ataque custa 1 e interrompe a canalização; especial custa 3. Proteja sua vida e vença em até 16 turnos.',
  'Associe cada entidade a uma relíquia e a um território, sem repetir nenhum. As pistas indicam a ordem de cada lista. Identifique a primeira posição e siga as relações consecutivas. Envie a solução uma única vez.'
 ];
 const glyphs=['ᚠ','ᚱ','ᚲ','ᚹ','ᛒ','ᛏ','ᚦ','ᚺ','ᛃ','ᛗ','ᛚ','ᛉ'];
 const entities=['Vigia','Oráculo','Guardião','Tecelão','Arauto','Sentinela'];
 const relics=['Lâmina','Coroa','Ampulheta','Orbe','Cálice','Selo'];
 const lands=['Alvor','Nyxel','Ametis','Solis','Florael','Rubion'];
 const labels={available:'Disponível hoje',future:'Ainda não disponível',expired:'Convocação encerrada',active:'Tentativa em andamento',failed:'Prova encerrada',complete:'Conclusão',excellent:'Excelência',triumph:'Triunfo',claimed:'Relíquia conquistada'};
 const narrative=[['Firmeza','Serenidade'],['Lealdade','Autonomia'],['Disciplina','Intuição'],['Prudência','Coragem'],['Honra','Determinação'],['Sabedoria','Esperança']];
 const outcomes=['complete','excellent','triumph'];
 const consequences=[['Você escolheu agir com firmeza.','Você escolheu manter a serenidade.'],['Você reconheceu a força dos vínculos.','Você reconheceu o valor de caminhar por si.'],['Você confiou na disciplina.','Você confiou na própria intuição.'],['Você valorizou a prudência.','Você valorizou a coragem.'],['Você escolheu preservar a honra.','Você escolheu sustentar sua determinação.'],['Você escolheu buscar sabedoria.','Você escolheu renovar a esperança.']];
 let listing=null,listingCode='',view=null,mission=0,busy=false,modal=null,offset=0,timer=null,selected=null,listingAt=0,loadingList=false,revealTimer=null,listError='';
 const esc=x=>String(x??'').replace(/[<>&"']/g,c=>'&#'+c.charCodeAt(0)+';');
 const fmt=x=>Number(x).toLocaleString('pt-BR',{maximumFractionDigits:1});
 const root=()=>document.getElementById('rareList');
 const valid=()=>typeof state!=='undefined'&&state.initialized&&typeof ascReady!=='undefined'&&ascReady&&sbClient&&!Vigilia.stop();
 const rpc=async args=>{if(!valid())throw Error('Entre na sua crônica para realizar a prova.');const {data,error}=await sbClient.rpc('rare_trial',{req:args});if(error)throw Error(error.message);return data;};
 function render(){
  const el=root();if(!el||typeof state==='undefined')return;
  if(listingCode!==state.chronicleCode){listing=null;listError='';listingCode=state.chronicleCode;listingAt=0;}
  renderBanner();
  el.innerHTML=RARE_MISSIONS.map((r,i)=>{
   const s=listing?.missions?.find(x=>x.mission===i+1);
   const done=s?.status==='claimed'||(!s&&state.completedRare.includes(r.id));
   const status=done?'claimed':s?.status|| (Mundo.day()<r.day?'future':'checking');
   const open=['available','active','failed',...outcomes].includes(status);
   const deadline=s?.available_until?'<p class="rare-deadline">Até '+esc(new Date(s.available_until).toLocaleString('pt-BR',{timeZone:'America/Sao_Paulo'}))+' (Brasília)</p>':'';
   const memory=s?.narrative_choice!=null?'<p class="rare-memory-note">'+esc(consequences[i][s.narrative_choice])+'</p>':'';
   return '<article class="mission-card rare-card '+(done?'done':'')+'"><div class="mission-meta"><span>'+Mundo.age(r.day)+' anos · '+durations[i]+' s</span><span class="pts-badge">Até '+fmt(r.pts/10)+' Áureos</span></div><h3>'+esc(r.title)+'</h3><strong class="rare-challenge-name">'+names[i]+'</strong><p>'+esc(r.focus)+'</p><small class="rare-status">'+(labels[status]||'Consulte a convocação')+'</small>'+deadline+memory+(open?'<button type="button" class="secondary" data-rare-open="'+(i+1)+'">'+(status==='available'?'Ler convocação':status==='active'?'Retomar prova':'Ver resultado')+'</button>':'')+'</article>';
  }).join('');
  if(!listing||!listing.enabled)el.insertAdjacentHTML('beforeend','<div class="rare-note" role="status">'+(listing?.enabled===false?'As novas provas aguardam a abertura do Arauto.':(listError?'<p>Não foi possível consultar as convocações. '+esc(listError)+'</p>':'<p>Consultando o Arauto…</p>')+'<button type="button" class="secondary" data-rare-refresh>Consultar convocações</button>')+'</div>');
 }
 function renderBanner(){
  const box=document.getElementById('rareAlert'),title=document.getElementById('rareAlertTitle'),desc=document.getElementById('rareAlertBody');if(!box||!title||!desc)return;
  const button=document.getElementById('rareAlertAction');
  box.classList.remove('visible');if(button){button.hidden=true;delete button.dataset.rareOpen;}
  if(!state.initialized||Mundo.day()>Mundo.rules.journey||state.isEternal||state.isDivo)return;
  const active=listing?.missions?.find(m=>m.status==='available'||m.status==='active');
  if(active){const r=RARE_MISSIONS[active.mission-1];if(!r)return;box.classList.add('visible');title.textContent=active.status==='active'?'Missão Rara em andamento: '+r.title:'Missão Rara disponível: '+r.title;desc.textContent=active.available_until?'Convocação até '+new Date(active.available_until).toLocaleString('pt-BR',{timeZone:'America/Sao_Paulo'})+' (Brasília).':'Leia a convocação do Arauto.';if(button){button.hidden=false;button.dataset.rareOpen=String(active.mission);button.textContent=active.status==='active'?'Retomar prova':'Ler convocação';}return;}
  const d=listing?.lifeDay??Mundo.day();const upcoming=RARE_MISSIONS.find((r,i)=>!state.completedRare.includes(r.id)&&[1,3].includes(r.day-d)&&(!listing||listing.missions?.[i]?.status==='future'));
  if(upcoming){box.classList.add('visible');title.textContent='Missão Rara aos '+Mundo.age(upcoming.day)+' anos: '+upcoming.title;desc.textContent='Foco previsto: '+upcoming.focus;return;}
  if(!listing&&RARE_MISSIONS.some(r=>r.day===d&&!state.completedRare.includes(r.id))){box.classList.add('visible');title.textContent='Convocação a verificar';desc.textContent=listError?'Não foi possível verificar a disponibilidade. Tente novamente.':'Consultando o Arauto…';if(button){button.hidden=false;button.textContent='Consultar convocações';}}
 }
 async function refresh(force=false){
  if(!valid()||loadingList||(!force&&Date.now()-listingAt<20000))return;
  loadingList=true;const code=state.chronicleCode;
  try{const data=await rpc({op:'list'});if(code!==state.chronicleCode)return;listing=data;listingCode=code;listingAt=Date.now();listError='';render();}
  catch(e){if(code!==state.chronicleCode)return;listing=null;listingAt=Date.now();listError=e.message||'Falha de conexão';render();if(force)showToast('Arauto · '+listError);}
  finally{loadingList=false;}
 }
 function setup(){
  modal=document.createElement('dialog');modal.className='rare-dialog';modal.setAttribute('aria-labelledby','rare-title');modal.innerHTML='<div class="rare-header"><h2 id="rare-title"></h2><button class="secondary" type="button" data-rare-close aria-label="Fechar">✕</button></div><div id="rare-body"></div>';
  document.body.append(modal);
  modal.addEventListener('cancel',e=>{e.preventDefault();close();});
  modal.addEventListener('click',e=>{
   const b=e.target.closest('button');if(!b||b.disabled)return;
   if(b.hasAttribute('data-rare-close'))close();
   else if(b.hasAttribute('data-rare-start'))start();
   else if(b.hasAttribute('data-rare-claim'))claim();
   else if(b.hasAttribute('data-rare-check'))fetchState('status');
   else if(b.hasAttribute('data-rare-submit'))submitDeduction();
   else if(b.dataset.choice!=null)act(Number(b.dataset.choice));
  });
  root()?.addEventListener('click',e=>{const b=e.target.closest('button');if(b?.dataset.rareOpen)open(Number(b.dataset.rareOpen));else if(b?.hasAttribute('data-rare-refresh'))refresh(true);});
 }
 function body(html){modal.querySelector('#rare-body').innerHTML=html;}
 function open(n){
  if(!valid())return showToast('Conecte sua crônica.');
  if(!modal)setup();mission=n;view=null;selected=null;
  modal.querySelector('#rare-title').textContent=RARE_MISSIONS[n-1].title;
  if(!modal.open)modal.showModal();
  const s=listing?.missions?.find(x=>x.mission===n)?.status;
  if(s==='available'){
   body('<p class="rare-narration">O Arauto convoca você para '+names[n-1]+'. Sua determinação será posta à prova.</p><h3>Como jogar</h3><p>'+instructions[n-1]+'</p><div class="rare-notice"><strong>'+durations[n-1]+' segundos</strong> · Uma tentativa oficial. O tempo só começa quando você confirmar.</div><button class="gold-btn" type="button" data-rare-start>Iniciar prova</button>');
  }else fetchState('status');
 }
 function close(){
  clearTimeout(revealTimer);clearInterval(timer);modal?.close();view=null;refresh(true);
 }
 function remaining(){return Math.max(0,view.deadline-(Date.now()+offset));}
 function tick(){
  if(!view||view.outcome!=='active'||!modal?.open)return;
  let left=remaining(),el=modal.querySelector('[data-rare-clock]');
  if(el)el.textContent=(left/1000).toFixed(1)+' s';
  if(left<=0&&!busy){clearInterval(timer);fetchState('status');}
 }
 function setView(data){
  if(!data.enabled&&data.enabled!==undefined){body('<p>As provas ainda não foram abertas.</p>');return;}
  view=data;offset=Number(data.now)-Date.now();clearTimeout(revealTimer);clearInterval(timer);renderView();
  if(view.outcome==='active'){timer=setInterval(tick,100);tick();}
 }
 async function fetchState(op,extra={}){
  if(busy||!modal?.open)return;
  busy=true;const m=mission,code=state.chronicleCode;
  modal.querySelectorAll('button:not([data-rare-close])').forEach(b=>b.disabled=true);
  try{const data=await rpc({op,mission:m,...extra});if(!modal.open||mission!==m||state.chronicleCode!==code)return;setView(data);}
  catch(e){if(modal.open&&mission===m){if(view)renderView();else body('<p>'+esc(e.message)+'</p><button class="secondary" data-rare-check>Consultar tentativa</button>');showToast('Arauto · '+e.message);}}
  finally{busy=false;}
 }
 async function start(){
  if(busy)return;
  busy=true;
  try{if(!await pushChronicleToCloud())throw Error('Sincronize a crônica antes de iniciar.');}
  catch(e){showToast(e.message);return;}
  finally{busy=false;}
  await fetchState('start');
 }
 const btn=(choice,content,disabled=false,style='')=>'<button type="button" class="rare-choice secondary" data-choice="'+choice+'" '+(disabled?'disabled':'')+(style?' style="'+style+'"':'')+'>'+content+'</button>';
 const rune=n=>'<span class="rare-rune" aria-label="Runa '+(n+1)+'">'+glyphs[n]+'</span>';
 const piece=n=>'<span class="rare-piece" style="transform:rotate('+((n%4)*90)+'deg)" aria-label="Peça '+(n+1)+'">'+glyphs[Math.floor(n/4)]+'</span>';
 function header(){
  return '<div class="rare-hud"><strong>'+names[mission-1]+'</strong><span data-rare-clock></span><span>'+ (mission<=3?'Acertos: '+view.score:mission===4?'Movimentos: '+view.turn+'/22':mission===5?'Turno: '+(view.turn+1)+'/16':'Solução única')+'</span></div>';
 }
 function renderView(){
  const v=view,g=v.game;
  if(v.outcome!=='active'){
   clearInterval(timer);
   const success=outcomes.includes(v.outcome);
   body('<div class="rare-result"><h3>'+ (success?labels[v.outcome]:'A prova chegou ao fim')+'</h3><p>'+(success?'Você conquistou a relíquia desta jornada.':'Nenhuma nova tentativa oficial será aberta. A jornada continua.')+'</p>'+(success?'<strong>'+fmt(v.reward)+' Áureos</strong><h4>O que guiou sua existência nesta prova?</h4><div class="rare-narrative">'+narrative[mission-1].map((n,i)=>'<label><input type="radio" name="rare-choice-story" value="'+i+'" '+(i===(v.narrative_choice??0)?'checked':'')+(v.narrative_choice!=null?' disabled':'')+'>'+n+'</label>').join('')+'</div><button type="button" data-rare-claim class="gold-btn">Registrar conquista</button>':'')+'</div>');
   return;
  }
  let html=header();
  switch(mission){
   case 1:{
    html+='<p class="rare-prompt">Encontre a runa central.</p><div class="rare-wheel"><div class="rare-spokes" style="--rare-speed:'+Math.max(4.5,11-v.score*.9)+'s">'+g.options.map((n,i)=>btn(n,rune(n),false,'--a:'+i*30+'deg')).join('')+'</div><div class="rare-target">'+rune(g.target)+'</div></div>';break;
   }
   case 2:{
    const wait=g.show_until-(Date.now()+offset);
    if(g.reveal&&wait>0){html+='<p class="rare-prompt">Memorize na ordem.</p><div class="rare-memory">'+g.reveal.map(rune).join('')+'</div>';revealTimer=setTimeout(()=>fetchState('status'),Math.max(50,wait+40));}
    else if(wait>0){html+='<p>O Arauto está revelando as runas...</p>';revealTimer=setTimeout(()=>fetchState('status'),wait+50);}
    else if(g.reveal){html+='<p>Preparando resposta...</p>';revealTimer=setTimeout(()=>fetchState('status'),60);}
    else{html+='<p class="rare-prompt">Selecione a posição '+(v.turn<5?v.turn+1:v.turn-4)+' de '+g.length+'.</p><div class="rare-symbol-grid">'+g.options.map(n=>btn(n,rune(n))).join('')+'</div>';}
    break;
   }
   case 3:
    html+='<p class="rare-prompt">Selo de referência · posição '+(v.score+1)+'/9</p><div class="rare-seal">'+g.target.map((n,i)=>'<div class="'+(i<v.score?'placed':i===v.score?'current':'')+'">'+piece(n)+'</div>').join('')+'</div><p>Fragmentos disponíveis</p><div class="rare-fragments">'+g.options.map(n=>btn(n,piece(n),g.used.includes(n))).join('')+'</div>';break;
   case 4:{
    const chars={'.':'·','#':'','S':'◉','K':'⚿','T':'⚠','P':'◈','E':'⇥'};
    html+='<div class="rare-maze">'+g.map.flatMap((row,y)=>Array.from(row,(c,x)=>'<div class="maze-cell '+(c==='#'?'wall':'')+' '+(g.x===x&&g.y===y?'player':'')+'">'+(g.x===x&&g.y===y?'●':c==='K'&&g.key?'·':chars[c])+'</div>')).join('')+'</div><p>⚿ Chave '+(g.key?'obtida':'pendente')+' · ◈ Portal · ⚠ Armadilha · ⇥ Saída</p><div class="rare-directions">'+[0,3,2,1].map(n=>{const dx=[0,1,0,-1][n],dy=[-1,0,1,0][n],c=g.map[g.y+dy]?.[g.x+dx];return btn(n,['↑','→','↓','←'][n],!c||c==='#'||c==='E'&&!g.key);}).join('')+'</div>';break;
   }
   case 5:
    html+='<div class="rare-combat"><div><small>Sua vida</small><strong>'+g.hp+'/14</strong><progress max="14" value="'+g.hp+'"></progress></div><div><small>Guardião</small><strong>'+g.enemy+'/20</strong><progress max="20" value="'+g.enemy+'"></progress></div></div><p>Energia: '+g.energy+'/5</p><div class="rare-notice">O guardião '+['prepara um golpe pesado.','assume a defesa.','canaliza seu poder.'][g.intent]+'</div><div class="rare-actions-grid">'+[btn(0,'Atacar · +1 energia'),btn(1,'Defender · +2 energia'),btn(2,'Contra-atacar · −1',g.energy<1),btn(3,'Especial · −3',g.energy<3)].join('')+'</div>';break;
   case 6:{
    if(!selected)selected={relic:Array(6).fill(''),land:Array(6).fill('')};
    const select=(kind,i,values)=>'<select data-kind="'+kind+'" data-entity="'+i+'" aria-label="'+kind+' de '+entities[i]+'"><option value="">Selecione</option>'+values.map((val,n)=>'<option value="'+n+'" '+(String(selected[kind][i])===String(n)?'selected':'')+'>'+esc(val)+'</option>').join('')+'</select>';
    html+='<details open><summary>Fragmentos do julgamento</summary><p>Ordem das relíquias: '+relics.join(' → ')+'.</p><p>Ordem dos territórios: '+lands.join(' → ')+'.</p><ul class="rare-clues">'+g.clues.map(c=>'<li>'+(c.kind===0?'Relíquias: ':'Territórios: ')+(c.anchor!=null?entities[c.anchor]+' ocupa a primeira posição.':entities[c.after]+' vem imediatamente depois de '+entities[c.before]+'.')+'</li>').join('')+'</ul></details><div class="rare-deduction">'+entities.map((n,i)=>'<div><strong>'+n+'</strong>'+select('relic',i,relics)+select('land',i,lands)+'</div>').join('')+'</div><button type="button" class="gold-btn" data-rare-submit>Enviar julgamento</button>';
    break;
   }
  }
  body(html);
  if(mission===6)modal.querySelectorAll('select[data-kind]').forEach(s=>s.addEventListener('change',()=>{selected[s.dataset.kind][Number(s.dataset.entity)]=s.value;}));
  tick();
 }
 function act(choice){if(view?.outcome==='active')fetchState('act',{turn:view.turn,choice});}
 function submitDeduction(){
  if(!selected||Object.values(selected).some(x=>x.includes('')||new Set(x).size!==6))return showToast('Use cada relíquia e território uma única vez.');
  fetchState('act',{turn:view.turn,relic:selected.relic.map(Number),land:selected.land.map(Number)});
 }
 async function claim(){
  if(busy||!view||!outcomes.includes(view.outcome))return;
  busy=true;const id='r'+mission,r=RARE_MISSIONS[mission-1],value=Number(view.reward);
  modal.querySelector('[data-rare-claim]').disabled=true;
  try{
   const story=Number(modal.querySelector('input[name="rare-choice-story"]:checked')?.value||0);
   const proof=await rpc({op:'claim',mission,choice:story});
   if(!outcomes.includes(proof.outcome)||proof.narrative_choice==null)throw Error('Escolha não confirmada.');
   view=proof;
   if(!state.completedRare.includes(id)){state.completedRare.push(id);state.steps+=Math.round(Number(proof.reward)*10);}
   if(!await pushChronicleToCloud())throw Error('Conquista registrada localmente. Sincronize novamente para confirmar a recompensa.');
   // The narrative choice is persisted by the server; rewards and titles depend on the official result.
   ascCelebrate('rare',r.title,'+'+fmt(value)+' Áureos');showToast('Arauto · '+consequences[mission-1][proof.narrative_choice]+'. Conquista confirmada!');close();renderAll(false);
  }catch(e){showToast(e.message);if(modal?.open)renderView();}
  finally{busy=false;}
 }
 async function reconcileLegacy(){
  if(!valid())return false;
  const code=state.chronicleCode,server=await rpc({op:'list'});
  if(code!==state.chronicleCode||!server.enabled)return false;
  const invalid=RARE_MISSIONS.filter((r,i)=>state.completedRare.includes(r.id)&&!server.missions.some(m=>m.mission===i+1&&(m.status==='claimed'||outcomes.includes(m.status)&&m.narrative_choice!=null)));
  if(!invalid.length)return false;
  // Keep the original draft before removing only claims never validated by the server.
  try{localStorage.setItem('aeterna_rare_legacy_'+code,JSON.stringify({savedAt:Date.now(),completedRare:state.completedRare,steps:state.steps}));}catch{return false;}
  state.completedRare=state.completedRare.filter(id=>!invalid.some(r=>r.id===id));
  state.steps=Math.max(0,state.steps-invalid.reduce((sum,r)=>sum+r.pts,0));
  showToast('Arauto · Uma resposta do formato anterior não foi confirmada. Apenas esse registro local foi ajustado; suas demais conquistas foram preservadas.');
  listing=server;listingAt=Date.now();saveState(false);render();
  return true;
 }
 function init(){if(!modal&&root())setup();const button=document.getElementById('rareAlertAction');button?.addEventListener('click',async()=>{const n=Number(button.dataset.rareOpen);openTab('raras',document.querySelector('#mainNavTabs [onclick*="raras"]'));if(n&&listing?.missions?.some(m=>m.mission===n&&['available','active'].includes(m.status)))open(n);else await refresh(true);});document.addEventListener('aeterna-ready',()=>refresh(true));document.addEventListener('visibilitychange',()=>{if(!document.hidden)refresh(true);});setInterval(()=>{if(!document.hidden)refresh();},20000);}
 document.addEventListener('keydown',e=>{if(modal?.open&&mission===4&&view?.outcome==='active'&&['ArrowUp','ArrowRight','ArrowDown','ArrowLeft'].includes(e.key)){e.preventDefault();const n=['ArrowUp','ArrowRight','ArrowDown','ArrowLeft'].indexOf(e.key);const b=modal.querySelector('[data-choice="'+n+'"]');if(b&&!b.disabled)b.click();}});
 return {render,renderBanner,refresh,init,reconcileLegacy};
})();
RareTrials.init();
