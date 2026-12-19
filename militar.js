// Domínio Militar: leitura privada e regras provenientes do mesmo motor do servidor.
globalThis.Militar=(()=>{
 const root=document.getElementById('militaryPanel');
 let generation=0,visible=false,signalVersion=0,context={enabled:false,battles:[]},actionBusy=false;
 let battleDialog,dialogId,timer,chatChannel,chatGroup,chatMessages=[],chatBusy=false,chatEpoch=0;
 let reports=[],reportsVersion=0,allianceVisible=false,directoryVersion=0,duelNotice;
 const expired=new Set();
 const seen=new Set();
 const fmt=n=>Number(n||0).toLocaleString('pt-BR');
 const esc=x=>String(x??'').replace(/[<>&"']/g,c=>'&#'+c.charCodeAt(0)+';');
 const points=n=>fmt(n)+' pts';
 const line=(label,value)=>'<li>'+esc(label)+': <strong>'+esc(points(value))+'</strong></li>';
 const details=(o,labels)=>Object.entries(labels).map(([k,l])=>line(l,o[k])).join('');
 function render(data){
  const p=data.profile,c=data.rules,a=p.attributes;
  const attr=p.style==='Arcanista'?'Magia':'Força',strength=p.style==='Arcanista'?a.magic:a.strength;
  const labels={base:'Atributos (velocidade equipada incluída)',style:'Bônus do estilo',gear:'Outros equipamentos',runes:'Runas equipadas',legacy:'Poder permanente herdado'};
  const formula=(weights)=>weights[0]+' × '+attr+' + '+weights[1]+' × Velocidade + '+weights[2]+' × Armadura';
  root.innerHTML='<h2>Domínio Militar</h2><p>'+ (data.war_enabled?'Declare ataques no mapa. Consulte os seus pontos e os resultados aqui.':'Combates ainda indisponíveis. Confira os seus pontos de combate.')+'</p>'+
   '<div id="militaryBattleList"></div><div id="duelPreferences"></div><div id="militaryReports"></div>'+
   '<div class="stats-grid">'+[['Ataque pessoal',p.attack],['Defesa pessoal',p.defense],['Defesa do habitat',p.territorial],['Poder para honra',p.power]].map(([name,value])=>'<div class="stat-card"><div class="stat-label">'+esc(name)+'</div><strong>'+esc(points(value))+'</strong></div>').join('')+'</div>'+
   '<h3>Seus atributos · '+esc(p.style)+'</h3><ul>'+line(attr,strength)+line('Velocidade',a.speed)+line('Armadura',a.armor)+'</ul>'+
   '<details open><summary>Como seu ataque é calculado</summary><p>'+esc(formula(c.attack_weights))+'</p><ul>'+details(p.attack_detail,labels)+'</ul><strong>Total: '+esc(points(p.attack))+'</strong></details>'+
   '<details><summary>Como sua defesa é calculada</summary><p>'+esc(formula(c.defense_weights))+'</p><ul>'+details(p.defense_detail,labels)+'</ul><strong>Total: '+esc(points(p.defense))+'</strong></details>'+
   '<details><summary>Como seu habitat se defende</summary><ul>'+details(p.territorial_detail,{natural:'Defesa natural',style:'Especialidade Sentinela',forts:'Estruturas armadas',decor:'Objetos defensivos instalados'})+'</ul><strong>Defesa adicional em saque: '+esc(points(p.territorial))+'</strong><p>Não entra na defesa pessoal nem viaja como reforço.</p></details>'+
   ((p.runes||[]).length?'<h3>Runas equipadas</h3><ul>'+p.runes.map(r=>'<li>'+esc(r.type||'Runa')+' · ataque '+esc(points(r.attack))+' · defesa '+esc(points(r.defense))+'</li>').join('')+'</ul>':'')+
   (Object.keys(p.counters||{}).length?'<h3>Contrapesos</h3><ul>'+Object.entries(p.counters).map(([s,v])=>line('Redução contra '+s,v)).join('')+'</ul>':'')+
   '<h3>Manual de Guerra · combate em pontos</h3>'+
   '<p>O ataque precisa superar a defesa. Um empate favorece o defensor, exceto em duelo consentido, que termina empatado. Não existe sorte no cálculo.</p>'+
   '<p>Reforços entregam '+esc(c.support_pct)+' de cada 100 pontos próprios; o jogo arredonda para baixo. Exemplo: um aliado com 1.000 pontos contribui '+esc(points(Math.floor(1000*c.support_pct/100)))+'. O principal usa todos os pontos. No duelo de alianças, todos os confirmados usam 100 de cada 100 pontos.</p>'+
   '<p>O poder usado para a honra é a média do ataque e defesa pessoal, sem defesa territorial. O defensor deve alcançar '+esc(c.honor_pct)+' de cada 100 pontos comparáveis do atacante; 3 ou 4 ofensores contra 1 também tornam um ataque desonroso. Duelos têm consentimento e não seguem essa regra.</p>'+
   '<p>Bastião reforça defesa pessoal; Sombra reforça ataque; Sentinela reforça defesa de habitat; Arcanista substitui Força por Magia e reforça ataque mágico.</p>'+
   '<p>Contrapesos reduzem apenas pontos pessoais do estilo correspondente, nunca outros estilos nem estruturas. Equipamentos de velocidade já estão dentro da Velocidade. Títulos de Honra e poder geral do ranking não são somados novamente.</p>'+
   '<p><small>Calibração de laboratório · regra '+esc(c.version)+'</small></p>'+
   '<button type="button" data-military-refresh>Atualizar pontos</button>';
  renderBattles();renderReports();renderPreferences();
 }
 async function refresh(){
  if(!visible||!root||!ascReady||Vigilia.stop())return;
  const token=++generation;
  root.textContent='Consultando seus pontos…';
  try{
   const {data,error}=await sbClient.rpc('military_self');
   if(error||!data?.profile||!data?.rules)throw error||Error('Dados indisponíveis');
   if(visible&&token===generation){render(data);}
  }catch{
   if(visible&&token===generation)root.innerHTML='<p>Não foi possível consultar seus pontos.</p><button type="button" data-military-refresh>Tentar novamente</button>';
  }
 }
 const clock=b=>Math.max(0,Math.ceil((Date.parse(b.deadline)-Mundo.now())/1000));
 const isDuel=b=>['duel','alliance_duel'].includes(b.mode);
 const attackDescription=b=>isDuel(b)?b.actor+' desafiou '+b.target:b.actor+(b.grouped?' declarou ataque em grupo':' ataca sozinho')+' contra '+b.target;
 const modeLabel=b=>b.mode==='duel'?'Duelo individual':b.mode==='alliance_duel'?'Duelo de alianças':b.mode==='raid'?'Saque ao habitat':'Ataque pessoal';
 const btn=(op,id,title)=>'<button type="button" data-military-op="'+op+'" data-battle="'+esc(id)+'">'+esc(title)+'</button>';
 function renderBattles(){
  const el=document.getElementById('militaryBattleList');if(!el)return;
  const protection=context.shield_until&&Date.parse(context.shield_until)>Mundo.now();
  const coward=context.coward_until&&Date.parse(context.coward_until)>Mundo.now();
  el.innerHTML=(protection?'<p>Escudo ativo até '+esc(new Date(context.shield_until).toLocaleString('pt-BR'))+'</p>':'')+
   (coward?'<p class="military-coward">Marca da Covardia até '+esc(new Date(context.coward_until).toLocaleString('pt-BR'))+'</p>':'')+
   (context.battles.length?'<h3>Batalhas em preparação</h3>'+context.battles.map(b=>'<article class="info-box"><strong>'+esc(attackDescription(b))+'</strong><p>'+esc(modeLabel(b))+(isDuel(b)?' · '+esc(b.arena)+' · '+(b.accepted?'Aceito':'Aguardando aceite'):'')+' · <span data-military-clock="'+esc(b.id)+'">'+clock(b)+' s</span></p>'+
    (isDuel(b)?(b.can_join&&!globalThis.militaryLocked?btn('duel_join',b.id,b.accepted?'Confirmar participação':'Aceitar duelo'):''):!b.locked&&!globalThis.militaryLocked&&clock(b)>0&&['attack_ally','defense_ally'].includes(b.role)?btn(b.role==='attack_ally'?'attack':'defense',b.id,'Enviar reforço · 15% dos meus pontos'):'')+'</article>').join(''):'');
 }
 function renderReports(){
  const el=document.getElementById('militaryReports');if(!el)return;
  if(!context.enabled&&!reports.length){el.innerHTML='';return;}
  el.innerHTML='<h3>Relatórios de combate</h3>'+ (reports.length?reports.map(b=>{
   const r=b.result||{},a=r.attack_team||{},d=r.defense_team||{},win=r.outcome===b.side;
   const memberList=(team)=>(team.members||[]).map(m=>'<li>'+esc(m.code)+' · '+esc(m.style)+' · '+(isDuel(b)?'Combatente':m.principal?'Principal':'Reforço')+' · '+esc(points(m.points))+'</li>').join('');
   const rows=Object.entries(b.loot||{}).filter(([,x])=>x.taken>0);
   const owned=rows.map(([id,x])=>{
    const share=x.distribution?.[b.participant_code],own=b.side==='attack'?(share?.amount||0):b.participant_code===d.members?.[0]?.code?-x.taken:0;
    return '<li>'+esc(b.labels?.[id]||id)+': '+fmt(x.eligible)+' livres − '+fmt(x.protected)+' protegidos = '+fmt(x.exposed)+' expostos; '+fmt(x.taken)+' saqueados. '+(own>0?'Você recebeu '+fmt(own)+(share.waiting?' ('+fmt(share.waiting)+' aguardando espaço)':''):own<0?'Você perdeu '+fmt(-own):'Sem alteração pessoal')+'.</li>';
   }).join('');
   return '<details><summary>'+esc(b.actor_name+' × '+b.target_name)+' · '+(win?'Vitória':r.outcome==='draw'?'Empate':'Derrota')+' · '+esc(new Date(b.ended_at).toLocaleString('pt-BR'))+'</summary>'+
    '<p>'+esc(modeLabel(b))+(b.arena?' · '+esc(b.arena):'')+' · '+(r.honorable===false?'Desonroso':r.honorable===true?'Honroso':'Duelo consentido')+'</p>'+
    '<h4>Ataque: '+esc(points(r.attack_points))+'</h4><ul>'+memberList(a)+'</ul><p>'+fmt(a.personal)+' pessoais − '+fmt(r.attack_counter_loss)+' de contrapesos = '+fmt(r.attack_points)+' pontos.</p>'+
    '<h4>Defesa: '+esc(points(r.defense_points))+'</h4><ul>'+memberList(d)+'</ul><p>'+fmt(d.personal)+' pessoais − '+fmt(r.defense_counter_loss)+' de contrapesos + '+fmt(d.territorial)+' do habitat = '+fmt(r.defense_points)+' pontos.</p>'+
    (r.honorable!=null?'<p>Honra: defesa comparável '+esc(points(d.power))+'; necessária '+esc(points(r.honor_required_defense_power))+'. '+(r.honor_power_ok?'Poder suficiente.':'Poder insuficiente.')+' '+(r.honor_numbers_ok?'Proporção de participantes válida.':'3 ou 4 contra 1: desonra.')+'</p>':'')+
    (rows.length?'<h4>Espólios</h4><p>Fração aplicada: '+fmt(Number(r.loot_fraction)*100)+' de cada 100 unidades expostas.</p><ul>'+owned+'</ul>':'<p>Nenhum bem saqueado.</p>')+'</details>';
  }).join(''):'<p>Nenhum combate resolvido.</p>');
 }
 async function loadReports(){
  if(!visible||!context.enabled)return;const n=++reportsVersion;
  try{const {data,error}=await sbClient.rpc('military_reports');if(!error&&Array.isArray(data)&&n===reportsVersion){reports=data;renderReports();}}catch{}
 }
 function closeChat(){
  chatEpoch++;chatGroup=null;chatMessages=[];chatBusy=false;
  if(chatChannel){sbClient.removeChannel(chatChannel);chatChannel=null;}
 }
 function drawChat(){
  const list=battleDialog?.querySelector('[data-battle-messages]');if(!list)return;
  list.replaceChildren();
  for(const m of chatMessages.slice(-30)){const item=document.createElement('p');item.textContent=m.sender+': '+m.body;list.append(item);}
  list.scrollTop=list.scrollHeight;
 }
 function acceptRoom(data){
  if(!battleDialog)return;
  const form=battleDialog.querySelector('form');
  if(!data?.group){form.hidden=true;battleDialog.querySelector('[data-battle-chat-status]').textContent='Sem aliança para solicitar reforços.';return;}
  form.hidden=false;battleDialog.querySelector('[data-battle-chat-status]').textContent='Chat privado · '+data.group.name;
  const merged=new Map([...chatMessages,...(data.group.messages||[])].map(x=>[String(x.id),x]));
  chatMessages=[...merged.values()].sort((a,b)=>Number(a.id)-Number(b.id)).slice(-100);drawChat();
  if(chatGroup===data.group.id)return;
  chatGroup=data.group.id;const id=chatGroup,n=chatEpoch;
  chatChannel=sbClient.channel('military-chat-'+id).on('postgres_changes',{event:'INSERT',schema:'public',table:'named_alliance_chat',filter:'alliance_id=eq.'+id},({new:m})=>{
   if(n!==chatEpoch||m.alliance_id!==id||chatMessages.some(x=>String(x.id)===String(m.id)))return;
   chatMessages.push({id:m.id,sender:m.sender_name,body:m.body});drawChat();
  }).subscribe(status=>{if(status==='SUBSCRIBED'&&n===chatEpoch)readChat();});
 }
 async function readChat(){
  const n=chatEpoch;try{const {data,error}=await sbClient.rpc('named_alliance_room',{req:{op:'read'}});if(!error&&n===chatEpoch)acceptRoom(data);}catch{}
 }
 async function sendChat(e){
  e.preventDefault();if(chatBusy||!chatGroup)return;
  const field=e.currentTarget.querySelector('textarea'),body=field.value.trim();if(!body)return;
  const n=chatEpoch;chatBusy=true;
  try{const {data,error}=await sbClient.rpc('named_alliance_room',{req:{op:'send',body}});if(error)throw error;if(n===chatEpoch){field.value='';acceptRoom(data);}}
  catch(e){showToast(e.message==='CHAT_RATE_LIMIT'?'Aguarde três segundos entre mensagens.':'Não foi possível enviar a mensagem.');}
  finally{if(n===chatEpoch)chatBusy=false;}
 }
 function showBattle(b){
  if(dialogId===b.id&&battleDialog){
   if(isDuel(b)){battleDialog.querySelector('[data-duel-state]').textContent=b.accepted?'Duelo aceito. Não pode mais ser cancelado.':'Aguardando aceite.';if(b.accepted)battleDialog.querySelector('[data-military-op="duel_cancel"]')?.remove();}
   return;
  }
  closeBattle();globalThis.militaryLocked=true;dialogId=b.id;
  battleDialog=document.createElement('dialog');battleDialog.className='military-dialog'+(b.role==='defender'&&!isDuel(b)?' military-defender':'');
  battleDialog.setAttribute('aria-label','Batalha em preparação');
  battleDialog.innerHTML='<h2>'+esc(isDuel(b)?modeLabel(b):b.role==='defender'?'ATAQUE A CAMINHO':'Batalha em preparação')+'</h2><p>'+esc(attackDescription(b))+'</p><p>'+esc(isDuel(b)?b.arena:modeLabel(b))+'</p>'+
   '<strong class="military-countdown" data-military-clock="'+esc(b.id)+'">'+clock(b)+' s</strong>'+
   (isDuel(b)?'<p data-duel-state>'+(b.accepted?'Duelo aceito. Não pode mais ser cancelado.':'Aguardando aceite.')+'</p><p>Sem saque, sem alteração de escudo. Apenas poder militar.</p>':'<p>Durante a preparação, você só pode conversar com sua aliança'+(b.role==='attacker'?' ou cancelar o ataque':'')+'.</p>')+
   (isDuel(b)?(b.can_cancel?btn('duel_cancel',b.id,'Cancelar desafio'):''):(b.role==='attacker'?btn('cancel',b.id,'Cancelar ataque'):''))+
   '<p data-battle-chat-status>Consultando aliança…</p><div data-battle-messages aria-live="polite"></div><form hidden><textarea aria-label="Mensagem à aliança" maxlength="300" required placeholder="Peça reforços…"></textarea><button type="submit">Enviar</button></form>';
  battleDialog.addEventListener('cancel',e=>e.preventDefault());
  battleDialog.addEventListener('click',handleBattleButton);
  battleDialog.querySelector('form').addEventListener('submit',sendChat);
  document.body.append(battleDialog);battleDialog.showModal();readChat();
 }
 function closeBattle(){
  if(battleDialog){battleDialog.close();battleDialog.remove();battleDialog=null;}
  dialogId=null;closeChat();
 }
 function tick(){
  clearTimeout(timer);if(!context.battles.length)return;
  for(const b of context.battles){
   const secs=clock(b);
   for(const el of document.querySelectorAll('[data-military-clock]'))if(el.dataset.militaryClock===b.id){el.textContent=secs?secs+' s':'Aguardando resolução';el.classList.toggle('duel-ending',isDuel(b)&&secs>0&&secs<=10);}
   if(!secs&&!expired.has(b.id)){expired.add(b.id);signal();setTimeout(()=>{if(context.battles.some(x=>x.id===b.id))signal();},6000);}
   if(!secs)for(const el of document.querySelectorAll('[data-battle]'))if(el.dataset.battle===b.id)el.disabled=true;
  }
  if(context.battles.some(b=>clock(b)>0))timer=setTimeout(tick,500);
 }
 async function signal(){
  if(!ascReady||Vigilia.stop())return;
  const n=++signalVersion;
  try{
   const {data,error}=await sbClient.rpc('military_context');
   if(error||!data||!Array.isArray(data.battles)||n!==signalVersion)return;
   const was=globalThis.militaryLocked;context=data;
   globalThis.Riquezas?.militaryListen?.(data.enabled===true);
   const locked=data.battles.find(b=>b.locked);
   globalThis.militaryLocked=!!locked;
   if(locked)showBattle(locked);else if(was){closeBattle();showToast('Arauto · Batalha encerrada. Confira o resultado no Domínio Militar.');globalThis.Riquezas?.refresh?.();if(typeof renderAll==='function')renderAll(false);}
   for(const b of data.battles){
    if(seen.has(b.id))continue;seen.add(b.id);
    if(isDuel(b)&&!b.locked)showToast('Arauto · '+attackDescription(b)+'. Confira o desafio no Domínio Militar.');
    else if(b.role==='defense_ally')showToast('Arauto · '+b.target+' está sob ataque. Envie reforços no Domínio Militar.');
    else if(b.role==='attack_ally')showToast('Arauto · '+b.actor+' declarou ataque em grupo. Envie reforços no Domínio Militar.');
   }
   renderBattles();renderPreferences();renderNotice();tick();if(allianceVisible)loadDirectory();if(visible){if(was&&!locked)refresh();loadReports();}
  }catch{}
 }
 async function command(args){
  if(actionBusy)return;actionBusy=true;
  try{await globalThis.militaryCommand(args);showToast(args.duel?({declare:'Desafio lançado.',join:'Participação confirmada.',cancel:'Desafio cancelado.',block:'Preferência salva.',policy:'Política da aliança salva.'}[args.op]):args.op==='cancel'?'Ataque cancelado.':args.op==='reinforce'?'Reforço enviado.':'Ataque declarado.');}
  catch(e){showToast(e?.message==='EM_COMBATE'?'Você já está em combate.':e?.message||'Não foi possível confirmar a ação.');}
  finally{actionBusy=false;await signal();}
 }
 async function declare(p){
  if(!context.enabled||globalThis.militaryLocked||actionBusy)return;
  if(!confirm((p.mode==='raid'?'Saquear o habitat de ':'Atacar ')+p.name+(p.grouped?' em grupo':' sozinho')+'? O ataque começa em 30 segundos. Seu escudo ativo será desativado.'))return;
  return command({op:'declare',target:p.target,mode:p.mode,grouped:p.grouped});
 }
 function handleBattleButton(e){
  const b=e.target.closest('[data-military-op]');if(!b||b.disabled)return;
  const op=b.dataset.militaryOp,id=b.dataset.battle;
  if(op==='duel_join'){if(confirm('Aceitar ou participar deste duelo? Depois do aceite ninguém poderá cancelar.'))command({duel:true,op:'join',battle_id:id});}
  else if(op==='duel_cancel'){if(confirm('Cancelar este desafio?'))command({duel:true,op:'cancel',battle_id:id});}
  else if(op==='cancel'){if(confirm('Cancelar este ataque?'))command({op:'cancel',battle_id:id});}
  else if(confirm('Enviar reforço para esta batalha? Você ficará bloqueado até a resolução.'+(op==='attack'?' Seu escudo será desativado.':'')))command({op:'reinforce',battle_id:id,side:op});
 }
 async function duel(p){
  if(!context.enabled||globalThis.militaryLocked||actionBusy)return;
  if(!confirm('Deseja duelar contra '+p.name+'? '+(p.alliance?'2 minutos':'1 minuto')+' desde o desafio. Sem saque nem perda de escudo.'))return;
  return command({duel:true,op:'declare',...(p.alliance?{alliance:p.alliance}:{target:p.target})});
 }
 function renderPreferences(){
  const el=document.getElementById('duelPreferences');if(!el)return;
  el.innerHTML=context.enabled?'<label><input type="checkbox" data-duel-block '+(context.duel_blocked?'checked':'')+'> Bloquear desafios individuais recebidos</label>':'';
 }
 function renderNotice(){
  const b=context.battles.find(x=>isDuel(x)&&x.can_join&&!x.locked&&clock(x)>0);
  if(!b||globalThis.militaryLocked){duelNotice?.remove();duelNotice=null;return;}
  if(!duelNotice){duelNotice=document.createElement('aside');duelNotice.className='duel-notice';duelNotice.addEventListener('click',handleBattleButton);document.body.append(duelNotice);}
  duelNotice.innerHTML='<strong>'+esc(attackDescription(b))+'</strong><p>'+esc(b.arena)+' · <span data-military-clock="'+esc(b.id)+'">'+clock(b)+' s</span></p>'+btn('duel_join',b.id,b.accepted?'Confirmar participação':'Aceitar duelo');
 }
 async function loadDirectory(){
  const el=document.getElementById('duelAllianceDirectory');if(!el||!allianceVisible||!context.enabled)return;
  const n=++directoryVersion;
  try{const {data,error}=await sbClient.rpc('duel_directory');if(error||n!==directoryVersion||!allianceVisible)return;
   const mine=data.alliances.find(g=>g.mine);
   const policies={any:'Qualquer integrante pode aceitar',leader:'Somente o líder pode aceitar',blocked:'Desafios bloqueados'};
   el.innerHTML='<h3>Todas as Alianças</h3>'+(mine?.leader?'<label>Recebimento de duelos <select data-duel-policy>'+Object.entries(policies).map(([k,v])=>'<option value="'+k+'" '+(mine.policy===k?'selected':'')+'>'+v+'</option>').join('')+'</select></label>':'')+
    (data.alliances.length?data.alliances.map(g=>'<article class="info-box"><strong>'+esc(g.name)+'</strong><p>'+g.members+'/4 · '+esc(policies[g.policy])+(g.mine?' · Sua aliança':'')+'</p>'+
     (!g.mine&&mine?'<button type="button" data-duel-alliance="'+esc(g.id)+'" data-duel-name="'+esc(g.name)+'" '+(g.policy==='blocked'||g.busy||mine.busy?'disabled':'')+'>Duelar</button>':'')+'</article>').join(''):'<p>Nenhuma aliança registrada.</p>');
  }catch{}
 }
 document.addEventListener('click',e=>{
  const solo=e.target.closest('[data-duel-target]'),group=e.target.closest('[data-duel-alliance]');
  if(solo&&!solo.disabled)duel({target:solo.dataset.duelTarget,name:solo.dataset.duelName});
  if(group&&!group.disabled)duel({alliance:group.dataset.duelAlliance,name:group.dataset.duelName});
 });
 document.addEventListener('change',e=>{
  if(e.target.matches('[data-duel-block]'))command({duel:true,op:'block',blocked:e.target.checked});
  if(e.target.matches('[data-duel-policy]'))command({duel:true,op:'policy',policy:e.target.value});
 });
 const style=document.createElement('style');style.textContent='.military-dialog{width:min(92vw,540px);max-height:85vh;overflow:auto;background:#121b2b;color:#f5e7c5;border:1px solid #b99454;border-radius:14px;padding:22px}.military-dialog::backdrop{background:rgba(2,5,12,.84)}.military-defender{border-color:#fb5959;box-shadow:0 0 25px #c53030;animation:military-pulse 1.3s infinite alternate}.military-countdown{display:block;font-size:2.4rem;font-variant-numeric:tabular-nums}.military-dialog textarea{width:100%}.military-dialog [data-battle-messages]{max-height:24vh;overflow:auto}.military-coward{color:#fb8181}.duel-notice{position:fixed;right:14px;bottom:14px;z-index:10000;background:#121b2b;color:#f5e7c5;border:1px solid #b99454;border-radius:12px;padding:14px;max-width:min(360px,90vw)}.duel-ending{color:#ff6262;animation:duel-flash .5s infinite alternate}@keyframes duel-flash{to{opacity:.35}}@keyframes military-pulse{to{box-shadow:0 0 8px #a02020}}@media(prefers-reduced-motion:reduce){.military-defender,.duel-ending{animation:none}}';document.head.append(style);
 document.addEventListener('aeterna-ready',()=>signal(),{once:true});
 document.addEventListener('visibilitychange',()=>{if(!document.hidden&&ascReady)signal();});
 root?.addEventListener('click',e=>{if(e.target.closest('[data-military-refresh]')){refresh();signal();}else handleBattleButton(e);});
 return {signal,declare,duel,enabled:()=>context.enabled,hasAlliance:()=>context.alliance,tab(key){visible=key==='militar';allianceVisible=key==='alianca';if(visible){refresh();signal();}else generation++;if(allianceVisible)signal();}};
})();
