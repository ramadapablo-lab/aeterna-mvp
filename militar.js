// Domínio Militar: leitura privada e regras provenientes do mesmo motor do servidor.
globalThis.Militar=(()=>{
 const root=document.getElementById('militaryPanel');
 let generation=0,visible=false,alertTimer,alertNode,signalVersion=0;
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
  root.innerHTML='<h2>Domínio Militar</h2><p>Combates ainda indisponíveis. Confira os seus pontos de combate.</p>'+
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
 }
 async function refresh(){
  if(!visible||!root||!ascReady||Vigilia.stop())return;
  const token=++generation;
  root.textContent='Consultando seus pontos…';
  try{
   const {data,error}=await sbClient.rpc('military_self');
   if(error||!data?.profile||!data?.rules)throw error||Error('Dados indisponíveis');
   if(visible&&token===generation)render(data);
  }catch{
   if(visible&&token===generation)root.innerHTML='<p>Não foi possível consultar seus pontos.</p><button type="button" data-military-refresh>Tentar novamente</button>';
  }
 }
 function clearAlert(){clearTimeout(alertTimer);alertNode?.remove();alertNode=null;}
 function showDefender(b){
  clearAlert();
  alertNode=document.createElement('aside');alertNode.className='crow-alert';alertNode.setAttribute('role','alert');
  const tick=()=>{
   const secs=Math.max(0,Math.ceil((Date.parse(b.deadline)-Mundo.now())/1000));
   alertNode.textContent=b.actor+(b.grouped?' declarou ataque em grupo':' ataca sozinho')+' · '+(b.mode==='raid'?'Saque ao habitat':'Ataque pessoal')+' · '+(secs?secs+' s':'Aguardando resolução');
   if(secs)alertTimer=setTimeout(tick,1000);
  };
  document.body.append(alertNode);tick();
 }
 async function signal(){
  if(!ascReady||Vigilia.stop())return;
  const n=++signalVersion;
  try{
   const {data,error}=await sbClient.rpc('military_status');
   if(error||!Array.isArray(data)||n!==signalVersion)return;
   const defender=data.find(b=>b.role==='defender');
   if(defender)showDefender(defender);else clearAlert();
   for(const b of data){
    if(seen.has(b.id))continue;seen.add(b.id);
    if(b.role==='defense_ally')showToast('Arauto · '+b.target+' está sob ataque. Envie reforços.');
    else if(b.role==='attack_ally')showToast('Arauto · '+b.actor+' declarou ataque em grupo. Envie reforços.');
   }
  }catch{}
 }
 document.addEventListener('aeterna-ready',()=>signal(),{once:true});
 document.addEventListener('visibilitychange',()=>{if(!document.hidden&&ascReady)signal();});
 root?.addEventListener('click',e=>{if(e.target.closest('[data-military-refresh]')){refresh();signal();}});
 return {signal,tab(key){visible=key==='militar';if(visible){refresh();signal();}else generation++;}};

})();
