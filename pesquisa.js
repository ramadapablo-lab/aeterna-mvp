// Campos independentes, sem persistir pesquisas ou copiar listas autorizadas.
const Pesquisa=(()=>{
  const terms=new Map();
  const normalize=s=>String(s??'').normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().trim().replace(/\s+/g,' ');
  function field(root,draw){
    const id=root.id;
    let input=document.getElementById('buscar-'+id);
    if(!input){
      const bar=document.createElement('div');
      bar.className='busca-reino';
      bar.innerHTML='<input type="search" autocomplete="off" aria-label="Pesquisar jogador por nome" placeholder="Pesquisar jogador por nome"><button type="button" class="secondary small-btn">Limpar</button><small role="status"></small>';
      root.before(bar);
      input=bar.firstChild;
      input.id='buscar-'+id;
      input.value=terms.get(id)||'';
      bar.querySelector('button').onclick=()=>{input.value='';input.oninput();input.focus();};
    }
    input.oninput=()=>{terms.set(id,input.value);draw();};
    return normalize(input.value);
  }
  function filter(id,rows,draw){
    const q=field(document.getElementById(id),draw);
    return q?rows.filter(r=>normalize(r.name).includes(q)):rows;
  }
  function nodes(root,selector){
    function draw(){
      const q=field(root,draw);
      let count=0;
      for(const row of root.children){
        const name=selector?row.querySelector(selector)?.textContent:row.dataset.player;
        if(name==null)continue;
        row.hidden=!!q&&!normalize(name).includes(q);
        if(!row.hidden)count++;
      }
      document.getElementById('buscar-'+root.id).parentNode.lastChild.textContent=q&&!count?'Nenhum jogador encontrado.':'';
    }
    draw();
  }
  return {filter,nodes,active:id=>!!normalize(terms.get(id))};
})();
