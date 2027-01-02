// Duelo consensual de Aeterna. O cliente nunca determina resultados.
globalThis.TacticalDuel=(()=>{
 const esc=x=>String(x??'').replace(/[<>&"']/g,c=>'&#'+c.charCodeAt(0)+';');
 const fmt=n=>Number(n||0).toLocaleString('pt-BR');
 const actions={attack:['⚔','Atacar',-1,'Interrompe concentração e especial'],defend:['⬡','Defender',-1,'Protege contra ataque e contra-ataque'],focus:['✧','Concentrar',-2,'Supera defesa e esquiva'],dodge:['➶','Esquivar',1,'Evita ataque e especial'],counter:['⟲','Contra-atacar',2,'Supera ataque, esquiva e concentração'],special:['✦','Especial',3,'Supera defesa, contra-ataque e concentração']};
 const specials={'Bastião':['Fortaleza Viva','Protege até 10 de Vitalidade na próxima rodada.'],'Sombra':['Golpe Fatal','Rouba até 45 de Vitalidade.'],'Sentinela':['Interdição','Retira 1 energia do rival.'],'Arcanista':['Ruptura Arcana','Recupera 1 energia.']};
 const matrix=[[0,-20,25,-25,-30,25],[20,0,-15,0,20,-35],[-25,15,0,15,-30,-35],[25,0,-15,0,-30,25],[30,-20,30,30,0,-35],[-25,35,35,-25,35,0]];
 const matrixKeys=['attack','defend','focus','dodge','counter','special'];
 let dialog,id,onClose,timer,polling=false,busy=false,snapshot,signature='',epoch=0,clockTimer,offset=0,lastServer=0,viewKey='';
 const signed=n=>(n>0?'+':'')+fmt(n);
 const name=k=>actions[k]?.[1]||'Defender';
 const countdown=()=>Math.max(0,Math.ceil((Date.parse(snapshot?.phase==='reveal'?snapshot.reveal_until:snapshot?.due)-Date.now()-offset)/1000));
 const help=()=>'<details class="td-help"><summary>Como jogar · matriz de Vitalidade</summary><p>Escolha uma ação por rodada. Energia só libera ações; com zero ainda é possível atacar, defender ou concentrar. A matriz indica quanto você ganha ou perde contra cada ação. O Especial vencedor ativa o efeito de seu estilo.</p><div class="td-table"><table><thead><tr><th>Você / rival</th>'+matrixKeys.map(k=>'<th>'+name(k)+'</th>').join('')+'</tr></thead><tbody>'+matrix.map((r,i)=>'<tr><th>'+name(matrixKeys[i])+'</th>'+r.map(n=>'<td class="'+(n>0?'td-pos':n<0?'td-neg':'')+'">'+signed(n)+'</td>').join('')+'</tr>').join('')+'</tbody></table></div></details>';
 const history=(h,my)=>'<ol class="td-history">'+[...h].reverse().map(r=>{const delta=my==='actor'?r.delta:-r.delta;return '<li><strong>R'+r.round+'</strong><span>'+esc(name(r[my]))+' × '+esc(name(r[my==='actor'?'target':'actor']))+'</span><b class="'+(delta>0?'td-pos':delta<0?'td-neg':'')+'">'+(delta?signed(delta)+' Vitalidade':'Empate')+'</b></li>'}).join('')+'</ol>';
 const portrait=p=>{try{return resolvePortrait(p.people,3)}catch{return ''}};
 const short={attack:'Ataque',defend:'Defesa',focus:'Concentração',dodge:'Esquiva',counter:'Contra-ataque',special:'Especial'};
 const styleClass=s=>({'Sombra':'sombra','Bastião':'bastiao','Sentinela':'sentinela','Arcanista':'arcanista'}[s]||'neutral');
 const specialInfo=p=>specials[p.style]||['Especial','Rouba 35 de Vitalidade.'];
 function fighter(p,own,round,side){
  const won=round&&(side==='actor'?round.delta:-round.delta)>0;
  const fx=round?.special_side===side?' td-fx-'+styleClass(p.style):'';
  return '<article class="td-fighter '+(own?'td-own':'')+(won?' td-winner':'')+fx+'"><img alt="" src="'+esc(portrait(p))+'"><div class="td-fighter-info"><strong>'+esc(p.name)+'</strong><small>'+esc(p.style)+(own?' · Você':'')+'</small><span class="td-life"><small>Vitalidade</small><b>'+fmt(p.vitality)+'</b></span><div class="td-energy" aria-label="Energia '+p.energy+' de 5">'+Array.from({length:5},(_,i)=>'<i class="'+(i<p.energy?'lit':'')+'">ϟ</i>').join('')+' <small>'+p.energy+'/5</small></div>'+(p.guard?'<small>Proteção '+p.guard+'</small>':'')+'</div></article>';
 }
 function namesFor(k,positive){return matrix[matrixKeys.indexOf(k)].map((n,i)=>((positive?n>0:n<0)?short[matrixKeys[i]]:null)).filter(Boolean).join(' · ');}
 function card(k,p,s){
  const a=actions[k],special=specialInfo(p),locked=a[2]>p.energy,selected=s.my_action===k;
  return '<button type="button" class="td-action '+(selected?'td-selected':'')+'" data-td-action="'+k+'" '+(s.selected||busy||countdown()===0||locked?'disabled':'')+'><span class="td-action-title"><span class="td-glyph">'+a[0]+'</span><strong>'+esc(k==='special'?special[0]:a[1])+'</strong></span><small class="'+(a[2]<0?'td-pos':'')+'">'+(locked?'🔒 ':selected?'✓ ':'')+(a[2]<0?'Recupera '+-a[2]:'Gasta '+a[2])+' energia</small><small class="td-match td-pos"><b>Vence:</b> '+namesFor(k,true)+'</small><small class="td-match td-neg"><b>Perde:</b> '+namesFor(k,false)+'</small>'+(k==='special'?'<small class="td-effect">'+esc(special[1])+'</small>':'')+'</button>';
 }
 function scoreboard(h,own){
  const deltas=h.map(r=>own==='actor'?r.delta:-r.delta);
  return '<div class="td-score"><span class="td-pos">'+deltas.filter(n=>n>0).length+' vencidas</span><span class="td-neg">'+deltas.filter(n=>n<0).length+' perdidas</span><span>'+deltas.filter(n=>n===0).length+' empatadas</span></div>';
 }
 function opponentHistory(s,other){
  const h=s.history.slice(-4);
  return '<div class="td-rival-history"><strong>Últimas ações do rival</strong><div>'+(!h.length?'<small>Nenhuma rodada concluída.</small>':h.map(r=>'<span title="Rodada '+r.round+'">'+actions[r[other]]?.[0]+' '+esc(short[r[other]])+'</span>').join(''))+'</div></div>';
 }
 function reveal(s,own,other,last){
  const d=own==='actor'?last.delta:-last.delta;
  const label=d>0?'Rodada vencida':d<0?'Rodada perdida':'Rodada empatada';
  const outcome=d>0?'win':d<0?'loss':'draw';
  function move(side,delta){const k=last[side],a=actions[k],p=s[side];return '<div class="td-move td-move-'+k+(delta>0?' td-move-won':'')+'"><small>'+esc(side===own?'Sua ação':'Ação adversária')+'</small><span class="td-move-glyph">'+a[0]+'</span><strong>'+esc(k==='special'?specialInfo(p)[0]:name(k))+'</strong><b class="'+(delta>0?'td-pos':delta<0?'td-neg':'')+'">'+signed(delta)+' Vitalidade</b>'+(last['auto_'+side]?'<small>Defesa automática</small>':'')+'</div>';}
  const special=last.special_side&&s[last.special_side];
  return '<section class="td-result td-'+outcome+'" aria-live="polite"><h3>'+label+'</h3><div class="td-moves">'+move(own,d)+'<span>×</span>'+move(other,-d)+'</div><p>'+esc(d===0?(last[own]===last[other]?'As duas ações se neutralizaram.':'Não houve transferência de Vitalidade.'):(d>0?name(last[own])+' superou '+name(last[other]).toLowerCase()+'.':name(last[other])+' superou '+name(last[own]).toLowerCase()+'.'))+'</p>'+(special?'<div class="td-special-effect td-fx-'+styleClass(special.style)+'">✦ '+esc(specialInfo(special)[0])+' · '+esc(specialInfo(special)[1])+'</div>':'')+'<p class="td-next">'+(s.finished?'Resultado final em ':'Próxima rodada em ')+'<b data-td-clock>'+countdown()+' s</b></p></section>';
 }
 function render(s){
  if(!dialog||!dialog.isConnected)return;
  snapshot=s;
  const own=s.my_side,other=own==='actor'?'target':'actor',p=s[own],delta=own==='actor'?s.net:-s.net,last=s.history.at(-1),phase=s.phase||(s.finished?'finished':'choose'),revealing=phase==='reveal'&&last;
  const {server_now,...stable}=s,sig=JSON.stringify(stable)+busy;
  if(sig===signature)return;signature=sig;
  const key=phase+':'+s.round;if(viewKey!==key){dialog.scrollTop=0;viewKey=key;}
  dialog.classList.add('td-arena','td-strategy');
  const round=revealing?last.round:s.round;
  const finalLabel=s.outcome==='cancelled'?'Falha técnica · Vitalidade restituída':s.outcome==='draw'?'Empate':(s.outcome==='attack')===(own==='actor')?'Vitória':'Derrota';
  const header=phase==='finished'?finalLabel:'Rodada '+round+'/7'+(revealing?' · Resultado':' · Escolha sua ação · <b data-td-clock>'+countdown()+' s</b>');
  const rival=s[other],unavailable=['dodge','counter','special'].filter(k=>actions[k][2]>rival.energy).map(k=>short[k]);
  dialog.innerHTML='<header class="td-header"><small>ARENA DE AETERNA</small><h2>'+(phase==='finished'?(s.outcome==='cancelled'?'Duelo anulado':'Duelo encerrado'):'Duelo Tático')+'</h2><span>'+header+'</span></header><div class="td-fighters">'+fighter(p,true,revealing?last:null,own)+'<span class="td-versus">⚔</span>'+fighter(rival,false,revealing?last:null,other)+'</div><div class="td-duel-summary"><span class="'+(delta>0?'td-pos':delta<0?'td-neg':'')+'">Saldo: '+signed(delta)+' Vitalidade</span>'+scoreboard(s.history,own)+'</div>'+
   (revealing?reveal(s,own,other,last):phase==='finished'?'<button type="button" data-td-close>Fechar resultado</button>':'<div class="td-choice-status"><span class="td-state" aria-live="polite">'+(s.selected?'✓ '+esc(name(s.my_action))+' confirmado. Aguardando rival…':'Escolha uma ação. Ela é secreta até a revelação.')+'</span>'+(unavailable.length?'<small>Rival sem energia para: '+unavailable.join(' · ')+'</small>':'<small>Rival tem energia para todas as ações.</small>')+'</div><div class="td-action-grid">'+matrixKeys.map(k=>card(k,p,s)).join('')+'</div>'+opponentHistory(s,other))+
   (s.history.length?'<details class="td-history-details"><summary>Histórico completo de rodadas</summary>'+history(s.history,own)+'</details>':'')+help();
 }
 async function refresh(action){
  const token=epoch;if(!id||polling&&!action)return;
  if(!action)polling=true;
  try{
   const {data,error}=await sbClient.rpc('tactical_duel',{req:{op:action?'choose':'read',battle_id:id,...(action?{action,round:snapshot.round}:{})}});
   if(error)throw error;
   if(token===epoch&&data){
    const server=Date.parse(data.server_now);
    if(Number.isFinite(server)&&server<lastServer)return;
    if(Number.isFinite(server)){lastServer=server;offset=server-Date.now();}
    render(data);
    if(data.finished&&data.phase!=='reveal'){clearInterval(timer);clearInterval(clockTimer);globalThis.Militar?.signal?.();}
   }
  }catch(e){if(action)showToast(e.message||'Não foi possível confirmar a ação.');else if(dialog&&!snapshot)dialog.innerHTML='<p>Conectando à arena…</p>';}
  finally{if(token===epoch){if(!action)polling=false;else{busy=false;if(snapshot)render(snapshot);}}}
 }
 function mount(el,bid,close){
  if(dialog===el&&id===bid)return;unmount();dialog=el;id=bid;onClose=close;
  dialog.innerHTML='<p>Preparando a arena…</p>';dialog.addEventListener('click',click);refresh();
  timer=setInterval(()=>{if(!document.hidden&&!busy)refresh()},1100);
  clockTimer=setInterval(()=>{const c=dialog?.querySelector('[data-td-clock]');if(c){const n=countdown();c.textContent=n+' s';if(n===0){dialog.querySelectorAll('[data-td-action]').forEach(b=>b.disabled=true);const status=dialog.querySelector('.td-state');if(status)status.textContent='Resolvendo rodada…';}}},250);
 }
 async function click(e){
  const b=e.target.closest('[data-td-action]');
  if(b&&!b.disabled&&!busy&&snapshot&&snapshot.phase==='choose'&&!snapshot.selected&&countdown()>0){busy=true;render(snapshot);await refresh(b.dataset.tdAction);}
  if(e.target.closest('[data-td-close]')){onClose?.();globalThis.Militar?.signal?.();}
 }
 function unmount(){epoch++;clearInterval(timer);clearInterval(clockTimer);dialog?.removeEventListener('click',click);dialog=null;id=null;snapshot=null;signature='';polling=false;busy=false;offset=0;lastServer=0;viewKey='';}
 async function ranking(el){if(!el)return;try{const {data,error}=await sbClient.rpc('tactical_duel',{req:{op:'ranking'}});if(error)throw error;if(!el.isConnected)return;el.innerHTML='<h3>Soberanos da Arena</h3><p>Vitalidade hoje: <b>'+fmt(data.me.vitality)+'</b> · Pontos acumulados: <b>'+fmt(data.me.ranking)+'</b></p><div class="td-table"><table><thead><tr><th>Pos.</th><th>Jogador</th><th>Pontos</th><th>V/D</th></tr></thead><tbody>'+(data.rows.length?data.rows.map((x,i)=>'<tr><td>'+(i+1)+'</td><td><img class="td-rank-avatar" src="'+esc(portrait(x))+'" alt="">'+esc(x.name)+'<small> · '+esc(x.style)+'</small></td><td>'+fmt(x.ranking)+'</td><td>'+fmt(x.wins)+' / '+fmt(x.losses)+'</td></tr>').join(''):'<tr><td colspan="4">Nenhum duelo concluído ainda.</td></tr>')+'</tbody></table></div><p>O excedente de Vitalidade acima de 1.000 é somado às 07h.</p>';}catch{if(el.isConnected)el.innerHTML='<p>Ranking da arena indisponível. Tente novamente.</p>';}}
 function report(b){const r=b.result,own=b.side==='attack'?'actor':'target',delta=own==='actor'?r.net:-r.net;return '<article class="military-report-card" data-result="'+(delta>0?'win':delta<0?'loss':'draw')+'"><header><strong>'+ (r.outcome==='draw'?'EMPATE':(r.outcome==='attack')===(own==='actor')?'VITÓRIA':'DERROTA')+'</strong><small>'+esc(new Date(b.ended_at).toLocaleString('pt-BR'))+'</small></header><h3>'+esc(b.actor_name)+' ⚔ '+esc(b.target_name)+'</h3><p>Duelo Tático · Saldo '+signed(delta)+' Vitalidade</p><details><summary>Ver rodadas</summary>'+history(r.history||[],own)+'</details><p>Insígnias '+fmt(b.reward?.delta||0)+' · Glória '+fmt(b.reward?.gloria||0)+'</p></article>'}
 return {mount,unmount,ranking,report,help,active:()=>!!dialog,finish:()=>refresh()};
})();
