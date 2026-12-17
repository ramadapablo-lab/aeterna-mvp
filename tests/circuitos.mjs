// Cada árvore mínima é enumerada uma vez. Acrescentar o caminho de cada
// destino até seu primeiro encontro com a árvore já ligada à fonte.
export function routes(tiles,targets,n){
 const used=tiles.map(()=>0),found=[];
 const allowed=tiles.map((mask,i)=>{
   const orientations=new Set([mask]);
   if(i)for(let k=0;k<3;k++)orientations.add(mask=((mask<<1)|(mask>>3))&15);
   return Array.from({length:16},(_,v)=>[...orientations].find(m=>(m&v)===v));
 });
 function add(k){
   if(k===targets.length){found.push(used.slice());return;}
   const start=targets[k];
   if(used[start])return add(k+1);
   const tree=used.map((v,i)=>!!v||!i);
   function walk(i){
     if(found.length>2)return;
     for(const [d,step] of [-n,1,n,-1].entries()){
       const j=i+step;
       if(!allowed[j]||d===1&&i%n===n-1||d===3&&i%n===0||used[j]&&!tree[j])continue;
       const a=used[i],b=used[j],u=a|(1<<d),v=b|(1<<((d+2)%4));
       if(!allowed[i][u]||!allowed[j][v])continue;
       used[i]=u;used[j]=v;
       if(tree[j])add(k+1);else walk(j);
       used[i]=a;used[j]=b;
     }
   }
   walk(start);
 }
 add(0);
 return found;
}

export function moves(tiles,route){
  const result=[];
  tiles.forEach((m,i)=>{
    for(let j=0;(m&route[i])!==route[i];j++){
      if(j>=3||!i)throw Error('Máscara inválida');
      m=((m<<1)|(m>>3))&15;
      result.push(i+1);
    }
  });
  return result;
}
