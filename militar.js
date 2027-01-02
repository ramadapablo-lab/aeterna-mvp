// Domínio Militar: leitura privada e regras provenientes do mesmo motor do servidor.
globalThis.Militar=(()=>{
 const root=document.getElementById('militaryPanel');
 let generation=0,visible=false,signalVersion=0,context={enabled:false,battles:[]},actionBusy=false;
 let battleDialog,dialogId,timer,chatChannel,chatGroup,chatMessages=[],chatBusy=false,chatEpoch=0;
 let reports=[],reportsVersion=0,allianceVisible=false,directoryVersion=0,duelNotice,realmVisible=false,rankings=null,rankRequest=0,feed=[],feedRequest=0;
 const expired=new Set();
 const seen=new Set();
 const fmt=n=>Number(n||0).toLocaleString('pt-BR');
 const esc=x=>String(x??'').replace(/[<>&"']/g,c=>'&#'+c.charCodeAt(0)+';');
 const points=n=>fmt(n)+' pts';
 const roman=n=>{n=Math.max(0,Math.floor(Number(n)||0));if(n>3999)return '('+roman(Math.floor(n/1000))+')'+roman(n%1000);let v='';for(const [k,c] of [[1000,'M'],[900,'CM'],[500,'D'],[400,'CD'],[100,'C'],[90,'XC'],[50,'L'],[40,'XL'],[10,'X'],[9,'IX'],[5,'V'],[4,'IV'],[1,'I']])while(n>=k){v+=c;n-=k;}return v;};
 const identity=(n,until)=> (Number(n)>0?' · Selo '+roman(n):'')+(until&&Date.parse(until)>Mundo.now()?' · Marca da Covardia':'');
 const seal=(n,code)=>Number(n)>0&&code?'<button type="button" class="secondary" data-existence-code="'+esc(code)+'">Selo '+roman(n)+'</button>':(Number(n)>0?' · Selo '+roman(n):'');
 async function history(code){
  try{const {data,error}=await sbClient.rpc('existence_history',{code_in:code});if(error||!data?.generation)throw Error();
    const dlg=document.createElement('dialog');dlg.className='military-dialog';dlg.innerHTML='<h3>Selo das Existências · '+roman(data.generation)+'</h3><ol>'+data.history.map(x=>'<li>'+esc(x.name)+' · '+esc(x.people)+' · '+esc(x.style)+' · Era '+esc(x.era)+'</li>').join('')+'</ol><form method="dialog"><button>Fechar</button></form>';document.body.append(dlg);dlg.addEventListener('close',()=>dlg.remove(),{once:true});dlg.showModal();
  }catch{showToast('Histórico indisponível.');}
 }
 function renderExistence(){
  const el=document.getElementById('existenceSeal');if(el)el.innerHTML=seal(context.generation,context.code)+esc(identity(0,context.coward_until));
  const diary=document.getElementById('militaryDiary');if(diary&&context.diary){
    const names={honra:'Ataques honrosos',covardia:'Ataques desonrosos',lealdade:'Apoios enviados',agressividade:'Ataques iniciados',resiliencia:'Defesas solo vencidas'};
    diary.innerHTML='<h3>Conduta militar desta existência</h3><div class="wealth-stats">'+Object.entries(names).map(([k,v])=>'<div><strong>'+fmt(context.diary[k])+'</strong><small>'+esc(v)+'</small></div>').join('')+'</div>'+seal(context.generation,context.code);
  }
 }

 const line=(label,value)=>'<li>'+esc(label)+': <strong>'+esc(points(value))+'</strong></li>';
 const details=(o,labels)=>Object.entries(labels).map(([k,l])=>line(l,o[k])).join('');
 let activeTab='batalhas', lastReportPayload='', protectionTimer, ownProfile=null, ownRules=null;
 const tabs={batalhas:'Batalhas',rankings:'Rankings',regulamento:'Regulamento'};
 function selectTab(key){if(!Object.hasOwn(tabs,key))return;activeTab=key;root.querySelectorAll('[data-military-tab]').forEach(b=>b.setAttribute('aria-selected',String(b.dataset.militaryTab===key)));root.querySelectorAll('[data-military-section]').forEach(e=>e.hidden=e.dataset.militarySection!==key);if(key==='rankings'){if(!rankings)loadRankings();TacticalDuel.ranking(document.getElementById('tacticalRankingPanel'));}}
 function privatePower(p){
  const el=document.getElementById('privateMilitaryPower');if(!el||!p)return;
  const serialized=JSON.stringify(p);if(el.dataset.profile===serialized)return;el.dataset.profile=serialized;const old=el.querySelector('details')?.open;
  const fields=[['Base pela idade','base'],['Estilo','style'],['Equipamentos','gear'],['Runas equipadas','runes'],['Herança','legacy']];
  const speedExtra=p.version==='B2-1'?0:Math.max(0,Number(p.attributes?.speed||0)-Number(p.attributes?.armor||0))*2;const part=(side,k)=>Number(p[side+'_detail']?.[k]||0)+(k==='base'?-speedExtra:k==='gear'?speedExtra:0);
  const t=p.territorial_detail||{};
  el.hidden=false;el.innerHTML='<div class="military-power-summary"><span>Ataque <strong>'+points(p.attack)+'</strong></span><span>Defesa <strong>'+points(p.defense)+'</strong></span><span>Poder pessoal <strong>'+points(p.power)+'</strong></span><span>Defesa territorial <strong>+'+points(p.territorial)+'</strong></span></div><details '+(old?'open':'')+'><summary>Composição do meu poder · privada</summary><table><thead><tr><th>Origem</th><th>Ataque</th><th>Defesa</th></tr></thead><tbody>'+fields.map(([label,k])=>'<tr><td>'+label+'</td><td>'+fmt(part('attack',k))+'</td><td>'+fmt(part('defense',k))+'</td></tr>').join('')+'</tbody></table><p>Defesa territorial: '+fmt(t.natural)+' habitat · '+fmt(t.style)+' estilo · '+fmt(t.forts)+' estruturas · '+fmt(t.decor)+' decoração. '+(p.offensive!=null?'Ataque efetivo: '+points(p.offensive)+' · Defesa pessoal efetiva: '+points(p.defensive)+'. ':p.duel!=null?'Base territorial: '+points(p.raid_base)+' · Duelo: '+points(p.duel)+'. ':'')+'Defesa contra saque: '+points(p.raid_defense??(Number(p.defense)+Number(p.territorial)))+'.</p></details>';
  const legacy=document.getElementById('p1PowerLabel');if(legacy)legacy.hidden=true;
 }
 function renderProtection(){
  const el=document.getElementById('protectionCard');if(!el)return;
  clearTimeout(protectionTimer);const status=el.querySelector('[data-protection-status]'),clock=el.querySelector('[data-protection-clock]');
  const secs=Math.max(0,Math.ceil((Date.parse(context.shield_until||'')-Mundo.now())/1000)||0);
  if(el.dataset.child==='true'){status.textContent='Infância protegida';clock.textContent='Proteção automática';el.dataset.tone='safe';}
  else if(el.dataset.rapture==='true'){status.textContent='Fora dos saques';clock.textContent='Proteção da fase atual';el.dataset.tone='safe';}
  else if(!context.enabled){status.textContent='Consultando proteção…';clock.textContent='';el.dataset.tone='';}
  else if(secs>0){status.textContent='Escudo ativo';clock.textContent=[Math.floor(secs/3600),Math.floor(secs/60)%60,secs%60].map(x=>String(x).padStart(2,'0')).join(':');el.dataset.tone='safe';protectionTimer=setTimeout(renderProtection,500);}
  else{status.textContent='Sem escudo';clock.textContent='Habitat vulnerável';el.dataset.tone='danger';}
 }
 function render(data){
  const p=data.profile,c=data.rules;ownProfile=p;ownRules=c;privatePower(p);lastReportPayload='';
  root.innerHTML='<h2>Domínio Militar</h2><nav class="military-tabs" role="tablist" aria-label="Domínio Militar">'+Object.entries(tabs).map(([k,v])=>'<button type="button" role="tab" data-military-tab="'+k+'" aria-controls="military-section-'+k+'">'+v+'</button>').join('')+'</nav>'+
   '<section role="tabpanel" id="military-section-batalhas" data-military-section="batalhas">'+(!data.war_enabled?'<p>Combates ainda indisponíveis.</p>':'')+'<div id="militaryRewardPanel"></div><div id="militaryBattleList"></div><div id="duelPreferences"></div><div id="militaryReports"></div></section>'+
   '<section role="tabpanel" id="military-section-rankings" data-military-section="rankings"><div id="tacticalRankingPanel"></div><div id="militaryRankingPanel"></div></section>'+
   '<section role="tabpanel" id="military-section-regulamento" data-military-section="regulamento"><div id="warManual">'+ManualGuerra.html(c)+'</div></section>';
  ManualGuerra.bind(root,c);selectTab(activeTab);renderBattles();renderReports();renderPreferences();renderRewards();renderRankings();
 }
 async function refresh(){
  if(!visible||!root||!ascReady||Vigilia.stop())return;
  const token=++generation;
  if(!root.querySelector('[data-military-section]'))root.textContent='Consultando seus pontos…';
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
 const modeLabel=b=>b.mode==='duel'?'Duelo Tático':b.mode==='alliance_duel'?'Duelo de alianças':b.mode==='raid'?'Saque ao habitat':'Ataque pessoal';
 const btn=(op,id,title)=>'<button type="button" data-military-op="'+op+'" data-battle="'+esc(id)+'">'+esc(title)+'</button>';
 function renderBattles(){
  const el=document.getElementById('militaryBattleList');if(!el)return;
  const coward=context.coward_until&&Date.parse(context.coward_until)>Mundo.now();
  el.innerHTML=
   (coward?'<p class="military-coward">Marca da Covardia até '+esc(new Date(context.coward_until).toLocaleString('pt-BR'))+'</p>':'')+
   (context.battles.length?'<h3>Batalhas em preparação</h3>'+context.battles.map(b=>'<article class="info-box"><strong>'+esc(attackDescription(b))+'</strong><p>'+esc(modeLabel(b))+(isDuel(b)?' · '+esc(b.arena)+' · '+(b.accepted?'Aceito':'Aguardando aceite'):'')+' · <span data-military-clock="'+esc(b.id)+'">'+clock(b)+' s</span></p>'+
    (isDuel(b)?(b.can_join&&!globalThis.militaryLocked?btn('duel_join',b.id,b.accepted?'Confirmar participação':'Aceitar duelo')+(b.mode==='duel'&&!b.accepted?btn('duel_decline',b.id,'Recusar'):''):''):!b.locked&&!globalThis.militaryLocked&&clock(b)>0&&['attack_ally','defense_ally'].includes(b.role)?btn(b.role==='attack_ally'?'attack':'defense',b.id,'Enviar reforço · 15% dos meus pontos'):'')+'</article>').join(''):'');
 }
 function renderReports(){
  const el=document.getElementById('militaryReports');if(!el)return;
  if(!context.enabled&&!reports.length){el.innerHTML='';return;}
  const payload=JSON.stringify(reports);if(lastReportPayload===payload)return;lastReportPayload=payload;
  el.innerHTML='<h3>Histórico de batalhas</h3>'+ (reports.length?reports.map(b=>{
   const r=b.result||{};if(r.version==='TACTICAL-1')return TacticalDuel.report(b);const a=r.attack_team||{},d=r.defense_team||{},win=r.outcome===b.side,outcome=win?'Vitória':r.outcome==='draw'?'Empate':'Derrota';
   const avatar=(people,member)=>/^(alvor|nyxel|ametis|solis|zefiro|florael|coralim|rosalia|aquaris|rubion)$/.test(people||'')&&b.mode!=='alliance_duel'?'<img loading="lazy" alt="" src="'+esc(resolvePortrait(member?.portrait_people||people,member?.portrait_tier||2,member?.portrait_variant))+'">':'<span class="military-portrait-fallback" aria-hidden="true">⚔</span>';
   const side=(name,p,role,people,member)=>'<div class="military-report-side">'+avatar(people,member)+'<strong>'+esc(name)+'</strong><small>'+role+'</small><b>'+points(p)+'</b></div>';
   const memberList=(team)=>(team.members||[]).map(m=>'<li>'+esc(m.code)+esc(identity(m.generation))+' · '+esc(m.style)+' · '+(isDuel(b)?'Combatente':m.principal?'Principal':'Reforço')+' · '+esc(points(m.points))+'</li>').join('');
   const rows=Object.entries(b.loot||{}).map(([id,x])=>{
    const share=x.distribution?.[b.participant_code];
    const amount=x.amount??(b.side==='attack'?(share?.amount||0):b.participant_code===d.members?.[0]?.code?-x.taken:0);
    return {id,amount,waiting:x.waiting??share?.waiting??0};
   }).filter(x=>x.amount);
   const owned=rows.map(x=>'<li class="'+(x.amount>0?'wealth-safe':'wealth-risk')+'">'+esc(b.labels?.[x.id]||x.id)+': <strong>'+(x.amount>0?'+':'')+fmt(x.amount)+'</strong>'+(x.waiting?' · '+fmt(x.waiting)+' aguardando espaço':'')+'</li>').join('');
   return '<article class="military-report-card" data-result="'+(win?'win':r.outcome==='draw'?'draw':'loss')+'"><header><strong>'+outcome+'</strong><small>'+esc(new Date(b.ended_at).toLocaleString('pt-BR'))+'</small></header><div class="military-report-duel">'+side(b.actor_name,r.attack_points,'Ataque',b.actor_people,r.attack_team?.members?.[0])+'<span aria-hidden="true">⚔</span>'+side(b.target_name,r.defense_points,'Defesa',b.target_people,r.defense_team?.members?.[0])+'</div><p class="military-margin">Diferença: '+points(Math.abs(Number(r.attack_points)-Number(r.defense_points)))+'</p><p>'+esc(modeLabel(b))+' · '+(r.honorable===false?'Desonroso':r.honorable===true?'Honroso':'Duelo consentido')+'</p><p>'+ (rows.length?rows.map(x=>esc(b.labels?.[x.id]||x.id)+': '+(x.amount>0?'+':'')+fmt(x.amount)).join(' · '):'Nenhum bem saqueado')+' · Insígnias '+fmt(b.reward?.delta||0)+' · Glória '+fmt(b.reward?.gloria||0)+'</p><details><summary class="military-report-button">Ver relatório de batalha</summary>'+
    '<p>'+esc(modeLabel(b))+(b.arena?' · '+esc(b.arena):'')+' · '+(r.honorable===false?'Desonroso':r.honorable===true?'Honroso':'Duelo consentido')+'</p>'+
    '<h4>Ataque: '+esc(points(r.attack_points))+'</h4><ul>'+memberList(a)+'</ul><p>'+fmt(a.personal)+(r.formula==='100+30'?' (100% ataque + 30% defesa)':isDuel(b)&&r.version==='B2-1'?' de duelo':' pessoais')+' − '+fmt(r.attack_counter_loss)+' de contrapesos = '+fmt(r.attack_points)+' pontos.</p>'+
    '<h4>Defesa: '+esc(points(r.defense_points))+'</h4><ul>'+memberList(d)+'</ul><p>'+fmt(d.personal)+(r.formula==='100+30'?' (100% defesa + 30% ataque)':r.version==='B2-1'?(isDuel(b)?' de duelo':b.mode==='raid'?' de defesa base e reforços':' pessoais'):' pessoais')+' − '+fmt(r.defense_counter_loss)+' de contrapesos + '+fmt(d.territorial)+' do habitat = '+fmt(r.defense_points)+' pontos.</p>'+
    (r.honorable!=null?'<p>Honra: defesa comparável '+esc(points(r.honor_defense_power??d.power))+(r.honor_defense_power!=null&&b.mode==='raid'?' ('+fmt(d.power)+' pessoal + '+fmt(d.territorial)+' territorial)':'')+'; necessária '+esc(points(r.honor_required_defense_power))+'. '+(r.honor_power_ok?'Poder suficiente.':'Poder insuficiente.')+' '+(r.honor_numbers_ok?'Proporção de participantes válida.':'3 ou 4 contra 1: desonra.')+'</p>':'')+
    (b.reward?'<p>Insígnias: '+(b.reward.delta>0?'+':'')+fmt(b.reward.delta)+' · Glória: +'+fmt(b.reward.gloria)+'</p>':b.recognition?'<p>Sem recompensa militar: '+esc(({autonomous:'Autônomo não gera pontuação.',draw:'Empate.',dishonorable:'Ataque desonroso.',window:'Adversário já reconhecido nas últimas 6 horas.',recognized:'Participação sem pontuação válida nesta janela.'})[b.recognition.reason]||'Não elegível.')+'</p>':'')+
    (rows.length?'<h4>'+(b.side==='attack'?'Recursos conquistados':'Recursos perdidos')+'</h4><ul class="wealth-loot">'+owned+'</ul>':'<p>Nenhum bem saqueado.</p>')+'</details></article>';
  }).join(''):'<p>Nenhum combate resolvido.</p>');
 }
 async function loadReports(){
  if(!visible||!context.enabled)return;const n=++reportsVersion;
  try{const {data,error}=await sbClient.rpc('military_reports');if(!error&&Array.isArray(data)&&n===reportsVersion){reports=data;renderReports();}}catch{}
 }
 function renderRewards(){
  renderExistence();
  const p=context.rewards,hero=document.getElementById('militaryHero'),el=document.getElementById('militaryRewardPanel');
  if(hero){hero.hidden=!p;if(p)hero.textContent='Insígnias: '+fmt(p.insignias)+' · Glória: '+fmt(p.gloria)+(p.medals?.length?' · '+p.medals.at(-1).name:'');}
  if(!el)return;if(!p){el.replaceChildren();return;}
  el.innerHTML='<div class="stats-grid"><div class="stat-card"><div class="stat-label">Insígnias</div><strong>'+fmt(p.insignias)+'</strong></div><div class="stat-card"><div class="stat-label">Glória</div><strong>'+fmt(p.gloria)+'</strong></div></div>'+
   '<details><summary>Condecorações permanentes</summary><ul>'+ (p.milestones||[]).map(m=>'<li>'+esc(m.name)+' · '+fmt(m.threshold)+' Insígnias'+((p.medals||[]).some(x=>x.threshold===m.threshold)?' · Conquistada':'')+'</li>').join('')+'</ul></details>'+
   '';
 }
 const rankNames={alliance_attack:'Alianças Temíveis',alliance_defense:'Alianças Inabaláveis',player_attack:'Os Mais Letais',player_defense:'Os Implacáveis Guardiões'};
 function renderRankings(){
  const el=document.getElementById('militaryRankingPanel');if(!el)return;
  el.innerHTML='<h3>Rankings militares</h3><button type="button" data-rank-refresh>Atualizar rankings</button>'+Object.entries(rankNames).map(([key,name])=>{
   const rows=rankings?.[key]||[];
   return '<details><summary>'+esc(name)+'</summary>'+(rows.length?'<div style="overflow:auto"><table><thead><tr><th>Posição</th><th>Nome</th><th>Vitórias</th><th>Derrotas</th><th>Batalhas</th><th>Aproveitamento</th></tr></thead><tbody>'+rows.map(r=>'<tr><td>'+fmt(r.position)+'</td><td>'+esc(r.name)+seal(r.generation,r.code)+esc(identity(0,r.coward_until))+(r.historical?' · Histórica':'')+'</td><td>'+fmt(r.wins)+'</td><td>'+fmt(r.losses)+'</td><td>'+fmt(r.battles)+'</td><td>'+fmt(r.success)+'%</td></tr>').join('')+'</tbody></table></div>':'<p>'+(rankings?'Nenhuma batalha reconhecida.':'Consultando ranking…')+'</p>')+'</details>';
  }).join('');
 }
 async function loadRankings(){
  if(!visible||!context.enabled)return;const n=++rankRequest;
  try{const {data,error}=await sbClient.rpc('military_rankings');if(!error&&data&&n===rankRequest){rankings=data;renderRankings();}}catch{}
 }
 function renderFeed(){
  const el=document.getElementById('militaryPublicFeed');if(!el)return;el.hidden=!context.enabled;
  if(!context.enabled)return;el.innerHTML='<h3>Crônicas de guerra</h3>'+ (feed.length?[...feed].sort((a,b)=>Date.parse(b.ended_at)-Date.parse(a.ended_at)).slice(0,10).map(b=>'<p>'+esc(b.mode==='alliance_duel'||b.mode==='duel'?b.actor_name+identity(b.actor_generation,b.coward_until)+' duelou com '+b.target_name+identity(b.target_generation):b.actor_name+identity(b.actor_generation,b.coward_until)+' atacou '+b.target_name+identity(b.target_generation))+' · '+esc(b.outcome==='draw'?'Empate':(b.outcome==='attack'?b.actor_name:b.target_name)+' venceu')+' · '+esc(new Date(b.ended_at).toLocaleString('pt-BR'))+'</p>').join(''):'<p>Nenhum combate registrado.</p>');
 }
 async function loadFeed(){
  if(!realmVisible||!context.enabled)return;const n=++feedRequest;
  try{const {data,error}=await sbClient.rpc('military_public_feed');if(!error&&Array.isArray(data)&&n===feedRequest){feed=data;renderFeed();}}catch{}
 }
 function closeChat(){
  chatEpoch++;chatGroup=null;chatMessages=[];chatBusy=false;
  if(chatChannel){sbClient.removeChannel(chatChannel);chatChannel=null;}
 }
 function drawChat(){
  const list=battleDialog?.querySelector('[data-battle-messages]');if(!list)return;
  list.replaceChildren();
  for(const m of chatMessages.slice(-30)){const item=document.createElement('p');item.textContent=m.sender+identity(m.generation,m.coward_until)+': '+m.body;list.append(item);}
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
   chatMessages.push({id:m.id,sender:m.sender_name,body:m.body,generation:m.generation,coward_until:m.coward_until});drawChat();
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
   if(b.mode==='duel'&&b.accepted){if(chatGroup)closeChat();TacticalDuel.mount(battleDialog,b.id,closeBattle);return;}
   if(isDuel(b)){battleDialog.querySelector('[data-duel-state]').textContent=b.accepted?'Duelo aceito. Não pode mais ser cancelado.':'Aguardando aceite.';if(b.accepted)battleDialog.querySelector('[data-military-op="duel_cancel"]')?.remove();}
   return;
  }
  closeBattle();globalThis.militaryLocked=true;dialogId=b.id;
  battleDialog=document.createElement('dialog');battleDialog.className='military-dialog'+(b.role==='defender'&&!isDuel(b)?' military-defender':'');
  battleDialog.setAttribute('aria-label','Batalha em preparação');
  battleDialog.innerHTML='<h2>'+esc(isDuel(b)?modeLabel(b):b.role==='defender'?'ATAQUE A CAMINHO':'Batalha em preparação')+'</h2><p>'+esc(attackDescription(b))+'</p><p>'+esc(isDuel(b)?b.arena:modeLabel(b))+'</p>'+
   '<strong class="military-countdown" data-military-clock="'+esc(b.id)+'">'+clock(b)+' s</strong>'+
   (isDuel(b)?'<p data-duel-state>'+(b.accepted?'Duelo aceito. Não pode mais ser cancelado.':'Aguardando aceite.')+'</p><p>Sem saque nem alteração de escudo. O duelo individual é tático.</p>':'<p>Durante a preparação, você só pode conversar com sua aliança'+(b.role==='attacker'?' ou cancelar o ataque':'')+'.</p>')+
   (isDuel(b)?(b.can_cancel?btn('duel_cancel',b.id,'Cancelar desafio'):''):(b.role==='attacker'?btn('cancel',b.id,'Cancelar ataque'):''))+
   '<p data-battle-chat-status>Consultando aliança…</p><div data-battle-messages aria-live="polite"></div><form hidden><textarea aria-label="Mensagem à aliança" maxlength="300" required placeholder="Peça reforços…"></textarea><button type="submit">Enviar</button></form>';
  battleDialog.addEventListener('cancel',e=>e.preventDefault());
  battleDialog.addEventListener('click',handleBattleButton);
  battleDialog.querySelector('form').addEventListener('submit',sendChat);
  document.body.append(battleDialog);battleDialog.showModal();if(b.mode==='duel'&&b.accepted)TacticalDuel.mount(battleDialog,b.id,closeBattle);else readChat();
 }
 function closeBattle(){
  TacticalDuel.unmount();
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
   const was=globalThis.militaryLocked;context=data;renderProtection();if(data.profile){ownProfile=data.profile;privatePower(data.profile);}if(data.rules){const first=!ownRules;ownRules=data.rules;if(first)globalThis.aeternaPart1?.render?.();}
   if(data.rewards)Mundo.receiveAmaravati?.(data.rewards,true);
   globalThis.Riquezas?.militaryListen?.(data.enabled===true);
   const locked=data.battles.find(b=>b.locked);
   globalThis.militaryLocked=!!locked;
   if(locked)showBattle(locked);else if(was){if(!TacticalDuel.active())closeBattle();else TacticalDuel.finish();showToast('Arauto · Batalha encerrada. Confira o resultado no Domínio Militar.');globalThis.Riquezas?.refresh?.();if(typeof renderAll==='function')renderAll(false);}
   for(const b of data.battles){
    if(seen.has(b.id))continue;seen.add(b.id);
    if(isDuel(b)&&!b.locked)showToast('Arauto · '+attackDescription(b)+'. Confira o desafio no Domínio Militar.');
    else if(b.role==='defense_ally')showToast('Arauto · '+b.target+' está sob ataque. Envie reforços no Domínio Militar.');
    else if(b.role==='attack_ally')showToast('Arauto · '+b.actor+' declarou ataque em grupo. Envie reforços no Domínio Militar.');
   }
   renderBattles();renderPreferences();renderRewards();renderNotice();tick();if(realmVisible)loadFeed();if(allianceVisible)loadDirectory();if(visible){if(was&&!locked){refresh();loadRankings();}loadReports();if(!rankings)loadRankings();}
  }catch{}
 }
 async function command(args){
  if(actionBusy)return;actionBusy=true;
  try{await globalThis.militaryCommand(args);showToast(args.duel?({declare:'Desafio lançado.',join:'Participação confirmada.',cancel:'Desafio cancelado.',decline:'Desafio recusado.',block:'Preferência salva.',policy:'Política da aliança salva.'}[args.op]):args.op==='cancel'?'Ataque cancelado.':args.op==='reinforce'?'Reforço enviado.':'Ataque declarado.');}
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
  else if(op==='duel_decline'){command({duel:true,op:'decline',battle_id:id});}
  else if(op==='duel_cancel'){if(confirm('Cancelar este desafio?'))command({duel:true,op:'cancel',battle_id:id});}
  else if(op==='cancel'){if(confirm('Cancelar este ataque?'))command({op:'cancel',battle_id:id});}
  else if(confirm('Enviar reforço para esta batalha? Você ficará bloqueado até a resolução.'+(op==='attack'?' Seu escudo será desativado.':'')))command({op:'reinforce',battle_id:id,side:op});
 }
 async function duel(p){
  if(!context.enabled||globalThis.militaryLocked||actionBusy)return;
  if(!confirm('Deseja duelar contra '+p.name+'? '+(p.alliance?'2 minutos':'15 segundos para aceitar, depois 7 rodadas (25 segundos para escolher e 5 para revelar o resultado)')+' desde o desafio. Sem saque nem perda de escudo.'))return;
  return command({duel:true,op:'declare',...(p.alliance?{alliance:p.alliance}:{target:p.target})});
 }
 function renderPreferences(){
  const el=document.getElementById('duelPreferences');if(!el)return;
  el.innerHTML=context.enabled?'<label class="duel-preference-row"><input type="checkbox" data-duel-block '+(context.duel_blocked?'checked':'')+'><span><strong>Bloquear desafios individuais</strong><small>'+(context.duel_blocked?'Desafios bloqueados':'Desafios permitidos')+'</small></span></label>':'';
 }
 function renderNotice(){
  const b=context.battles.find(x=>isDuel(x)&&x.can_join&&!x.locked&&clock(x)>0);
  if(!b||globalThis.militaryLocked){duelNotice?.remove();duelNotice=null;return;}
  if(!duelNotice){duelNotice=document.createElement('aside');duelNotice.className='duel-notice';duelNotice.addEventListener('click',handleBattleButton);document.body.append(duelNotice);}
  duelNotice.innerHTML='<strong>'+esc(attackDescription(b))+'</strong><p>'+esc(b.arena)+' · <span data-military-clock="'+esc(b.id)+'">'+clock(b)+' s</span></p>'+btn('duel_join',b.id,b.accepted?'Confirmar participação':'Aceitar duelo')+(b.mode==='duel'&&!b.accepted?btn('duel_decline',b.id,'Recusar'):'');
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
  const h=e.target.closest('[data-existence-code]');if(h){history(h.dataset.existenceCode);return;}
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
 root?.addEventListener('click',e=>{const tab=e.target.closest('[data-military-tab]');if(tab){selectTab(tab.dataset.militaryTab);return;}if(e.target.closest('[data-military-refresh]')){refresh();signal();}else if(e.target.closest('[data-rank-refresh]'))loadRankings();else handleBattleButton(e);});
 return {signal,declare,duel,identity,renderExistence,renderProtection,profile:()=>ownProfile,rules:()=>ownRules,enabled:()=>context.enabled,hasAlliance:()=>context.alliance,tab(key){visible=key==='militar';allianceVisible=key==='alianca';realmVisible=key==='perfis';if(visible){refresh();signal();loadRankings();}else generation++;if(allianceVisible||realmVisible||key==='diario')signal();}};
})();
