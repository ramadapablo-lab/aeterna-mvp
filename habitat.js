globalThis.Habitat = (() => {
  const pieces = {arch:'Arco de pedra',garden:'Jardim de cristais',fountain:'Fonte de Amaravati'};
  // Centro horizontal, largura útil e início do piso, em % da arte 4:3.
  const grounds = {
    alvor:[[49,59,69],[50,53,75],[50,50,84],[50,60,84]],
    nyxel:[[50,68,69],[50,68,70],[50,46,77],[50,42,79]],
    ametis:[[33,45,76],[33,44,76],[36,48,79],[33,43,81]],
    solis:[[38,47,77],[34,46,79],[30,43,83],[30,43,84]],
    zefiro:[[49,72,76],[42,48,73],[35,40,76],[32,38,76]],
    florael:[[40,54,69],[40,54,69],[50,45,84],[50,49,85]],
    coralim:[[50,65,70],[50,65,70],[50,43,82],[50,42,80]],
    rosalia:[[54,65,78],[55,63,78],[50,64,79],[50,49,83]],
    aquaris:[[50,62,75],[50,62,76],[50,62,76],[50,45,85]],
    rubion:[[43,60,77],[43,60,77],[34,47,84],[46,45,84]]
  };
  function scene(p,n,places={},page=0,edit=false){
    const [cx,w,y]=grounds[p][n-1];
    let html='<div class="aetScene"><img class="aetGround" alt="Habitat de '+ArteReino.people[p]+' · nível '+n+'" src="'+ArteReino.home(p,n)+'" loading="lazy">';
    for(let i=0;i<Math.min(8,[8,12,18,24][n-1]-page*8);i++){
      const slot=page*8+i+1,id=places['d'+slot],row=i>>2;
      const x=cx+((i%4)-1.5)*w/4+(row?1:-1)*w/23;
      const pos='left:'+x+'%;top:'+(y+row*Math.min(13,96-y))+'%;width:'+Math.min(13,w*(row ? .213 : .18))+'%';
      if(Object.hasOwn(pieces,id))html+='<img class="aetPiece" style="'+pos+'" alt="'+pieces[id]+' · espaço '+slot+'" src="'+ArteReino.url('decoracoes/'+id)+'">';
      if(edit)html+='<button type="button" class="aetSpot" data-spot="'+slot+'" aria-label="Espaço '+slot+', '+(Object.hasOwn(pieces,id)?pieces[id]:'livre')+'" style="'+pos+'">'+slot+'</button>';
    }
    return html+'</div>';
  }
  function mount(p,owner,code){
    const root=document.getElementById('aetPreview');
    if(!root)return;
    if(!owner||!code||!Object.hasOwn(grounds,p)){root.replaceChildren();delete root.dataset.identity;return}
    const key='aet:preview:'+owner+':'+code+':'+p;
    if(root.dataset.identity===key)return;
    root.dataset.identity=key;
    let n=1,page=0,brush='',saved=true,draft={};
    try{const raw=JSON.parse(localStorage.getItem(key));if(raw&&typeof raw==='object'&&!Array.isArray(raw)){draft=raw;n=[1,2,3,4].includes(raw.level)?raw.level:1}}catch{saved=false}
    const button=(k,v,t,active)=>'<button type="button" class="secondary" data-'+k+'="'+v+'" aria-pressed="'+active+'">'+t+'</button>';
    function draw(){
      const groups=Math.ceil([8,12,18,24][n-1]/8);
      const places=draft[n]||{};
      root.innerHTML='<h2>Meu habitat · '+ArteReino.people[p]+'</h2><p class="desc">Prévia livre dos níveis. '+(saved?'Salva só neste navegador.':'Armazenamento indisponível.')+' Sem gasto de recursos.</p>'+
       '<div class="aetBar">'+['I','II','III','IV'].map((t,i)=>button('level',i+1,'Nível '+t,n===i+1)).join('')+'</div>'+
       scene(p,n,places,page,!!brush)+
       (groups>1?'<div class="aetBar">'+Array.from({length:groups},(_,i)=>button('group',i,'Espaços '+(i*8+1)+'–'+Math.min(i*8+8,[8,12,18,24][n-1]),page===i)).join('')+'</div>':'')+
       '<div class="aetBar">'+Object.entries(pieces).map(([k,t])=>button('piece',k,t,brush===k)).join('')+button('piece','remove','Retirar',brush==='remove')+(brush?button('piece','','Concluir',false):'')+'</div>'+
       '<p class="desc">'+(brush?'Toque no número do espaço.':'Escolha uma peça para decorar.')+'</p>';
    }
    root.onclick=e=>{
      const b=e.target.closest('button');if(!b)return;
      const d=b.dataset;
      if(d.level){n=+d.level;page=0;draft.level=n}
      else if(d.group)page=+d.group;
      else if(d.piece!==undefined)brush=brush===d.piece?'':d.piece;
      else if(d.spot&&brush){
        if(!draft[n]||typeof draft[n]!=='object')draft[n]={};
        if(brush==='remove')delete draft[n]['d'+d.spot];else draft[n]['d'+d.spot]=brush;
      }else return;
      try{localStorage.setItem(key,JSON.stringify(draft));saved=true}catch{saved=false}
      draw();
    };
    draw();
  }
  return {mount,scene};
})();
