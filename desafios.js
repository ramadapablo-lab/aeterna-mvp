// A interface só apresenta os estímulos. O servidor resolve a tentativa.
const Desafios=(()=>{
  const names=['Sequências lógicas','Memória visual','Decifração de símbolos','Conexão de caminhos','Identificação de padrões','Reconstrução de runas'];
  const help=[
    'Descubra os dois saltos alternados e continue a sequência.',
    'Memorize as posições iluminadas. Quando as luzes se apagarem, você terá 30 segundos para repetir a ordem.',
    'Use a chave para converter cada par de símbolos em dois algarismos.',
    'Ligue a origem ao destino pelas setas. Use exatamente as etapas indicadas.',
    'Gire todas as luzes pelo mesmo número de casas a cada passo.',
    'Espelhe cada faixa da esquerda para a direita. Monte de cima para baixo.'
  ];
  const glyphs=['◆','▲','●','★','☾','✚'];
  const letter=n=>String.fromCharCode(64+n);
  const dots=(mask,ring=false)=>{
    const order=ring?[7,0,1,6,-1,2,5,4,3]:[0,1,2,3,4];
    return '<span class="'+(ring?'orbit':'strip')+'">'+order.map(i=>
      '<i class="'+(i<0?'center':mask&(1<<i)?'lit':'')+'"></i>').join('')+'</span>';
  };
  function face(z,v){
    if(z===2)return '✧';
    if(z===4)return letter(Math.floor(v/100))+'→'+letter(v%100);
    if(z===5)return dots(v,true);
    if(z===6)return dots(v);
    return String(v);
  }
  function cue(z,b){
    const h=b.hints;
    switch(z){
      case 1:return h.join(' · ')+' · ?';
      case 2:return '<span id="echo">Observe as luzes</span>';
      case 3:return glyphs.map((g,i)=>g+h[i]).join(' ')+'<br>'+b.cipher.map(v=>glyphs[Math.floor(v/10)-1]+glyphs[v%10-1]).join(' ');
      case 4:return letter(h[0])+' → '+letter(h[1])+' · '+b.count+' etapas';
      case 5:return dots(h[0],true)+' '+(h[1]<4?'↻ horário':'↺ anti-horário')+' · '+Math.min(h[1],8-h[1])+' por passo';
      case 6:return '<span class="sigil">'+Array.from({length:b.count},(_,r)=>dots(h.reduce((m,c,i)=>m|(((c>>r)&1)<<i),0))).join('')+'</span>';
    }
  }
  function layout(p,button){
    const b=p.board,z=p.region;
    const cards=b.cards.map((v,i)=>button(face(z,v),'data-piece='+(i+1))).join('');
    return '<header>'+button('Sair','data-close')+'<output></output></header>'+
      '<h3>'+names[z-1]+'</h3><div class="rule">'+help[z-1]+'</div>'+
      '<div class="cue">'+cue(z,b)+'</div><div id="sequence"></div>'+
      '<div class="tiles">'+cards+'</div><footer>'+button('Desfazer','data-back')+button('Confirmar','data-finish',true)+'</footer>';
  }
  function draw(box,p,picks,now){
    const b=p.board,z=p.region;
    const showing=b.flash && now<b.hideAt;
    const echo=box.querySelector('#echo');
    if(echo){
      echo.textContent=showing?'Memorize · '+Math.ceil((b.hideAt-now)/1000)+'s':'Repita as posições na ordem';
      if(!showing)delete b.flash;
    }
    box.querySelectorAll('[data-piece]').forEach(btn=>{
      const i=+btn.dataset.piece;
      const rank=showing?b.flash.indexOf(b.cards[i-1]):picks.indexOf(i);
      if(z===2)btn.textContent=rank<0?'✧':String(rank+1);
      btn.classList.toggle('flash',!!showing&&rank>=0);
      btn.disabled=!!showing||picks.includes(i)||picks.length===b.count;
    });
    box.querySelector('#sequence').innerHTML=Array.from({length:b.count},(_,i)=>{
      const id=picks[i];
      return '<span>'+(id?(z===2?'◆':face(z,b.cards[id-1])):'·')+'</span>';
    }).join('');
    box.querySelector('[data-back]').disabled=!picks.length;
    box.querySelector('[data-finish]').disabled=picks.length!==b.count;
  }
  return {names,help,layout,draw};
})();
