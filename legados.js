// Os tabuleiros premiados vêm do servidor. O treino usa apenas dados locais.
const Legados=(()=>{
  const games=['Precisão do Firmamento','Os Cristais Perdidos','A Grande Corrente'];
  const tiers=['Aprendiz','Intermediário','Avançado','Ancestral','Lendário'];
  const prizes=[5,8,12,16,20];
  const themes={
    alvor:['cristal','Cristais opalinos','#a9ffff'],nyxel:['sombras','Firmamento','#c7acff'],
    ametis:['montanhas','Cristais das profundezas','#eaabff'],solis:['amaravati','Energia solar','#ffdd81'],
    zefiro:['montanhas','Ventos e vestígios ancestrais','#c0efff'],florael:['floresta','Raízes e natureza','#9bfbb3'],
    coralim:['vulcao','Chamas','#ff9976'],rosalia:['floresta','Lembranças','#ffbad1'],
    aquaris:['oceano','Correntes energéticas','#6aebff'],rubion:['cristal','Contenção prismática','#ffa0b7']
  };
  const random=n=>Math.floor(Math.random()*n);
  function deck(n){
    const a=Array.from({length:n},(_,i)=>i);
    for(let i=n-1;i>0;i--){const j=random(i+1);[a[i],a[j]]=[a[j],a[i]];}
    return a;
  }
  function rules(g,l){
    const i=l-1;
    return {seconds:(g===1?50:65)-5*l,goal:20+5*l,life:1700-200*l,errors:[5,4,3,3,2][i],
      n:g===2?[7,8,9,10,12][i]:4+l,real:3+l,digs:18+2*l,targets:[1,2,2,3,3][i],reward:prizes[i]};
  }
  const rotate=m=>((m<<1)|(m>>3))&15;
  function powered(tiles,n){
    const lit=new Set([0]);
    for(const i of lit){
      [-n,1,n,-1].forEach((step,d)=>{
        if(d===1&&i%n===n-1||d===3&&i%n===0)return;
        const j=i+step;
        if((tiles[i]&(1<<d))&&(tiles[j]&(1<<((d+2)%4))))lit.add(j);
      });
    }
    return lit;
  }
  function training(g,l){
    const {n,real,targets}=rules(g,l);
    if(g===1)return {cells:deck(60)};
    if(g===2)return {cells:deck(n*n).slice(0,real+Math.max(0,l-2))};
    const tiles=Array(n*n).fill(0);
    for(let i=1;i<tiles.length;i++){
      const left=i<n||(i%n&&random(2));
      tiles[i]=left?8:1;
      tiles[i-(left?1:n)]|=left?2:4;
    }
    const ends=deck(n-1).slice(0,targets).map(k=>(k+2)*n);
    for(let i=1;i<tiles.length;i++)for(let k=random(4);k;k--)tiles[i]=rotate(tiles[i]);
    for(const [i,bit] of [[1,8],[n,1]])while(tiles[i]&bit)tiles[i]=rotate(tiles[i]);
    return {tiles,targets:ends};
  }
  function clue(cell,remaining,n){
    const dx=x=>x%n-cell%n,dy=x=>Math.floor(x/n)-Math.floor(cell/n);
    const distance=x=>Math.abs(dx(x))+Math.abs(dy(x));
    const near=remaining.reduce((a,b)=>distance(a)<=distance(b)?a:b);
    return (dy(near)<0?'↑':dy(near)>0?'↓':'')+(dx(near)<0?'←':dx(near)>0?'→':'')+distance(near);
  }
  return {games,tiers,prizes,themes,rules,rotate,powered,training,clue};
})();
