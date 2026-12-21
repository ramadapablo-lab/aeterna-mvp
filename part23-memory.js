(()=>{'use strict';
const traits=['coragem','compaixão','ambição','prudência','lealdade','astúcia',"mentiroso","traidor","manipulador","impiedoso","vingativo","oportunista","ganancioso","corrupto","intimidador","egoísta"];
const day=()=>Math.max(1,Math.min(Mundo.rules.days,Number(state.realDay)||1));
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
function data(){
  const d=state.p23??={};
  d.entries??=[];
  d.pending??=[];
  d.serial??=0;
  d.seen??={};
  return d;
}

// O reencontro ocupa uma decisão comum. Não cria rodadas nem concede bônus.
const choice=(label,trait,text)=>({label,trait,text});
const stories={
  concessão:['Orla, seu antigo sócio de âmbar','Orla reconhece o contrato que você assinou sem ele. A guilda que lhe deu exclusividade acaba de falir. Ele possui o único entreposto ainda aberto e precisa da sua licença.',
    choice('Oferecer a licença por uma participação pública','astúcia','Orla registra a nova sociedade diante da guilda. As cargas voltam a circular.'),
    choice('Alugar o entreposto por uma tarde','oportunista','Você escoa a carga que já chegou.'),
    choice('Exigir os antigos privilégios','intimidador','Orla mostra a cláusula que extinguiu a exclusividade.')],
  juramento:['Aro, leiloeiro de cobre','Aro lembra seu apoio ao sócio quando a guilda ofereceu exclusividade. Ele quer a palavra dos dois para reabrir o leilão. Seu sócio viaja até amanhã.',
    choice('Recuperar a autorização conjunta da última feira','lealdade','Aro reconhece as duas assinaturas, e o pregão reabre.'),
    choice('Pedir um pregão menor em seu nome','ambição','Aro libera apenas os lotes locais.'),
    choice('Inventar a concordância do sócio','mentiroso','Aro exige a segunda assinatura antes de abrir.')],
  cartografia:['Vime, cartógrafo de sal','Vime pagou pelo seu testemunho na disputa de autoria. Agora o outro cartógrafo oferece uma rota melhor se você retirar a declaração antes da partida.',
    choice('Exigir passagem no primeiro comboio antes de retirar','oportunista','Você já está a bordo quando Vime descobre a mudança.'),
    choice('Confirmar a primeira versão','lealdade','Vime garante um lugar na rota mais longa.'),
    choice('Vender outra versão a ambos','corrupto','Os cartógrafos comparam as mensagens e partem sem você.')],
  traidor:['Vésper, espírito de estanho','O antigo aliado que você deixou para trás agora controla a rota mais curta. Ele exige uma garantia que possa verificar antes da partida.',
    choice('Entregar a sua parte em custódia','prudência','Vésper verifica o depósito e conduz a comitiva.'),
    choice('Propor uma escolta independente','astúcia','Ele aceita levar metade da carga.'),
    choice('Repetir a promessa sem garantia','manipulador','Ele fecha a rota antes da partida.')],
  mentiroso:['Íris, arquivista de cristal','Íris guardou a versão que você inventou. Uma testemunha contesta as datas, mas quer manter o próprio nome fora da crônica.',
    choice('Oferecer sigilo em troca de silêncio','manipulador','A testemunha se retira e a versão permanece oficial.'),
    choice('Corrigir apenas a data','prudência','O arquivo aceita uma errata provisória.'),
    choice('Inventar mais uma testemunha','mentiroso','Íris exige as duas assinaturas.')],
  compaixão:['Lume, espírito de âmbar','Lume recorda sua ajuda e traz abrigo móvel para a próxima chuva. Ele só tem forças para arrastá-lo ladeira abaixo.',
    choice('Organizar turnos para levar o abrigo de volta','compaixão','O abrigo atende as duas encostas.'),
    choice('Reservar a descida para seu grupo','egoísta','O seu grupo chega seco.'),
    choice('Oferecer a todos uma subida imediata','compaixão','A espera na subida deixa o abrigo vazio.')],
  egoísta:['Ocre, mercador de turfa','Ocre lembra que você preferiu guardar sua parte. Agora ele oferece uma sociedade sem caixa comum, mas vocês precisam pagar um frete único.',
    choice('Dividir a fatura no cais','astúcia','As duas contas pagam uma única viagem.'),
    choice('Enviar só sua parte','egoísta','Sua mercadoria chega com frete cheio.'),
    choice('Exigir que Ocre pague tudo','intimidador','Ocre contrata outro sócio.')],
  lealdade:['Nimbo, viajante de névoa','Nimbo retorna para cobrar a promessa de guardar um lugar no cortejo. Seu posto já foi ocupado, mas ainda falta quem marque o ritmo.',
    choice('Ceder o posto e assumir o tambor','lealdade','Ambos entram no cortejo.'),
    choice('Pedir lugar na próxima comitiva','prudência','Nimbo recebe uma reserva tardia.'),
    choice('Negar a promessa diante do coro','mentiroso','O coro canta os termos do acordo.')],
  corrupto:['Silex, emissário de cobre','Silex, cúmplice do acordo secreto, oferece um posto em troca do livro de despesas. Só você possui a via assinada.',
    choice('Trocar a via pela posse imediata','corrupto','O emissário formaliza sua nomeação antes de sair.'),
    choice('Guardar o livro como garantia','prudência','A oferta continua em aberto.'),
    choice('Entregar o livro antes da assinatura','ambição','Silex retira a proposta assim que obtém a prova.')],
  vingativo:['Ferro, arauto de cinza','Seu antigo rival volta após a revanche. Ele quer que você confirme a derrota em público para poder deixar o cargo.',
    choice('Adiar a cerimônia até que ele devolva o estandarte','vingativo','Ferro devolve o troféu para encerrar o mandato.'),
    choice('Confirmar a derrota agora','coragem','A rivalidade termina sem restituição.'),
    choice('Proclamar que ele nunca perdeu','mentiroso','A liga rejeita a ata e mantém a disputa.')],
  infância:['Pingo, andarilho de orvalho','Pingo guardou uma lembrança de sua escolha e trouxe um barquinho de casca. A água do jardim só corre quando o regador passa.',
    choice('Largar o barco junto com a primeira gota','astúcia','O barco percorre o jardim inteiro.'),
    choice('Emprestar o barco à roda de musgo','compaixão','Todos brincam na primeira poça.'),
    choice('Esperar a água parar','prudência','O barquinho fica na terra seca.')],
  legado:['Ônix, cronista mineral','Ônix quer incluir sua decisão numa peça encenada por dois grupos rivais. Ambos exigem narrar a abertura.',
    choice('Dar a cada lado uma estreia em sua praça','astúcia','As duas versões chegam ao festival.'),
    choice('Confiar a abertura ao grupo mais antigo','lealdade','Uma versão chega ao palco.'),
    choice('Tomar para si os dois papéis','ambição','Os grupos retiram os cenários.')]
};
function storyFor(trait,n){
  if(n<=5)return 'infância';
  return Object.hasOwn(stories,trait)?trait:'legado';
}
function reservedMemories(){
  return new Set([...(state.expeditionActive?.rounds||[]),
    ...(state.p21?.session?.narratives||[]),...(state.raptureTrial?.narratives||[])]
    .map(r=>r?.memoryId).filter(Boolean));
}
function prepare(k,reserved){
  const d=data(),n=day();
  const active=reserved||reservedMemories();
  // A reserva vale para a sessão salva e para o lote em construção.
  // Uma sessão abandonada pode voltar no próprio dia 62.
  const m=d.pending.find(m=>!m.resolved&&m.due<=n&&!active.has(m.id)&&(reserved||m.offered!==n));
  if(!m)return;
  m.offered=n;
  active.add(m.id);
  const key=Object.hasOwn(stories,m.story)?m.story:storyFor(m.trait,m.day);
  const [actor,question,...answers]=stories[key];
  const shadow={
    concessão:choice('Forjar a falência de Orla e tomar o entreposto','corrupto','A guilda lhe concede o entreposto sob sua declaração falsa.'),
    juramento:choice('Subornar Aro para excluir o sócio','corrupto','O pregão reabre em seu nome.'),
    cartografia:choice('Chantagear Vime e vender a rota ao rival','traidor','Você recebe o pagamento e o lugar no comboio.'),
    traidor:choice('Vender o caminho de Vésper a seus concorrentes','traidor','Uma comitiva rival lhe paga antecipadamente.'),
    mentiroso:choice('Ameaçar a testemunha para preservar sua mentira','intimidador','A testemunha silencia e sua versão permanece.'),
    compaixão:choice('Tomar o abrigo de Lume e cobrar a passagem','ganancioso','Seu grupo lucra com o abrigo.'),
    egoísta:choice('Fraudar a conta e fazer Ocre pagar suas despesas','mentiroso','Seu frete é pago às custas de Ocre.'),
    lealdade:choice('Trocar o nome de Nimbo no registro por um aliado pagante','traidor','Você recebe pela vaga prometida.'),
    corrupto:choice('Chantagear Silex com o livro para tomar o posto','intimidador','Ele formaliza a posse para comprar seu silêncio.'),
    vingativo:choice('Falsificar a ata para garantir a expulsão de Ferro','vingativo','O rival perde também o direito ao próximo mandato.'),
    infância:choice('Esconder o barco de Pingo e dizer que foi você quem o fez','mentiroso','A roda de musgo admira seu suposto trabalho.'),
    legado:choice('Subornar a companhia para apagar a versão rival','corrupto','A peça preserva só sua versão.')
  }[key];
  return {id:'return-'+m.id,memoryId:m.id,
    prompt:`Aos ${Mundo.age(m.day)} anos · “${m.choice}”. ${actor}, reencontra você. ${question}`,
    choices:[...answers.map((c,i)=>({...c,quality:2-i})),{...shadow,quality:2}]};
}
function record(c,scene){
  const d=data(),n=day();
  if(scene.memoryId){
    const m=d.pending.find(x=>x.id===scene.memoryId&&!x.resolved);
    if(!m)return;
    d.seen[m.story||storyFor(m.trait,m.day)]=m.id;
    d.pending=d.pending.filter(x=>x.id!==m.id);
    d.entries.push({day:n,title:'O passado retorna',memoryId:m.id,
      text:`Aos ${Mundo.age(m.day)} anos, você decidiu “${m.choice}”. Agora: ${c.label}. ${c.text||''}`,trait:c.trait});
  }else if(traits.includes(c.trait)&&d.lastSeedDay!==n&&n<Mundo.rules.days){
    let story=storyFor(c.trait,n);
    if((scene.sourceId||scene.id)==='df-exp-c3'&&c.trait==='traidor')story='concessão';
    if((scene.sourceId||scene.id)==='df-exp-c3'&&c.trait==='lealdade')story='juramento';
    if((scene.sourceId||scene.id)==='df-exp-007'&&c.trait==='mentiroso')story='cartografia';
    if(!d.seen[story]&&!d.pending.some(m=>(m.story||storyFor(m.trait,m.day))===story)){
      d.lastSeedDay=n;
      let id;
      do{id='mem-'+n+'-'+(++d.serial)}while(d.pending.some(m=>m.id===id));
      d.seen[story]=id;
      const due=Math.min(Mundo.rules.days,n+(n>Mundo.rules.journey?1:3+Math.floor(Math.random()*5)));
      d.entries.push({day:n,title:'Uma escolha que permanece',memoryId:id,
        text:`${scene.prompt} Sua decisão: ${c.label}. ${c.text||''} ${stories[story][0]} guarda essa lembrança.`,trait:c.trait});
      d.pending.push({id,story,source:scene.id,day:n,due,choice:c.label,trait:c.trait,resolved:false});
    }
  }
  render();
}
const traitLabels={coragem:'Corajoso',compaixão:'Compassivo',ambição:'Ambicioso',prudência:'Prudente',lealdade:'Leal',astúcia:'Astuto'};
function personality(t){
 const ranked=traits.map(k=>({k,n:Math.max(0,Number(t[k])||0)})).filter(x=>x.n>0).sort((a,b)=>b.n-a.n);
 const total=ranked.reduce((sum,x)=>sum+x.n,0);
 return ranked.map(x=>({...x,pct:100*x.n/total}));
}
function render(){const el=document.getElementById('p23Diary');if(!el||!state?.initialized)return;const d=data(),t=state.p22?.traits||{};const ranked=personality(t);const allHistory=state.expeditionHistory||[],history=allHistory.slice(0,3);const memoryRow=e=>'<details><summary>'+Mundo.age(e.day)+' anos · '+esc(e.title)+'</summary><p>'+esc(e.text)+'</p></details>';const expeditionRow=e=>'<p>'+Mundo.age(e.day)+' anos · '+esc(e.title)+' · '+esc(({ceiling:'Recompensa máxima',floor:'Recompensa mínima',standard:'Recompensa padrão'})[e.outcome]||e.outcome||'concluída')+'</p>';el.innerHTML='<h2>Diário da Existência</h2><p class="stat-sub">'+Mundo.age(day())+' anos</p><h3>Personalidade da Persona</h3><p>Sua personalidade é moldada pelas escolhas que você faz ao longo das missões.</p>'+ (ranked.length?ranked.map(x=>{const label=traitLabels[x.k]||x.k.charAt(0).toUpperCase()+x.k.slice(1);const pct=x.pct.toLocaleString('pt-BR',{maximumFractionDigits:2});return '<div style="margin:10px 0"><div style="display:flex;justify-content:space-between;gap:12px"><span>'+esc(label)+'</span><strong>'+esc(pct)+'%</strong></div><div style="height:7px;background:#202D40;border-radius:8px;overflow:hidden;margin-top:5px"><div style="height:100%;background:#D4B675;width:'+x.pct+'%"></div></div></div>';}).join(''):'<p>Sua personalidade ainda está se revelando.</p>')+'<h3>Memórias da jornada</h3>'+ (d.entries.length?d.entries.slice(-3).reverse().map(memoryRow).join('')+(d.entries.length>3?'<details><summary>Ver memórias anteriores ('+(d.entries.length-3)+')</summary>'+d.entries.slice(0,-3).reverse().map(memoryRow).join('')+'</details>':''):'<p>As próximas decisões começarão a escrever seu diário.</p>')+(history.length?'<h3>Expedições anteriores</h3>'+history.map(expeditionRow).join('')+(allHistory.length>3?'<details><summary>Ver expedições anteriores ('+(allHistory.length-3)+')</summary>'+allHistory.slice(3).map(expeditionRow).join('')+'</details>':''):'');}
function summary(t){
 const ranked=personality(t);
 if(!ranked.length)return 'Sua existência ainda não revelou traços. Eles surgem das escolhas da jornada.';
 const describe=({k,pct})=>(traitLabels[k]||k.charAt(0).toUpperCase()+k.slice(1))+
   ' ('+pct.toLocaleString('pt-BR',{maximumFractionDigits:2})+'%)';
 const marks=ranked.map(describe);
 const paths={coragem:'abre caminho diante do risco',compaixão:'percebe o peso que os outros carregam',ambição:'busca ir além da última conquista',prudência:'mede o caminho antes de avançar',lealdade:'recorda as promessas que fez',astúcia:'percebe atalhos onde outros veem barreiras',mentiroso:'inventa versões para mudar o rumo dos encontros',traidor:'rompe pactos quando seus planos mudam',manipulador:'conduz decisões por meio de outras vozes',impiedoso:'prossegue mesmo diante dos apelos',vingativo:'guarda na memória as dívidas do passado',oportunista:'aproveita as brechas de cada encontro',ganancioso:'procura acumular os frutos da jornada',corrupto:'negocia princípios em troca de vantagens',intimidador:'impõe sua presença nas negociações',egoísta:'coloca seus interesses em primeiro lugar'};
 return 'Nesta crônica, sua existência '+paths[ranked[0].k]+'. As escolhas deixaram estas marcas — '+marks.join(', ')+'. Em Aeterna, as suas escolhas revelam quem você é.';
}
window.aeterna23={summary,prepare,record,render,personality,reservedMemories};
})();

