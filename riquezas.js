globalThis.Riquezas=(()=>{
 const root=document.getElementById('wealth'),art=ArteReino,people=Object.keys(art.people);
 const sections={rotas:'routes',estoque:'bag',forja:'forge',mercado:'shop',loja:'store',territorios:'map',habitat:'map',bau:'chest'};
 let pending=false,own=false,habitatTab='overview';
 const collectionBoosts=new Set(['wind','breath','collect_60','collect_180']);
 const productionBoosts=new Set(['produce_10','produce_30','produce_60','produce_180']);
 const recharges=new Set(['recharge_1','recharge_2','recharge_5']);
 const shields=new Set(['small','large','shield_24h','shield_48h']);
 const cats={gear:'Equipamentos',decor:'Decorações',use:'Consumíveis',relic:'Relíquias',aspect:'Aspectos'};
 const slots={attack:'Ofensivo',defense:'Defensivo',speed:'Movimento',focus:'Foco',natural:'Contrapeso natural',choice:'Contrapeso livre',aspect:'Aspecto'};
 const forts=['Baluarte Guardião','Torre da Retaliação','Obelisco da Supressão','Santuário da Concentração','Farol dos Ventos'];
 const rarity=['Comum','Incomum','Raro','Épico','Lendário','Ancestral'];
 let flags={},militaryListening=false,audio,decorPage=0,zoom=1,wanted='',reportId=0;
 let countdownTimer;
 let forgeFilter='gear',forgeSlot='all',bagSlot='all',shopKind='material';
 let view='routes',category='gear',territory='',visit=0,data,me,r,catalog,busy=false,timer,channel,visible=false;
 const esc=x=>String(x??'').replace(/[<>&"']/g,q=>'&#'+q.charCodeAt(0)+';');
 const button=(op,text,args={},disabled=false)=>`<button type="button" class="secondary" data-act="${op}" data-params="${esc(JSON.stringify(args))}" ${disabled?'disabled':''}>${esc(text)}</button>`;
 // Feedback is tied to a confirmed RPC, not to an optimistic click.
 const cooldowns=new Map();
 let actionFeedback=null;
 const actionKey=b=>b.dataset.act+'|'+b.dataset.params;
 const actionCopy={
  discard:['Descartando…','Descartado','Item descartado permanentemente: '],
  craft:['Iniciando…','Iniciado','Fabricação iniciada: '],
  recycle:['Desmontando…','Desmontado','Equipamento desmontado: '],
  collect:['Enviando…','Enviado','Carroça(s) enviada(s) para coletar '],
  shop:['Comprando…','Comprado','Compra confirmada: '],
  buy:['Comprando…','Comprado','Compra confirmada.'],
  sell:['Anunciando…','Anunciado','Anúncio publicado.'],
  cancel:['Cancelando…','Cancelado','Anúncio cancelado.'],
  use:['Ativando…','Ativado','Item ativado: '],
  place:['Aplicando…','Concluído','Item posicionado: '],
  move:['Trocando…','Trocado','Espaços trocados com sucesso.'],
  home:['Iniciando…','Iniciada','Evolução do habitat iniciada.'],
  depot:['Iniciando…','Iniciada','Ampliação do Armazém iniciada.'],
  fort:['Iniciando…','Iniciada','Construção da defesa iniciada.'],
  arm:['Aplicando…','Concluído','Defesas ativas atualizadas.'],
  scout:['Enviando…','Enviado','Corvo enviado. Relatório em 10 segundos.'],
  invade:['Invadindo…','Concluído','Invasão concluída.'],
  say:['Enviando…','Enviado','Mensagem enviada.'],
  report:['Enviando…','Enviado','Denúncia registrada.'],
  mute:['Silenciando…','Concluído','Jogador silenciado.'],
  unmute:['Aplicando…','Concluído','Jogador reativado.'],
  hide:['Ocultando…','Concluído','Mensagem ocultada.'],
  ban:['Aplicando…','Concluído','Suspensão aplicada.']
 };
 function feedbackMarkup(){
  return '<p id="wealthFeedback" class="wealth-feedback" role="status" aria-live="polite"'+(actionFeedback?' data-tone="'+actionFeedback.tone+'"':' hidden')+'>'+esc(actionFeedback?.text||'')+'</p>';
 }
 function feedback(text,tone){
  actionFeedback={text,tone};
  const el=root.querySelector('#wealthFeedback');
  if(el){el.hidden=false;el.dataset.tone=tone;el.textContent=text;}
 }
 function successText(op,args){
  if(op==='place'&&!args.item)return 'Item retirado com sucesso.';
  const copy=actionCopy[op]?.[2]||'Operação concluída.';
  if(op==='discard')return copy+Number(args.qty||1)+' × '+label(args.item)+'.';
  if(op==='shop')return copy+(Number(args.qty||1)*(catalog[args.item]?.lot||1))+' × '+label(args.item)+'.';
  if(['craft','recycle','collect','use','place'].includes(op))return copy+label(args.item)+'.';
  if(op==='home'||op==='depot')return copy;
  return copy;
 }
 function markCompleted(){
  for(const b of root.querySelectorAll('button[data-act]')){
   const result=cooldowns.get(actionKey(b));
   if(result&&result.until>performance.now()&&!b.dataset.completed){
    b.dataset.completed='true';b.dataset.oldText=b.textContent;b.dataset.oldDisabled=String(b.disabled);
    b.textContent='✓ '+result.label;b.disabled=true;
   }
  }
 }
 function protectRepeat(key,op){
  if(!key)return;
  const result={until:performance.now()+2300,label:actionCopy[op]?.[1]||'Concluído'};
  cooldowns.set(key,result);
  setTimeout(()=>{
   if(cooldowns.get(key)!==result)return;
   cooldowns.delete(key);
   for(const b of root.querySelectorAll('button[data-completed]')){
    if(actionKey(b)!==key)continue;
    b.textContent=b.dataset.oldText;b.disabled=b.dataset.oldDisabled==='true';
    delete b.dataset.completed;delete b.dataset.oldText;delete b.dataset.oldDisabled;
   }
  },2300);
 }
 const grid=html=>'<div class="wg">'+html+'</div>';
 const tile=(title,content)=>'<article class="wealth-card"><h3>'+title+'</h3>'+content+'</article>';
 const time=x=>new Date(x).toLocaleString('pt-BR');
 const select=(field,options)=>'<select aria-label="'+field+'" name="'+field+'">'+options.map(([v,l])=>'<option value="'+esc(v)+'">'+esc(l)+'</option>').join('')+'</select>';
 const number=(key,max)=>`<input type="number" aria-label="${key}" min="1" max="${max}" value="1" name="${key}">`;
 const stock=k=>data.stock?.[k]||[0,0,0];
 const fmt=n=>Number(n||0).toLocaleString('pt-BR');
 const duration=n=>n>=60?Math.floor(n/60)+' h'+(n%60?' '+n%60+' min':''):n+' min';
 const eligible=a=>a.kind==='material'||(a.kind==='decor'&&a.recipe&&a.price==null);
 const protection=()=>Number(militaryRules()?.warehouse_protection?.[me.depot-1]);
 const materials=()=>entries().filter(a=>a.kind==='material'&&stock(a.id).some(Boolean));
 const materialTotal=()=>materials().reduce((n,a)=>n+Number(stock(a.id)[0]),0);
 function warehouse(){
  const pct=protection(),rows=materials();
  return '<article class="hab-upgrade warehouse-summary"><h3>Armazém · nível '+me.depot+'</h3>'+metrics(['Recursos no estoque',fmt(materialTotal())],['Armazenamento','Ilimitado'],['Proteção',Number.isFinite(pct)?pct+'%':'—'])+
  (Number.isFinite(pct)?'<progress aria-label="Proteção contra saque" max="100" value="'+pct+'"></progress>':'')+
  (rows.length?'<div class="wealth-table"><table><thead><tr><th>Recurso</th><th>Estoque</th><th>Livre</th><th>Protegido</th><th>Exposto</th></tr></thead><tbody>'+rows.map(a=>{const [qty,waiting,free]=stock(a.id),safe=Math.ceil(Math.max(0,free)*pct/100);return '<tr><th scope="row">'+esc(label(a.id))+'</th><td>'+fmt(qty)+'</td><td>'+fmt(free)+'</td><td class="wealth-safe">'+(Number.isFinite(pct)?fmt(safe):'—')+'</td><td class="wealth-risk">'+(Number.isFinite(pct)?fmt(Math.max(0,free)-safe):'—')+'</td></tr>';}).join('')+'</tbody></table></div>':'<p>Armazém vazio.</p>')+
  '<small>Todos os recursos recebidos ficam no estoque. Reservas do mercado não entram no saque nem no saldo livre. A proteção não limita o armazenamento.</small>'+
  (me.depot<r.capacity.length&&Number.isFinite(pct)?'<p>Próxima ampliação: '+militaryRules().warehouse_protection[me.depot]+'% de proteção</p>':'')+'</article>';
 }
 const image=(src,symbol,cls='')=>!src.includes('/decoracoes/')||/\/ward_[1-6]\.webp$/.test(src)?'<span class="wa">'+symbol+'</span>':`<span class="wa ${cls}"><img loading="lazy" alt="" src="${src}"><span>${symbol}</span></span>`;
 root.addEventListener('error',e=>{if(e.target.tagName==='IMG')e.target.hidden=true;},true);
 const seaLabels={wood:'Madeira de deriva ancestral',rock:'Calcário marinho',iron:'Minério de ferro abissal',crystal:'Cristal marinho',dust:'Pó de essência',shard:'Fragmento ancestral'};
 const label=(k,species=me?.people)=>species==='aquaris'&&seaLabels[k]?seaLabels[k]:catalog[k]?.label||k;
 const names=['Refúgio','Santuário','Domínio','Domínio Ancestral'];
 let returned=false,evolved=false,lastRenderedView='';
 function visualOf(x,report=false){
  const v=x.visual||{},q=report?(x.resources||{}):Object.fromEntries(Object.entries(data.stock||{}).map(([k,a])=>[k,a[0]]));
  const at=report?Date.parse(x.at)||Mundo.now():Mundo.now();
  const active=t=>!!t&&Date.parse(t)>at;
  const phase=report?(x.portrait_tier||{'Infância':1,'Juventude':2,'Maioridade':3,'Limiar':4,'Arrebatamento':4,'Divo':4,'Etéreo':4}[x.phase]||2):Mundo.tier(data.day);
  const depot=report?x.armazem:me.depot,capacity=v.capacity??r.capacity[depot-1];
  const used=Object.entries(q).filter(([k])=>catalog[k]?.kind==='material').reduce((n,[,a])=>n+Number(a||0),0);
  const ownRaven=data.day>5&&data.day<=Mundo.rules.journey&&r.scouting;
  return {name:report?x.name:(state.playerName||me.nickname),title:report?(x.active_title||titles(x.titles,x.people,x.portrait_variant)):(state.activeTitle||''),phaseTier:phase,portraitVariant:report?x.portrait_variant:state.portraitVariant,
   depot,capacity,used,room:v.room??(capacity-used),carts:v.carts,freeCarts:v.free_carts,materials:q,
   forts:x.forts||[],armed:x.armed||[],gear:Object.entries(q).filter(([k])=>['gear','counter'].includes(catalog[k]?.kind)).reduce((n,[,a])=>n+Number(a||0),0),
   relics:Object.entries(q).filter(([k])=>catalog[k]?.kind==='relic').reduce((n,[,a])=>n+Number(a||0),0),
   ravenReady:v.raven_ready==null?null:(report?v.raven_ready&&x.phase!=='Infância'&&x.phase!=='Arrebatamento':ownRaven&&v.raven_ready),
   alliance:report?x.alliance:v.alliance,shield:active(v.protected_until??(report?x.escudo:me.shield)),aegis:active(report?x.egide:(me.charges>0?me.aegis:null)),damaged:active(v.damaged_until),
   returning:!report&&returned,evolving:!report&&evolved};
 }
 const militaryRules=()=>r?.military_rules||globalThis.Militar?.rules?.();
 const gearBonus=item=>{const c=militaryRules(),style=me.style;if(!c)return [0,0];
    if(!item)return [0,0];
    const effect=item.effect,n=Number(item.value)||0;
    if(c.gear_attack_pct){
     const pct=c.gear_attack_pct[item.people?'racial':'generic']?.[effect];
     if(Number.isFinite(pct)){const attack=Math.floor(n*pct/100);return [attack,n-attack];}
    }
    return c.version==='B2-1'?(effect==='speed'||effect==='focus'?[n/2,n/2]:effect==='attack'?[n,0]:effect==='defense'?[0,n]:[0,0]):effect==='speed'?[n*c.speed_multiplier*c.attack_weights[1],n*c.speed_multiplier*c.defense_weights[1]]:effect==='attack'||effect==='focus'&&style==='Arcanista'?[n*c.gear_multiplier,0]:effect==='defense'||effect==='focus'?[0,n*c.gear_multiplier]:[0,0];
   };
 const itemPoints=a=>{const c=militaryRules();if(!c||!a)return '';
  const v=Number(a.value)||0,fmtPts=n=>(n>0?'+':'')+fmt(n)+' pts';
  if(a.kind==='gear'){
   const [atk,def]=gearBonus(a),[oldAtk,oldDef]=gearBonus(catalog[data.places?.[a.slot]]),da=atk-oldAtk,dd=def-oldDef;
   const points=[atk?fmtPts(atk)+' de ataque pessoal':'',def?fmtPts(def)+' de defesa pessoal':''].filter(Boolean).join(' · ');
   return '<p><strong>'+esc(points||'Sem bônus pessoal')+'</strong>'+(data.places?.[a.slot]&&data.places[a.slot]!==a.id&&(da||dd)?' · Troca: '+[da?fmtPts(da)+' ataque':'',dd?fmtPts(dd)+' defesa':''].filter(Boolean).join(' / '):'')+'</p>';
  }if(a.kind==='counter')return '<p>Reduz '+fmt(v*c.counter_multiplier)+' pontos pessoais de adversários do estilo '+esc(a.effect)+'. Somente o contrapeso mais forte equipado funciona.</p>';
  if(a.kind==='decor')return a.military_defense_points?'<p>Instalado: +'+fmt(a.military_defense_points)+' pontos de defesa territorial.</p>':'';return '';
 };
 const homeBonus=()=>{const c=militaryRules();if(!c||me.home>=4)return '';const i=me.home-1;return '<p>Defesa territorial: +'+(c.habitat_points[i+1]-c.habitat_points[i]+(me.style==='Sentinela'?c.sentinel_points[i+1]-c.sentinel_points[i]:0))+' pts na evolução.</p>';};
 const fortBonus=i=>{const c=militaryRules();if(!c)return '';const n=Number(me.forts[i]||0),values=c.fort_specializations?.[i]||c.fort_points, effect=['defesa territorial','ataque pessoal','contrapeso equipado aplicável','defesa via runa defensiva equipada','ataque e defesa pessoal (metade para cada)'][i];return '<p>'+ (n?values[n-1]:0)+' pts de '+effect+' em saque ao seu habitat'+(n<4?' · Próximo nível: '+values[n]+' pts':'')+'.</p>'+(n<4&&n>=me.home?'<small>Requer habitat nível '+(n+1)+'</small>':'');};
 const title=a=>image(art.item(a),'◈')+esc(label(a.id))+(a.tier?` <em class="tier${a.tier}">${rarity[a.tier-1]}</em>`:'');
 const entries=()=>Object.values(catalog);
 const typeLabel=a=>a.kind==='gear'?'<small class="wealth-kind">'+esc(slots[a.effect]||slots[a.slot]||'Equipamento')+'</small>':'';
 const slotFilter=(op,selected)=>'<div class="wealth-filters" aria-label="Tipo de equipamento">'+Object.entries({all:'Todos',attack:'Ofensivo',defense:'Defensivo',speed:'Movimento',focus:'Foco',...(op==='bagSlot'?{counter:'Contrapeso'}:{})}).map(([id,t])=>button(op,t,{id},selected===id)).join('')+'</div>';
 const metric=(name,value)=>'<div><small>'+esc(name)+'</small><strong>'+esc(value)+'</strong></div>';
 const metrics=(...items)=>'<div class="wealth-metrics">'+items.map(([k,v])=>metric(k,v)).join('')+'</div>';
 const empty=msg=>'<p class="wealth-empty">'+esc(msg)+'</p>';
 const owned=()=>entries().filter(a=>stock(a.id)[0]||stock(a.id)[1]);
 function routes(){
  const free=Math.max(0,data.visual?.free_carts??(r.carts[me.depot-1]-(data.trips||[]).reduce((s,x)=>s+x.carts,0)));
  return metrics(['Carroças livres',free+' / '+(data.visual?.carts??r.carts[me.depot-1])],['Armazenamento','Ilimitado'])+
   (me.collection_boost_until&&Date.parse(me.collection_boost_until)>Mundo.now()?'<p class="wealth-feedback" data-tone="success">Acelerador de Coleta ativo · +50% para todas as carroças · <strong data-collection-countdown></strong></p>':'')+
   (me.caravan_until&&Date.parse(me.caravan_until)>Mundo.now()?`<p>Caravana Extra ativa até ${time(me.caravan_until)} · 2 carroças com velocidade +50%.</p>`:'') +
   '<h3>Coletas em andamento</h3>'+grid((data.trips||[]).map(x=>tile(esc(label(x.item)),metrics(['Carroças',x.carts],['Retorno','+'+fmt(x.amount)])+'<p>Chegada: '+esc(time(x.due))+(x.extra_carts?' · Velocidade +50%':'')+'</p>')).join('')||empty('Nenhuma carroça em rota.'))+'<h3>Rotas disponíveis</h3>'+
   grid(entries().filter(a=>a.minutes).sort((a,b)=>a.minutes-b.minutes).map(a=>tile(title(a),
    metrics(['Duração',duration(a.minutes)],['Por carroça',fmt(Math.round(a.yield*(Number(me.home)+1)/2))])+'<label>Carroças a enviar '+select('qty',Array.from({length:free},(_,i)=>[i+1,(i+1)+' carroça(s)']))+'</label>'+
    button('collect','Enviar',{item:a.id},!free))).join(''))+
   '<h3>Arauto</h3>'+(data.notices||[]).map(x=>'<p>'+time(x.at)+' · '+esc(x.body)+'</p>').join('');
 }
 const glyphs={attack:'⚔',defense:'⬡',speed:'➶',focus:'✧',counter:'◈',decor:'✦',use:'✚',aspect:'✧',relic:'◈',material:'◆'};
 const gearName=a=>label(a.id).replace(/ · (Comum|Incomum|Raro|Épico|Lendário|Ancestral)$/,'').replace(a.people&&label(a.id).endsWith(' · '+art.people[a.people])?' · '+art.people[a.people]:'','');
 const placedCount=id=>Object.values(data.places||{}).filter(x=>x===id).length;
 const isGear=a=>a.kind==='gear'||a.kind==='counter';
 function itemVisual(a){return a.kind==='decor'&&!a.id.startsWith('ward_')?image(art.item(a),glyphs.decor,'forge-image'):'<span class="forge-symbol" aria-hidden="true">'+(glyphs[a.effect]||glyphs[a.kind]||'◈')+'</span>';}
 function equipmentDetails(a){
  if(!a)return '';
  if(a.kind==='gear'){
   const [attack,defense]=gearBonus(a);
   return '<div class="equipment-points">'+(attack?'<div><strong>+'+fmt(attack)+'</strong><span>Pontos de ataque pessoal</span></div>':'')+(defense?'<div><strong>+'+fmt(defense)+'</strong><span>Pontos de defesa pessoal</span></div>':'')+'</div>';
  }
  if(a.kind==='counter')return '<div class="equipment-points"><div><strong>−'+fmt((Number(a.value)||0)*(militaryRules()?.counter_multiplier||1))+'</strong><span>Pontos pessoais de adversários '+esc(a.effect)+'</span></div></div><p class="wealth-kind">Somente o contrapeso mais forte equipado funciona.</p>';
  return itemPoints(a);
 }
 function equipmentCard(a,kind,content,equipped=false){
  return '<article class="forge-item equipment-card" data-tier="'+(a.tier||1)+'"><div class="forge-visual">'+itemVisual(a)+(equipped?'<span class="equipment-equipped">Equipado</span>':'')+'</div><div class="forge-body"><h3>'+esc(gearName(a))+'</h3><small class="wealth-kind">'+esc(kind)+'</small>'+(a.tier?'<small class="forge-rarity">'+esc(rarity[a.tier-1])+'</small>':'')+equipmentDetails(a)+content+'</div></article>';
 }
 function equipmentSlot(slot,title){
  const id=data.places?.[slot],a=catalog[id];
  if(!id)return '';
  if(!a)return tile(esc(title),'<p>'+esc(label(id))+'</p>'+button('place','Retirar',{slot}));
  return equipmentCard(a,title,button('place','Retirar',{slot}),true);
 }
 function inventoryActions(a,free){
    let ops='';
    if(free&&(a.slot||a.kind==='aspect'))ops+=button('place','Equipar',{item:a.id,slot:a.slot||'aspect'},!free);
    if(free&&a.kind==='counter'){if(militaryRules()?.version==='B2-1')ops+=button('place','Equipar contrapeso',{item:a.id,slot:'choice'},!free);else for(const slot of ['natural','choice'])ops+=button('place',slots[slot],{item:a.id,slot},!free||!r.weakness[me.style]);}
    if(free&&a.kind==='gear')ops+=button('recycle','Desmontar · 40%',{item:a.id},!free);
    if(['decor','aspect','use'].includes(a.kind)&&free>0&&!(a.id==='seal'&&me.seal))ops+='<div class="discard-row">'+'<label>Quantidade a descartar<input type="number" name="discardQty" min="1" max="'+free+'" placeholder="1–'+free+'"></label>'+button('discard','Descartar',{item:a.id})+'</div>';
    if(a.kind==='use'&&(shields.has(a.id)||collectionBoosts.has(a.id)||productionBoosts.has(a.id)))ops+=(free>1?number('qty',Math.min(free,100)):'')+button('use',shields.has(a.id)?'Ativar escudo':'Ativar acelerador global',{item:a.id},!free||!r.shop);
    else if(a.kind==='use'&&recharges.has(a.id))ops+='<p>Máximo de 5 cargas. Não consome se não houver espaço.</p>'+button('use','Recuperar '+a.value+' carga(s)',{item:a.id},!free||!r.shop);
    else if(a.kind==='use')ops+=button('use','Ativar',{item:a.id},!free||(!r.war&&!(a.id==='caravan'||a.id==='cloak'&&r.scouting))||(a.id==='caravan'&&Date.parse(me.caravan_until)>Mundo.now()));

    return ops;
 }
 function bag(inHabitat=false){
  const active=Object.entries(slots).filter(([slot])=>slot!=='aspect'&&(militaryRules()?.version!=='B2-1'||slot!=='natural'||data.places?.natural));
  const named=active.map(([slot,t])=>[slot,slot==='choice'&&militaryRules()?.version==='B2-1'?'Contrapeso':t]);
  const used=named.filter(([slot])=>data.places?.[slot]),emptySlots=named.filter(([slot])=>!data.places?.[slot]);
  const vacancies=emptySlots.length?'<article class="wealth-card equipment-vacancies"><h3>Espaços disponíveis</h3>'+emptySlots.map(([,t])=>'<div><span>'+esc(t)+'</span><small>Livre</small></div>').join('')+'</article>':'';
  const rows=entries().filter(a=>isGear(a)&&(stock(a.id)[0]-placedCount(a.id)>0||stock(a.id)[1]>0)&&(bagSlot==='all'||(bagSlot==='counter'?a.kind==='counter':a.kind==='gear'&&a.effect===bagSlot)));
  return '<h3>Equipamentos em uso · '+used.length+'/'+named.length+'</h3>'+(inHabitat?habitatEquipment(named):'<div class="forge-grid equipment-grid">'+used.map(([slot,t])=>equipmentSlot(slot,t)).join('')+vacancies+'</div>')+'<h3>Equipamentos na reserva</h3>'+slotFilter('bagSlot',bagSlot)+'<div class="forge-grid equipment-grid">'+(rows.map(a=>{
    const [qty,waiting,free]=stock(a.id),reserved=Math.max(0,qty-placedCount(a.id)-free);
    const detail='<p class="equipment-stock">'+fmt(free)+' disponível(is) na reserva'+(reserved?' · '+fmt(reserved)+' reservado(s)':'')+(waiting?' · '+fmt(waiting)+' aguardando espaço':'')+'</p>';
    return equipmentCard(a,a.kind==='counter'?'Contrapeso':slots[a.effect]||slots[a.slot]||'Equipamento',detail+inventoryActions(a,free));
  }).join('')||empty('Nenhum equipamento disponível nesta categoria.'))+'</div>';
 }
 function chest(){
  const chestCats={use:'Consumíveis',decor:'Decorações',relic:'Relíquias',aspect:'Aspectos'};
  if(!Object.hasOwn(chestCats,category))category='use';
  const nav='<div class="wealth-filters" aria-label="Categoria do Baú">'+Object.entries(chestCats).map(([id,t])=>button('category',t,{id},category===id)).join('')+'</div>';
  const rows=entries().filter(a=>a.kind===category&&(stock(a.id)[0]||stock(a.id)[1]));
  return nav+grid(rows.map(a=>{
   const [qty,waiting,free]=stock(a.id),placed=placedCount(a.id);
   return tile(title(a),'<p>'+fmt(free)+' disponível(is)'+(placed?' · '+fmt(placed)+' instalado(s)':'')+(waiting?' · '+fmt(waiting)+' aguardando espaço':'')+'</p>'+ (a.kind==='use'?'<p>'+esc(itemDescription(a))+'</p>':'')+itemPoints(a)+inventoryActions(a,free)+(a.kind==='aspect'&&placed?button('place','Retirar',{slot:'aspect'}):''));
  }).join('')||empty('Nenhum item nesta categoria do Baú.'));
 }
 const jobs=()=>data.production||[];
 const producing=(kind,key)=>jobs().some(x=>x.kind===kind&&x.job_key===String(key));
 const minutes=(kind,level)=>r.production_times?.[kind]?.[level-1]||0;
 const baseTime=(kind,level)=>minutes(kind,level)?' · '+duration(minutes(kind,level)):'';
 const productionLabel=j=>j.kind==='craft'?label(j.item):j.kind==='home'?'Habitat · nível '+j.target:j.kind==='depot'?'Armazém · nível '+j.target:forts[Number(j.job_key)-1]+' · nível '+j.target;
 function productionStatus(){
  const active=me.production_boost_until&&Date.parse(me.production_boost_until)>Mundo.now();
  const queue=jobs().filter(j=>view==='forge'?j.kind==='craft':j.kind!=='craft');
  return (active?'<p class="wealth-feedback" data-tone="success">Acelerador de Produção ativo · +50% de velocidade · <strong data-production-countdown="'+esc(me.production_boost_until)+'"></strong></p>':'')+
   (queue.length?'<h3>Em produção</h3>'+queue.map(j=>'<p>'+esc(productionLabel(j))+' · <strong data-production-countdown="'+esc(j.due)+'"></strong></p>').join(''):'');
 }
 function forge(){
  const filters={gear:'Equipamentos',people:'Do meu povo',counter:'Contrapesos',decor:'Decorações'};
  const modern=militaryRules()?.version==='B2-1';
  const nav=modern?'<div class="forge-filters">'+Object.entries(filters).map(([id,t])=>button('forgeFilter',t,{id},forgeFilter===id)).join('')+'</div>':'';
  const visibleItems=entries().filter(a=>a.recipe&&(!modern||!['gear','people'].includes(forgeFilter)||forgeSlot==='all'||a.effect===forgeSlot)&&(modern?(forgeFilter==='gear'?a.kind==='gear'&&!a.people:forgeFilter==='people'?a.kind==='gear'&&a.people===me.people:forgeFilter==='counter'?a.kind==='counter':a.kind==='decor'&&!a.people):!a.people&&a.kind!=='counter')).sort((a,b)=>(a.tier||1)-(b.tier||1)||a.id.localeCompare(b.id));
  const glyph={attack:'⚔',defense:'⬡',speed:'➶',focus:'✧',counter:'◈',decor:'✦'};
  const resourceGlyph={wood:'▥',rock:'◆',iron:'⬢',dust:'✦',crystal:'◇',shard:'◈'};
  const fmt=n=>Number(n).toLocaleString('pt-BR');
  return productionStatus()+nav+(modern&&['gear','people'].includes(forgeFilter)?slotFilter('forgeSlot',forgeSlot):'')+'<div class="forge-grid">'+visibleItems.map(a=>{
   const cost=Object.entries(a.recipe),pending=producing('craft',a.id),tier=a.tier||1;
   const name=label(a.id).replace(/ · (Comum|Incomum|Raro|Épico|Lendário|Ancestral)$/,'');
   const points=typeLabel(a)+itemPoints(a);
   const picture=a.kind==='decor'&&!a.id.startsWith('ward_')?image(art.item(a),glyph.decor,'forge-image'):'<span class="forge-symbol" aria-hidden="true">'+(glyph[a.effect]||glyph[a.kind]||'◈')+'</span>';
   return '<article class="forge-item" data-tier="'+tier+'"><div class="forge-visual">'+picture+'</div><div class="forge-body"><small class="forge-rarity">'+esc(rarity[tier-1]||rarity[0])+'</small><h3>'+esc(name)+'</h3><div class="forge-benefit">'+points+'</div><ul class="forge-cost">'+cost.map(([k,v])=>'<li class="'+(stock(k)[2]>=v?'enough':'missing')+'"><span aria-hidden="true">'+(resourceGlyph[k]||'◆')+'</span><span>'+esc(label(k))+'</span><strong>'+fmt(v)+'</strong></li>').join('')+'</ul><small class="forge-time">◷ '+duration(minutes(['gear','counter'].includes(a.kind)&&r.production_times?.equipment?'equipment':'craft',tier))+'</small>'+button('craft',pending?'Em produção':'Fabricar',{item:a.id},pending||cost.some(([k,v])=>stock(k)[2]<v))+'</div></article>';
  }).join('')+'</div>';
 }
 function market(){
  if(!r.market)return '<p>Negociações aguardam aprovação da economia.</p>';
  return '<h3>Vender · imposto de 5% na conclusão</h3>'+grid(owned().filter(a=>a.tradable&&stock(a.id)[2]).map(a=>tile(title(a),
    '<label>Quantidade '+number('qty',stock(a.id)[2])+'</label><label>Áureos por unidade '+number('price',2147483647)+'</label>'+button('sell','Anunciar por 48 h',{item:a.id}))).join(''))+
    '<h3>Anúncios</h3>'+grid((data.orders||[]).map(o=>tile(title(catalog[o.item]),`<p>${o.qty} × ${o.price} Áureos · até ${time(o.expires)}</p>`+
     (o.h===me.id?button('cancel','Cancelar',{id:o.id}):'<label>Quantidade '+number('qty',o.qty)+'</label>'+button('buy','Comprar',{id:o.id})))).join(''));
 }
 const itemDescription=a=>({produce_10:'Toda a produção +50% de velocidade por 10 min',produce_30:'Toda a produção +50% de velocidade por 30 min',produce_60:'Toda a produção +50% de velocidade por 1 hora',produce_180:'Toda a produção +50% de velocidade por 3 horas',recharge_1:'Recupera 1 carga de atividade',recharge_2:'Recupera 2 cargas de atividade',recharge_5:'Recupera 5 cargas de atividade',wind:'Todas as carroças +50% de velocidade por 10 min',breath:'Todas as carroças +50% de velocidade por 30 min',collect_60:'Todas as carroças +50% de velocidade por 1 hora',collect_180:'Todas as carroças +50% de velocidade por 3 horas',caravan:'2 carroças adicionais, 50% mais rápidas, por 24 h',small:'6 h de proteção acumulável',large:'12 h de proteção acumulável',shield_24h:'24 h de proteção acumulável',shield_48h:'48 h de proteção acumulável',aegis:'12 h ou 6 ataques',cloak:'Oculta seu habitat do Corvo por 12 h'})[a.id]|| (a.kind==='material'?'Lote de '+a.lot+' unidades':a.kind==='decor'?'Decoração para seu habitat':a.kind==='aspect'?'Personalização do habitat':'Item consumível');
 function shop(){
  const groups=[['Materiais','material'],['Decorações e personalização','decor'],['Consumíveis','use']];

  const goods=groups.filter(([,kind])=>kind===shopKind).map(([name,kind])=>'<h3>'+name+'</h3><div class="forge-grid market-grid">'+entries().filter(a=>a.price&&(a.kind===kind||kind==='decor'&&a.kind==='aspect')).map(a=>{
   const blocked=a.id==='aegis'&&!r.war;
   const max=a.kind==='material'?Math.max(0,Math.min(100,Math.floor(me.gold/a.price))):1;
   return '<article class="forge-item market-card" data-tier="'+(a.tier||1)+'"><div class="forge-visual">'+itemVisual(a)+'</div><div class="forge-body"><h3>'+esc(label(a.id))+'</h3>'+(a.tier?'<small class="forge-rarity">'+esc(rarity[a.tier-1])+'</small>':'')+'<p>'+esc(itemDescription(a))+'</p>'+itemPoints(a)+'<p class="market-price"><strong>'+Mundo.fmt(a.price)+' Áureos</strong> · '+(a.kind==='material'?'por lote':'por unidade')+'</p>'+ (a.kind==='material'?'<label>Lotes '+(max?select('qty',Array.from({length:max},(_,i)=>[i+1,String(i+1)])):select('qty',[[0,'Indisponível']]).replace('<select','<select disabled'))+'</label><p data-shop-total data-item="'+esc(a.id)+'">'+(max?a.lot:'0')+' unidades · '+Mundo.fmt(max?a.price:0)+' Áureos</p>':'')+
    button('shop',blocked?'Aguarda invasões':me.gold<a.price?'Saldo insuficiente':max<1?'Saldo insuficiente':'Comprar',{item:a.id},!r.shop||a.price<50||me.gold<a.price||max<1||blocked)+'</div></article>';
  }).join('')+'</div>').join('');
  return '<p>Mercado oficial · use seus Áureos conquistados no jogo.</p>'+metrics(['Saldo em Áureos',Mundo.fmt(me.gold)],['Armazenamento','Ilimitado'])+'<div class="wealth-filters">'+groups.map(([name,kind])=>button('shopKind',name,{id:kind},shopKind===kind)).join('')+'</div>'+goods;
 }
 let mpSyncBusy=false,mpSyncTimer,mpPollCount=0;
 let mpAvailable=null,mpChecking=false,mpBusy=false,mpOrder=new URLSearchParams(location.search).get('mp_order')||sessionStorage.getItem('aeterna.mp.order')||'',mpMessage='';
 async function syncPayments(poll=false){
  if(mpSyncBusy||document.hidden||typeof ascReady==='undefined'||!ascReady||!state?.initialized)return;
  mpSyncBusy=true;clearTimeout(mpSyncTimer);
  try{
   const {data:{session}}=await sbClient.auth.getSession();if(!session?.access_token)return;
   const response=await fetch('/api/mp/reconcile',{method:'POST',headers:{Authorization:'Bearer '+session.access_token,'Content-Type':'application/json'},body:JSON.stringify({order:mpOrder||null})});
   if(!response.ok)throw Error('Consulta pendente');
   const result=await response.json(),total=(result.credits||[]).reduce((sum,x)=>sum+Number(x.gold||0),0),giftCount=(result.credits||[]).reduce((sum,x)=>sum+(Array.isArray(x.gifts)?x.gifts.length:0),0);
   if(total>0){
    await Mundo.sync(true);Mundo.showPurchaseCredit(total);
    mpMessage=Mundo.fmt(total)+' Áureos creditados!'+(giftCount?' '+giftCount+' item(ns) recebido(s).':'');if(giftCount)showToast('Bônus da compra recebido! Confira o Baú e o Estoque.');
    await request();
   }
   if(mpOrder&&!result.pending){mpOrder='';sessionStorage.removeItem('aeterna.mp.order');const u=new URL(location.href);u.searchParams.delete('mp_order');history.replaceState(null,'',u);}
   if(result.pending&&mpOrder&&mpPollCount<5){mpPollCount++;mpSyncTimer=setTimeout(()=>syncPayments(true),65000);}
  }catch{if(mpOrder&&mpPollCount<5){mpPollCount++;mpSyncTimer=setTimeout(()=>syncPayments(true),65000);}}
  finally{mpSyncBusy=false;}
 }
 const giftLabel=id=>({small:'Escudo Comum · 6 h',large:'Escudo Raro · 12 h',attack_2:'Crista de Impacto · Incomum (+100 ataque)',attack_3:'Crista de Impacto · Raro (+200 ataque)'})[id]||label(id);
 const packGifts=p=>Array.isArray(p.gifts)&&p.gifts.length?'<ul class="wealth-pack-gifts">'+p.gifts.map(id=>'<li>1 × '+esc(giftLabel(id))+'</li>').join('')+'</ul>':'';
 function store(){
  const packs=(r.aureos_packs||[]).filter(p=>Number(p.brl)<=100);
  if(mpAvailable===null&&!mpChecking){
   mpChecking=true;queueMicrotask(async()=>{
    try{const {data:{session}}=await sbClient.auth.getSession();if(!session?.access_token)throw Error('Sessão inválida');
     const response=await fetch('/api/mp/create-preference',{headers:{Authorization:'Bearer '+session.access_token}});
     mpAvailable=response.ok&&(await response.json()).available===true;
    }catch{mpAvailable=false;}
    finally{mpChecking=false;if(view==='store'&&visible)render();}
   });
  }
  return '<section class="wealth-payments" aria-label="Formas de pagamento"><strong>Formas de pagamento</strong><div class="wealth-payment-options"><span>Saldo Mercado Pago</span><span>Cartões de crédito, débito ou pré-pago</span><span>Pix</span><span>Boleto</span></div><small>Conforme disponibilidade no checkout. Os Áureos são creditados após a confirmação do pagamento.</small></section>'+
    '<h3>Pacotes de Áureos</h3>'+
    (mpAvailable?'':mpAvailable===null?'<p role="status">Consultando disponibilidade da Loja…</p>':'<p role="status">Compras temporariamente indisponíveis.</p>')+
    (mpMessage?'<p role="status">'+esc(mpMessage)+'</p>':'')+
    '<div class="wg wealth-pack-grid">'+packs.sort((a,b)=>Number(a.brl)-Number(b.brl)).map(p=>tile(esc(p.name),'<p class="wealth-pack-gold"><strong>'+Mundo.fmt(p.gold)+' Áureos</strong></p><p class="wealth-pack-price">R$ '+Number(p.brl).toFixed(2).replace('.',',')+'</p><p class="wealth-pack-bonus">'+(p.bonus?'+'+Number(p.bonus)+'% de bônus':'')+'</p>'+packGifts(p)+(mpAvailable?button('mpBuy','Comprar',{pack:String(p.gold)},mpBusy):''))).join('')+'</div>';
 }
 async function mpCheckout(op,p,b){
  if(mpBusy)return;
  if(op==='mpBuy'){
   const pack=(r.aureos_packs||[]).find(x=>String(x.gold)===p.pack&&Number(x.brl)<=100);
   if(!pack||!window.confirm('Comprar '+Mundo.fmt(pack.gold)+' Áureos por R$ '+Number(pack.brl).toFixed(2).replace('.',',')+(pack.gifts?.length?' e receber '+pack.gifts.map(giftLabel).join(' + '):'')+'? Você será direcionado ao pagamento seguro.'))return;
  }
  mpBusy=true;b.disabled=true;mpMessage=''; 
  try{
   const {data:{session}}=await sbClient.auth.getSession();
   if(!session?.access_token)throw Error('Entre novamente na sua conta.');
   const response=await fetch('/api/mp/create-preference'+(op==='mpStatus'?'?order='+encodeURIComponent(mpOrder):''),{
    method:op==='mpStatus'?'GET':'POST',headers:{Authorization:'Bearer '+session.access_token,'Content-Type':'application/json'},...(op==='mpBuy'?{body:JSON.stringify({pack:p.pack})}:{})
   });
   const result=await response.json();
   if(!response.ok)throw Error(result.error||'Pagamento indisponível.');
   if(op==='mpBuy'){
    mpOrder=result.order;sessionStorage.setItem('aeterna.mp.order',mpOrder);location.assign(result.init_point);return;
   }
   mpMessage=result.status==='credited'?'Pagamento confirmado! '+Mundo.fmt(result.gold)+' Áureos creditados.':result.status==='review'?'Pagamento em revisão. Guarde o comprovante e contate o suporte.':'Aguardando confirmação do pagamento.';
   if(result.status==='credited'){showToast(mpMessage);await request();}
  }catch(e){mpMessage=e.message||'Não foi possível consultar o pagamento.';showToast(mpMessage);}
  finally{mpBusy=false;if(view==='store'&&visible)render();}
 }
 const regions={alvor:[21,21,'❄','Cristais opalinos'],nyxel:[40,18,'☾','Florestas sombrias'],ametis:[59,20,'◆','Montanhas ametistas'],solis:[67,38,'☀','Terras solares'],zefiro:[71,61,'≋','Falésias dos ventos'],florael:[22,44,'♣','Floresta ancestral'],coralim:[20,71,'▲','Terras vulcânicas'],rosalia:[40,76,'✿','Jardins floridos'],rubion:[55,72,'♦','Montanhas rubras'],aquaris:[86,47,'≈','Reino oceânico']};
 const rel={self:'Você',ally:'Aliado',rival:'Rival',neutral:'Neutro',protected:'Infância protegida'};
 const titles=(ids,people,gender)=>(Array.isArray(ids)?ids:[]).filter(id=>/^[a-z]+_honor_[1-7]$/.test(id)).map(id=>globalThis.HonorTitles?.nameFor(id,people||id.split('_honor_')[0],gender)||'').filter(Boolean).join(', ');
 function roman(n){
  n=Math.max(0,Math.floor(Number(n)||0));if(n>3999)return '('+roman(Math.floor(n/1000))+')'+roman(n%1000);
  let out='';for(const [v,k] of [[1000,'M'],[900,'CM'],[500,'D'],[400,'CD'],[100,'C'],[90,'XC'],[50,'L'],[40,'XL'],[10,'X'],[9,'IX'],[5,'V'],[4,'IV'],[1,'I']])while(n>=v){out+=k;n-=v;}return out;
 }
 const seal=t=>t.generation>0&&t.code?button('existences','Selo das Existências · '+roman(t.generation),{code:t.code}):'';
 async function showExistences(code){
  try{
   const {data,error}=await sbClient.rpc('existence_history',{code_in:code});
   if(error||!data?.generation)throw error||Error('Histórico indisponível');
   const dlg=document.createElement('dialog');dlg.innerHTML='<h3>Selo das Existências · '+esc(roman(data.generation))+'</h3><ol>'+data.history.map(x=>'<li>'+esc(x.name)+' · '+esc(art.people[x.people]||x.people)+' · '+esc(x.style)+' · Era '+esc(x.era)+'</li>').join('')+'</ol><form method="dialog"><button>Fechar</button></form>';
   document.body.append(dlg);dlg.addEventListener('close',()=>dlg.remove(),{once:true});dlg.showModal();
  }catch{showToast('Não foi possível consultar o histórico de existências.');}
 }
 function publicCard(t){
  return '<div class="map-profile"><span class="map-dot '+esc(t.relation)+'"></span><strong>'+esc(t.name)+'</strong> <span class="realm-presence-badge '+(t.online===true?'online':'offline')+'"><i aria-hidden="true"></i>'+(t.online===true?'Online':'Offline')+'</span>'+seal(t)+'<p>'+esc(t.style)+' · '+esc(t.phase)+' · Poder '+Number(t.power).toLocaleString('pt-BR')+'</p><p>'+ (t.alliance_name?esc(t.alliance_name):typeof t.alliance==='string'&&t.alliance?esc(t.alliance):t.alliance?'Com aliança':'Sem aliança')+(t.shield_active?' · Escudo ativo':'')+(t.active_title?' · '+esc(t.active_title):'')+'</p>'+(t.coward_until&&Date.parse(t.coward_until)>Mundo.now()?'<p class="military-coward">Marca da Covardia</p>':'')+'</div>';
 }
 function reportCard(b){
  const x=b.report;if(!x)return '<div class="raven-flight">◈ Corvo em voo · relatório disponível em instantes '+button('closeReport','Fechar')+'</div>';
  if(x.oculto)return '<p>O Manto do Ocultamento protege este habitat. Nenhum dado privado foi revelado.</p>'+button('closeReport','Fechar relatório');
  if(!x.home){
   const target=(data.people||[]).find(p=>p.id===b.target);
   const list=(o,format)=>Object.entries(o||{}).map(([k,v])=>'<li>'+format(k,v)+'</li>').join('')||'<li>Nenhum registrado</li>';
   const timed=v=>v&&Number.isFinite(Date.parse(v))?esc(time(v)):'Inativo';
   const modern=['exposto','equipado','defesas','escudo','égide'].some(k=>Object.hasOwn(x,k));
   const heading='<article class="raven-report"><div class="raven-heading"><h3>Relatório do Corvo · '+esc(time(b.arrival))+'</h3>'+button('closeReport','Fechar relatório')+'</div><p>Disponível até '+esc(time(Date.parse(b.arrival)+86400000))+'</p>'+(target?'<p><strong>'+esc(target.name)+'</strong> · '+esc(art.people[target.people]||target.people)+'</p>':'');
   if(!modern)return heading+'<p>Este registro não contém os dados da espionagem. Envie outro Corvo após a recarga.</p></article>';
   return heading+'<h3>Recursos expostos</h3><ul>'+list(x.exposto,(k,v)=>esc(label(k,target?.people))+': '+fmt(v))+'</ul>'+
    '<h3>Equipamentos</h3><ul>'+list(x.equipado,(k,v)=>esc(slots[k]||k)+': '+esc(label(v,target?.people)))+'</ul>'+
    '<h3>Defesas ativas</h3><ul>'+list(x.defesas,(k,v)=>esc(forts[Number(k)-1]||k)+' · nível '+esc(v))+'</ul>'+
    '<p>Escudo: '+timed(x.escudo)+' · Égide: '+timed(x['égide'])+'</p></article>';
  }
  const places=x.places||{}, count=r.slots[x.home-1];
  const list=(o,filter=()=>true)=>Object.entries(o||{}).filter(([k,v])=>filter(k,v)).map(([k,v])=>'<li>'+esc(label(k,x.people))+': '+esc(v)+'</li>').join('')||'<li>Nenhum</li>';
  return '<article class="raven-report"><div class="raven-heading"><h3>Relatório do Corvo · '+esc(time(x.at||b.arrival))+'</h3>'+button('closeReport','Fechar relatório')+'</div><p>Disponível até '+esc(time(Date.parse(b.arrival)+86400000))+'</p>'+publicCard(x)+
   '<p>Idade: '+esc(x.years??'—')+' anos · Nível '+esc(x.level??'—')+'</p>'+
   '<h3>Habitat · nível '+x.home+'</h3>'+Array.from({length:Math.ceil(count/8)},(_,i)=>Habitat.scene(x.people,x.home,places,i,false,i===0?visualOf(x,true):null)).join('')+
   '<p>Armazém · nível '+x.armazem+'</p><h3>Recursos e estoque</h3><ul>'+list(x.resources)+'</ul>'+
   '<h3>Equipamentos e decorações</h3><ul>'+Object.entries(places).map(([k,v])=>'<li>'+esc(slots[k]||k)+': '+esc(label(v,x.people))+'</li>').join('')+'</ul>'+
   '<h3>Defesas e proteção</h3><p>'+esc((x.forts||[]).slice(0,5).map((n,i)=>forts[i]+': '+n+((x.armed||[]).includes(i+1)?' (ativa)':'')).join(' · '))+'</p>'+
   '<p>Escudo '+esc(x.escudo?time(x.escudo):'inativo')+' · Égide '+esc(x.egide?time(x.egide):'inativa')+'</p>'+
   (Object.keys(x.attributes||{}).length?'<h3>Atributos</h3><ul>'+list(x.attributes)+'</ul>':'')+'</article>';
 }
 function map(){
  const residents=data.people||[];
  if(!own){
   const target=residents.find(x=>x.id===visit);
   const archive=(data.birds||[]).filter(x=>x.report&&Date.parse(x.arrival)+86400000>Mundo.now());
   const toolbar='<div class="map-tools">'+button('region','Mapa Global')+button('archive','Relatórios do Corvo')+button('zoom','−',{delta:-.25},zoom<=1)+button('zoom','+',{delta:.25},zoom>=2.5)+'</div>';
   if(territory==='archive'){
    const b=archive.find(x=>x.id===reportId);
    return toolbar+'<h3>Relatórios do Corvo</h3><p>Os registros expiram após 24 horas.</p>'+archive.map(x=>button('archive',(x.report.name||(residents.find(p=>p.id===x.target)?.name)||'Relatório do Corvo')+' · '+time(x.arrival),{id:x.id})).join('')+(b?reportCard(b):archive.length?'':'<p>Nenhum relatório registrado.</p>');
   }
   if(target){
    const active=(data.birds||[]).find(x=>Date.parse(x.ready)>Mundo.now());
    const reports=(data.birds||[]).filter(x=>x.target===target.id&&Date.parse(x.arrival)+86400000>Mundo.now());
    const opened=reports.find(x=>x.id===reportId);
    const phaseBlocked=data.day<=5||data.day>Mundo.rules.journey||target.relation==='ally'||target.relation==='protected';
    const blocked=!r.scouting||phaseBlocked;
    return toolbar+button('region','Voltar a '+art.people[territory],{key:territory})+publicCard(target)+
      (target.id===me.id?'<p>Consulte Meu Habitat para administrar seu território.</p>':button('scout',active?(!active.report?'Corvo em voo':'Corvo em recarga até '+time(active.ready)):'Enviar Corvo · gratuito',{id:target.id},!!active||blocked))+
      (globalThis.Militar?.enabled?.()&&target.id!==me.id&&target.relation!=='ally'&&target.duel_eligible?button('duel',target.duel_blocked?'Duelos bloqueados':'Duelar',{target:target.id,name:target.name},target.duel_blocked):'')+
      (r.military_enabled&&globalThis.Militar?.enabled?.()&&target.id!==me.id&&!phaseBlocked?'<div class="aetBar">'+[['attack',false,'Atacar '+target.name],['raid',false,'Saquear habitat'],['attack',true,'Ataque em grupo'],['raid',true,'Saque em grupo']].map(([mode,grouped,title])=>button('military',title,{target:target.id,name:target.name,mode,grouped})).join('')+'</div>':'')+
      (blocked?'<p>Espionagem indisponível nesta fase ou relação.</p>':'')+reports.filter(x=>x.report).map(x=>button('openReport','Relatório · '+time(x.arrival),{id:x.id})).join('')+(opened?reportCard(opened):'');
   }
   if(territory==='amaravati')return toolbar+'<h3>Amaravati</h3><img class="map-city" src="./cenario_amaravati.webp" alt="Amaravati"><p>A cidade sagrada no coração de Aeterna.</p>';
   if(territory){
    const list=residents.filter(x=>x.people===territory).sort((a,b)=>a.name.localeCompare(b.name));
    return toolbar+'<h3>'+esc(art.people[territory])+' · '+esc(regions[territory]?.[3])+'</h3>'+grid(list.map(x=>'<article>'+publicCard(x)+button('visit','Consultar jogador',{id:x.id})+'</article>').join('')||'<p>Território sem habitantes.</p>');
   }
   return toolbar+'<div class="map-scroll" tabindex="0" aria-label="Mapa Global: deslize para explorar"><div class="aeterna-map" style="width:'+zoom*100+'%"><img src="./assets/riquezas/mapa-global.webp" alt="Mapa ilustrado de Aeterna" draggable="false">'+
    Object.entries(regions).map(([key,[x,y,symbol,desc]])=>'<button class="map-pin" style="left:'+x+'%;top:'+y+'%" data-act="region" data-params="'+esc(JSON.stringify({key}))+'" title="'+esc(desc)+'"><span>'+symbol+'</span>'+esc(art.people[key])+'<small>'+residents.filter(p=>p.people===key).length+' habitantes</small></button>').join('')+
    '<button class="map-pin capital" style="left:47%;top:46%" data-act="region" data-params="'+esc(JSON.stringify({key:'amaravati'}))+'"><span>♜</span>Amaravati</button></div></div><div class="map-legend">'+Object.entries(rel).map(([k,v])=>'<span><i class="map-dot '+k+'"></i>'+v+'</span>').join('')+'</div>';
  }
  return myHabitat();
 }
 const habTabs={overview:['♜','Visão geral'],warehouse:['▤','Armazém'],equipment:['⚔','Equipamentos'],runes:['✧','Runas'],defenses:['⬡','Defesas'],chest:['◆','Baú'],achievements:['✦','Conquistas']};
 function habitatEquipment(named){
  const slotCard=([slot,t])=>equipmentSlot(slot,t)||tile(esc(t),'<span class="hab-empty-slot" aria-hidden="true">'+(glyphs[slot]||'◇')+'</span><p>Espaço livre</p>');
  const portrait=globalThis.getCreaturePortraitPath?.({creatureId:me.people,portraitVariant:state.portraitVariant,phaseTier:Mundo.tier(data.day)})||'./juv_'+me.people+'.jpg';
  const primary=named.filter(([slot])=>['attack','defense','speed','focus'].includes(slot));
  return '<div class="hab-equipment-layout"><div class="hab-equipment-side">'+primary.filter(([slot])=>['attack','speed'].includes(slot)).map(slotCard).join('')+'</div><figure class="hab-avatar"><img src="'+esc(portrait)+'" alt="'+esc(me.nickname)+'" loading="lazy"><figcaption>'+esc(me.nickname)+' · '+esc(me.style)+'</figcaption></figure><div class="hab-equipment-side">'+primary.filter(([slot])=>['defense','focus'].includes(slot)).map(slotCard).join('')+'</div></div>'+grid(named.filter(([slot])=>!primary.some(([k])=>k===slot)).map(slotCard).join(''));
 }
 function habitatOverview(){
  const target=(data.people||[]).find(x=>x.id===me.id);
  const costs=Object.entries(r.home_recipes?.[me.home+1]||{rock:r.home_cost?.[me.home]});
  return metrics(['Habitat',names[me.home-1]],['Nível',me.home],['Poder',target?.power==null?'—':fmt(target.power)])+seal(me)+productionStatus()+
   (me.home<4?'<article class="hab-upgrade"><h3>Evoluir para '+names[me.home]+'</h3><div class="hab-cost">'+costs.map(([k,v])=>'<span class="'+(stock(k)[2]>=v?'enough':'missing')+'">'+esc(label(k))+' <strong>'+fmt(stock(k)[2])+'/'+fmt(v)+'</strong></span>').join('')+'</div>'+homeBonus()+button('home',producing('home','home')?'Em evolução':'Evoluir habitat'+baseTime('home',me.home+1),{},producing('home','home')||costs.some(([k,v])=>stock(k)[2]<v))+'</article>':'');
 }
 function habitatWarehouse(){
  const cost=Object.entries(r.depot_recipes?.[me.depot+1]||{wood:r.store_cost?.[me.depot]});
  return warehouse()+productionStatus()+(me.depot<r.capacity.length?'<article class="hab-upgrade"><h3>Ampliar Armazém</h3><div class="hab-cost">'+cost.map(([k,v])=>'<span class="'+(stock(k)[2]>=v?'enough':'missing')+'">'+esc(label(k))+' <strong>'+fmt(stock(k)[2])+'/'+fmt(v)+'</strong></span>').join('')+'</div>'+button('depot',producing('depot','depot')?'Em ampliação':'Ampliar Armazém'+baseTime('depot',me.depot+1),{},producing('depot','depot')||cost.some(([k,v])=>stock(k)[2]<v))+'</article>':'');
 }
 function habitatDefenses(){
  return productionStatus()+'<p>Defesas ativas: '+esc((me.armed||[]).map(i=>forts[i-1]).join(' · ')||'Nenhuma')+'</p><p>'+[['Escudo',me.shield],['Manto',me.cloak],['Égide · '+me.charges+' ataques',me.charges&&me.aegis]].filter(([,until])=>until&&Date.parse(until)>Mundo.now()).map(([name,until])=>esc(name+' até '+time(until))).join(' · ')+'</p>'+grid(forts.map((f,i)=>tile('<span class="forge-symbol">'+['⬡','⚔','◈','✧','➶'][i]+'</span> '+f+' · Nível '+(me.forts[i]||0),
    fortBonus(i)+((me.forts[i]||0)<4?button('fort',producing('fort',i+1)?'Em construção':'Construir · '+r.defense_cost[(me.forts[i]||0)]+' '+label('rock')+baseTime('fort',(me.forts[i]||0)+1),{qty:i+1},producing('fort',i+1)||(me.forts[i]||0)>=me.home||stock('rock')[2]<r.defense_cost[(me.forts[i]||0)]):'')+
    (me.forts[i]?button('arm',me.armed.includes(i+1)?'Desativar':'Ativar',{qty:i+1}):'<small>Não construída</small>'))).join(''));
 }
 function habitatDecor(){
  const places=data.places||{},count=r.slots[me.home-1],decor=owned().filter(x=>x.kind==='decor'&&stock(x.id)[2]).map(x=>[x.id,x.label]);
  if(!decor.length&&!Object.keys(places).some(k=>/^d[0-9]+$/.test(k)))return '';
  return '<h3>Decorações instaladas e espaços</h3>'+grid(Array.from({length:count},(_,i)=>{
   const slot='d'+(i+1),k=places[slot];let ops='';
   if(decor.length)ops+='<label>Decoração '+select('item',decor)+'</label>'+button('place',k?'Substituir':'Posicionar',{slot});
   if(k)ops+=button('place','Retirar',{slot,item:null})+'<label>Mover para '+select('qty',Array.from({length:count},(_,j)=>[j+1,'Espaço '+(j+1)+(places['d'+(j+1)]?' · ocupado':' · livre')]).filter(([j])=>j!==i+1))+'</label>'+button('move','Mover / trocar',{id:i+1},count<2);
   return tile('Espaço '+(i+1)+' · '+(k?(catalog[k]?title(catalog[k]):esc(label(k))):'Livre'),ops);
  }).join(''));
 }
 function myHabitat(){
  const [icon,name]=habTabs[habitatTab],hero=art.home(me.people,me.home),goal=Mundo.amaravati?.()||{};
  const content={overview:habitatOverview,warehouse:habitatWarehouse,equipment:()=>bag(true),runes:()=>'<div id="habitatRuneInventory"></div>',defenses:habitatDefenses,chest:()=>chest()+(category==='decor'?habitatDecor():'')+'<h3>Baú da Crônica</h3><div id="habitatChronicleChest"></div>',achievements:()=>metrics(['Insígnias militares',goal.insignias==null?'—':fmt(goal.insignias)],['Títulos conquistados',state.unlockedTitles?.length||0],['Título ativo',state.activeTitle||'Nenhum'])+'<div id="habitatHonorsList" class="two-col"></div>'};
  return '<nav class="hab-tabs" aria-label="Seções do meu Habitat">'+Object.entries(habTabs).map(([id,[sym,label]])=>'<button type="button" class="secondary" data-act="habitatTab" data-params="'+esc(JSON.stringify({id}))+'" aria-pressed="'+(id===habitatTab)+'"><span aria-hidden="true">'+sym+'</span>'+label+'</button>').join('')+'</nav>'+
   '<header class="hab-hero" data-theme="'+habitatTab+'" style="--hab-art:url(&quot;'+esc(hero)+'&quot;)"><span class="hab-hero-icon" aria-hidden="true">'+icon+'</span><div><small>'+esc(me.nickname)+' · '+esc(art.people[me.people]||me.people)+'</small><h3>'+name+'</h3></div></header><div class="hab-content">'+content[habitatTab]()+'</div>';
 }
 function chat(){
  if(!r.chat||data.day<=5)return '<p>Voz do Reino indisponível durante a Infância ou enquanto aguarda liberação.</p>';
  return tile('Canal global','<input aria-label="Mensagem" name="body" maxlength="250" placeholder="Até 250 caracteres">'+button('say','Enviar'))+
   (data.muted||[]).map(id=>button('unmute','Ouvir #'+id,{id})).join('')+
   (data.messages||[]).slice().reverse().map(x=>tile(esc(x.nickname)+' · '+time(x.at),'<p>'+esc(x.body)+'</p>'+
    button('report','Denunciar',{id:x.id})+button('mute','Silenciar',{id:x.id})+(data.admin?button('hide','Ocultar · '+x.flags+' denúncias',{id:x.id})+button('ban','Suspender 24 h',{id:x.id}):''))).join('');
 }
 function updateCollectionCountdown(){
  clearTimeout(countdownTimer);
  if(!visible||document.hidden)return;
  const elements=[...root.querySelectorAll('[data-production-countdown]')];
  const collect=root.querySelector('[data-collection-countdown]');
  if(collect)elements.push(collect);
  let active=false;
  for(const el of elements){
   const until=el===collect?me.collection_boost_until:el.dataset.productionCountdown;
   const sec=Math.max(0,Math.ceil((Date.parse(until)-Mundo.now())/1000));
   if(!sec){el.textContent='Concluindo…';continue;}
   active=true;
   el.textContent=[Math.floor(sec/3600),Math.floor(sec/60)%60,sec%60].map(v=>String(v).padStart(2,'0')).join(':');
  }
  if(active)countdownTimer=setTimeout(updateCollectionCountdown,1000);
 }
 function render(){
  const draft=root.querySelector('[name=body]'),text=draft?.value,focus=draft===document.activeElement;
  root.innerHTML='<h2>'+(own&&view==='map'?'Meu Habitat':view==='chest'?'Baú de Itens':view==='bag'?'Estoque de Equipamentos':view==='shop'?'Mercado':'A Era das Riquezas')+'</h2><p>'+Mundo.fmt(me.gold)+' Áureos · '+'Armazém: '+fmt(materialTotal())+' recursos'+' · '+(me.seal?'Selo armado':'')+'</p>'+
   feedbackMarkup()+(me.shield&&Date.parse(me.shield)>Mundo.now()?'<p>Escudo ativo até '+esc(time(me.shield))+'</p>':'')+(r.war?button('sound',audio?'Silenciar corvo':'Som do corvo'):'')+
   (data.result?'<p>'+esc(JSON.stringify(data.result))+'</p>':'')+({routes,bag,chest,map,market,forge,shop,store,chat})[view]();
  if(own&&view==='map'){globalThis.aeternaPart1?.renderRunes?.();if(habitatTab==='achievements')globalThis.HonorTitles?.render(state,root.querySelector('#habitatHonorsList'));if(habitatTab==='chest'&&typeof renderChronicleChest==='function'){renderChronicleChest();if(typeof updateChestHighlight==='function')updateChestHighlight();}}
  updateCollectionCountdown();
  markCompleted();
  if(lastRenderedView!==view){root.querySelector('.wg')?.classList.add('aet-grid-enter');lastRenderedView=view;}
  if(text){const field=root.querySelector('[name=body]');if(field){field.value=text;if(focus)field.focus();}}
 }
 async function request(op='read',args={},clicked=null){
  if(busy||!ascReady||Vigilia.stop())return;
  if(op!=='read'&&globalThis.militaryLocked)return;
  busy=true;root.inert=true;root.setAttribute('aria-busy','true');
  const mutating=op!=='read',key=clicked?actionKey(clicked):null,original=clicked?.textContent;
  let confirmed=false;
  if(mutating){
   feedback(actionCopy[op]?.[0]||'Processando…','pending');
   if(clicked){clicked.disabled=true;clicked.textContent=actionCopy[op]?.[0]||'Processando…';}
  }
  try{
   const recharge=op==='use'&&recharges.has(args.item);
   if(recharge){
    await globalThis.redeemActivityRecharge({item:args.item,home:me?.id,rev:me?.revision});
    confirmed=true;
   }
   const res=await sbClient.rpc('riches',{req:{op:recharge?'read':op,view,home:me?.id,rev:me?.revision,init:catalog?'no':'yes',...(recharge?{}:args)}});
   if(res.error)throw res.error;
   if(!res.data?.me)throw Error('Resposta não confirmada.');
   confirmed=mutating;
   const last=data?.notices?.[0]?.at,priorTrips=data?.trips||[],priorHome=me?.home;
   data=res.data;
   returned=priorTrips.some(t=>Date.parse(t.due)<=Mundo.now()&&!(data.trips||[]).some(n=>n.id===t.id));
   evolved=priorHome!=null&&data.me?.home>priorHome;
   if(data.notices?.length&&data.notices[0].at!==last)showToast('Arauto · '+data.notices[0].body);
   me=data.me;Mundo.setGold(me.gold);r=data.rules||r;catalog=data.catalog||catalog;updateWealthChest();if(typeof updateChestHighlight==='function')updateChestHighlight();if(mutating||evolved)globalThis.Militar?.signal?.();
   if(mutating){
    const message=successText(op,args);
    feedback(message,'success');protectRepeat(key,op);showToast('✓ '+message);
   }
   if(op==='scout'&&visible&&view==='map'&&!own&&!document.hidden&&visit===args.id&&!pending){reportId=(data.birds||[]).find(x=>x.target===args.id)?.id||0;}
   if(op==='say'){const field=root.querySelector('[name=body]');if(field)field.value='';}
   if(pending||!visible)return;
   if(own)visit=me.id;
   if(wanted&&view==='map'&&!own){const t=(data.people||[]).find(x=>x.code===wanted);if(t){visit=t.id;territory=t.people;}wanted='';}
   render();returned=false;evolved=false;listen();clearTimeout(timer);
   const dates=[me.production_boost_until,...jobs().map(j=>j.due),me.collection_boost_until,me.shield,me.caravan_until,data.visual?.protected_until,data.visual?.raven_until,data.visual?.damaged_until,me.charges>0?me.aegis:null,...(data.trips||[]).map(x=>x.due),...(data.birds||[]).flatMap(x=>[x.report?x.ready:x.arrival,new Date(Date.parse(x.arrival)+86400000).toISOString()]).filter(x=>Date.parse(x)>Mundo.now())];
   const future=dates.filter(x=>x&&Date.parse(x)>Mundo.now());
   if(future.length)timer=setTimeout(()=>{if(visible&&!document.hidden)refresh();},Math.max(1000,Math.min(...future.map(Date.parse))-Mundo.now()+500));
  }catch(e){
    if(op==='read')root.innerHTML='<p>Não foi possível carregar os dados.</p>'+button('read','Tentar novamente');
    if(confirmed){
     feedback('Operação confirmada. Atualize a aba para conferir o resultado.','success');
     protectRepeat(key,op);showToast('Operação confirmada. Atualize a aba para conferir.');
    }else{
     const message=/^[A-ZÀ-Ú]/.test(e.message||'')?e.message:'Não foi possível confirmar a operação. Confira o Estoque antes de repetir.';
     if(mutating){feedback(message,'error');if(clicked?.isConnected){clicked.disabled=false;clicked.textContent=original;}}
     showToast(message);
    }
  }finally{root.inert=false;root.removeAttribute('aria-busy');busy=false;if(pending){pending=false;if(visible)request();}}
 }
 root.onchange=e=>{
   if(e.target.name!=='qty')return;
   const total=e.target.closest('article')?.querySelector('[data-shop-total]');
   const item=total&&catalog[total.dataset.item];
   if(item){const n=Number(e.target.value);total.textContent=(n*item.lot)+' unidades · '+Mundo.fmt(n*item.price)+' Áureos';}
 };
 root.onclick=e=>{
   const b=e.target.closest('[data-act]');if(!b||b.disabled||busy||cooldowns.has(actionKey(b)))return;
   const op=b.dataset.act,p=JSON.parse(b.dataset.params);
   if(op==='mpBuy'||op==='mpStatus'){mpCheckout(op,p,b);return;}
   if(op==='existences'){showExistences(p.code);return;}
   if(op==='duel'){globalThis.Militar?.duel(p);return;}
   if(op==='military'){globalThis.Militar?.declare(p);return;}
   if(op==='sound'){
    if(audio){audio.close();audio=null;}else if(window.AudioContext){audio=new AudioContext();audio.resume();}
    return render();
   }
   if(op==='zoom'){zoom=Math.min(2.5,Math.max(1,zoom+p.delta));return render();}
   if(op==='closeReport'){reportId=0;return render();}
   if(op==='openReport'){reportId=p.id;return render();}
   if(op==='archive'){territory='archive';visit=0;reportId=p.id||0;return render();}
   if(op==='category'){if(!Object.hasOwn(cats,p.id))return;category=p.id;return render();}
   if(op==='forgeFilter'){forgeFilter=p.id;forgeSlot='all';return render();}
   if(op==='bagSlot'||op==='forgeSlot'){if(!['all','attack','defense','speed','focus',...(op==='bagSlot'?['counter']:[])].includes(p.id))return;if(op==='bagSlot')bagSlot=p.id;else forgeSlot=p.id;return render();}
   if(op==='shopKind'){if(!['material','decor','use'].includes(p.id))return;shopKind=p.id;return render();}
   if(op==='region'){reportId=0;territory=p.key||'';visit=0;return render();}
   if(op==='habitatTab'&&own&&view==='map'&&Object.hasOwn(habTabs,p.id)){habitatTab=p.id;if(p.id==='chest'){chestUnread(true);if(typeof updateChestHighlight==='function')updateChestHighlight();}return render();}
   if(op==='decorPage'){decorPage=p.id;return render();}
   if(op==='visit'){reportId=0;decorPage=0;visit=p.id;territory=data.people.find(x=>x.id===visit)?.people;return render();}
   if(op==='tab'){view=p.id;listen();return request();}
   for(const field of b.closest('article')?.querySelectorAll('[name]')||[]){
     if(!(field.name in p)&&field.value)p[field.name]=field.value;
   }
   if(op==='discard'){
     if(catalog[p.item]?.kind==='material')return showToast('Recursos permanecem no Armazém.');
     const qty=Number(b.closest('article')?.querySelector('[name=discardQty]')?.value);
     if(!Number.isInteger(qty)||qty<1||qty>stock(p.item)[2])return showToast('Informe uma quantidade livre válida.');
     if(!window.confirm('Descartar permanentemente '+qty+' × '+label(p.item)+'? Não haverá devolução ou reembolso.'))return;
     p.qty=qty;delete p.discardQty;
   }
   if(op==='craft'&&!window.confirm('Fabricar '+label(p.item)+'? Os materiais serão consumidos agora.'))return;
   if(op==='shop'){
     const item=catalog[p.item],quantity=Number(p.qty??1);
     if(!item||!Number.isInteger(quantity)||quantity<1||!window.confirm('Comprar '+(quantity*(item.lot||1))+' × '+label(item.id)+' por '+Mundo.fmt(item.price*quantity)+' Áureos?'))return;
     p.expected_price=item.price;
   }
   if(op==='place'&&/^d[0-9]+$/.test(p.slot))decorPage=Math.floor((Number(p.slot.slice(1))-1)/8);
   if(op==='move')decorPage=Math.floor((Number(p.qty)-1)/8);
   request(op,p,b);
 };
 root.onkeydown=e=>{if(e.target.matches('g[role=button]')&&['Enter',' '].includes(e.key)){e.preventDefault();e.target.dispatchEvent(new MouseEvent('click',{bubbles:true}));}};
 function listen(){
   if(arguments[0])flags=arguments[0];
  if(!militaryListening&&!flags.scouting&&!flags.war&&!(flags.chat&&visible&&view==='chat')){
   if(channel){sbClient.removeChannel(channel);channel=null;}
   return;
  }
  if(channel)return;
   channel=sbClient.channel('riquezas').on('postgres_changes',{event:'INSERT',schema:'public',table:'wealth_signal'},({new:x})=>{
    if(x.kind==='military'){globalThis.Militar?.signal();return;}
    if(!x.recipient){if(visible&&view==='chat')request();return;}
    if(Mundo.now()-Date.parse(x.at)>10000)return;
    if(audio){
      const note=audio.createOscillator(),volume=audio.createGain();
      note.frequency.value=330;volume.gain.value=.05;note.connect(volume).connect(audio.destination);
      note.start();note.stop(audio.currentTime+.3);
    }
    const alert=document.createElement('aside');alert.className='crow-alert';
    alert.textContent='CORVO A CAMINHO · '+(x.scout_name||'Um jogador')+' está espionando seu habitat.';
    document.body.append(alert);setTimeout(()=>alert.remove(),10000);
   }).subscribe(status=>{if(status==='SUBSCRIBED'&&militaryListening)globalThis.Militar?.signal();});
 }
 let chestLedger=null;
 function updateWealthChest(){
   if(!state?.chronicleCode||!catalog||!data?.stock||me?.code!==state.chronicleCode)return;
   const key='aeterna-wealth-chest-v1:'+state.chronicleCode;
   let previous=chestLedger?.key===key?chestLedger:null;
   try{previous=JSON.parse(localStorage.getItem(key)||'null')||previous;}catch{}
   const counts=Object.fromEntries(entries().filter(a=>['use','decor','relic','aspect'].includes(a.kind)&&(stock(a.id)[0]||stock(a.id)[1])).map(a=>[a.id,Number(stock(a.id)[0])+Number(stock(a.id)[1])]));
   const unread={};const viewing=visible&&(view==='chest'||(own&&view==='map'&&habitatTab==='chest'));
   for(const [id,qty] of Object.entries(counts)){
     const delta=Math.max(0,qty-Number(previous?.counts?.[id]||0));
     if(!viewing)unread[id]=Math.min(qty,Number(previous?.unread?.[id]||0)+delta);
   }
   chestLedger={key,counts,unread};
   try{localStorage.setItem(key,JSON.stringify(chestLedger));}catch{}
 }
 function chestUnread(viewing=false){
   if(!state?.chronicleCode)return 0;
   const key='aeterna-wealth-chest-v1:'+state.chronicleCode;
   if(chestLedger?.key!==key){try{chestLedger=JSON.parse(localStorage.getItem(key)||'null');}catch{chestLedger=null;}}
   if(chestLedger?.key!==key)return 0;
   if(viewing){chestLedger.unread={};try{localStorage.setItem(key,JSON.stringify(chestLedger));}catch{}}
   return Object.values(chestLedger.unread||{}).reduce((sum,n)=>sum+Number(n||0),0);
 }
 function refresh(){
  if(busy){pending=true;return;}
  return request();
 }
 document.addEventListener('visibilitychange',()=>{if(document.hidden){reportId=0;clearTimeout(countdownTimer);}else if(visible)refresh();});
 return {syncPayments,chestUnread,primeChest(){if(!busy&&state?.initialized)return request();},listen,militaryListen(enabled){if(militaryListening===enabled)return;militaryListening=enabled;listen();},refresh(){if(visible)refresh();},openProfile(code){wanted=code;document.querySelector('[data-area="territorios,habitat"]')?.click();},tab(key){
  clearTimeout(timer);clearTimeout(countdownTimer);reportId=0;
  visible=Object.hasOwn(sections,key);
  if(!visible){lastRenderedView='';listen();return;}
  if(view!==sections[key]&&!busy)actionFeedback=null;
  view=sections[key];if(view==='store')syncPayments();own=key==='habitat';habitatTab='overview';visit=0;territory='';decorPage=0;
  if(key==='bau')document.getElementById('wealthChestAnchor').append(root);else document.getElementById('tab-'+key).append(root);
  root.textContent='Carregando…';
  listen();refresh();
 }};
})();
