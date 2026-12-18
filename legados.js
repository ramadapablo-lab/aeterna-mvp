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
    if(g===2&&(!Number.isInteger(l)||l<1||l>4))throw RangeError("Nível indisponível");
    const i=l-1;
    return {seconds:g===3?135-15*l:g===2?60:50-5*l,goal:20+5*l,life:1700-200*l,errors:[5,4,3,3,2][i],
      n:g===2?[6,7,8,8][i]:4+l,pits:4+i,lives:3+i,real:3+l,digs:18+2*l,targets:[1,2,2,3,3][i],reward:prizes[i]};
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
  // Máscaras sem orientação resolvida. Destinos de 0 a n²−1.
  const circuits=[[["6777155173571515333131351",[24]],
    ["6755153771735735511113551",[24]],
    ["6755153773735515153131351",[24]],
    ["6777151531713537571531311",[24]],
    ["6757353115757157331113551",[24]],
    ["6757157331557715153331311",[24]],
    ["6575373331533737155131131",[24]],
    ["6557177333557115175131351",[24]],
    ["6557175371735335533113131",[24]],
    ["6557175333737155133135131",[24]],
    ["6575173353577355511513511",[24]],
    ["6755353711733515755313511",[24]]],[["657571737173557355515151717333311311",[29,23]],
    ["675573537111737573517151733171135131",[23,29]],
    ["655751771371575133577531557173113111",[11,29]],
    ["657553733511575753571315537711311351",[11,23]],
    ["657771711571753531715373713311351351",[35,11]],
    ["657553717711731353577515553735131111",[17,35]],
    ["657571733331531771771531571771131131",[29,11]],
    ["655551757753715711715353737711111351",[11,29]],
    ["677751515351733573535115757715311311",[29,11]],
    ["657571713131777571517131717571313131",[11,29]],
    ["655751773771515131717551717553313511",[35,29]],
    ["675753533715731711533351717551313551",[35,29]]],[["6557751751177177531335337511715755171135733555111",[13,48]],
    ["6575751737135355755155137735751111175555513555551",[48,34]],
    ["6577773731115553573157511711775375353117153551311",[13,41]],
    ["6777753551173553531557737111511375177717731131111",[48,41]],
    ["6575773737151151713717375373557155555315111351351",[48,41]],
    ["6755773537311571137117553373771711553175153513511",[34,20]],
    ["6777753511533175173337731715553333557171551313111",[48,41]],
    ["6557573751315175751337177735715511571535353135111",[48,41]],
    ["6755571535537375735117151351733755353337313131131",[13,41]],
    ["6775573517511173375715733371557157351731153113511",[48,27]],
    ["6575773733151157537535735711555537155571731113111",[34,20]],
    ["6575573717511173775735553311513177177531331313511",[34,20]]],[["6557577377131151537771337351771151311753777717355113355135511131",[55,23,39]],
    ["6557557377377111555577715515117357177151573533735557111111135551",[23,47,55]],
    ["6557577375333551713111717777713351117535757333557153151531351311",[47,31,15]],
    ["6557555175177573753533557157351173551353551355315777717111113131",[15,39,23]],
    ["6577575371133711757113737177715573157151571171735373315131135131",[39,63,31]],
    ["6577757373553351511711717537717171157333771117355757351113111351",[31,23,47]],
    ["6777555355577715511117117777335355517715557157155131531535513511",[39,47,15]],
    ["6755757157513173537753557113355175511131775575735751315513555111",[15,63,39]],
    ["6775577151373133751175157553373177173573573151115171755331313511",[15,39,63]],
    ["6777575355133715575357355731115155755131513577717773157111131131",[23,31,63]],
    ["6557557375375151715771717151733173331753573717115113375135511351",[15,23,47]],
    ["6555777177511171575551715777533355533735513155157573571131111351",[15,23,55]]],[["657555551737775753551531715571753711573715353551333531575175171577375331111131351",[26,71,80]],
    ["655757771753711533711351335757777115735117735553535515575315315571317715135511311",[17,71,80]],
    ["655777751773551351511137573777713311511773771771555533573115315517513711313551351",[62,35,80]],
    ["657757571711713173771757351573735131511553573753135151713575333755331335351355111",[71,80,62]],
    ["655757553753713511711357553755533511757335771731771133571175531575137331135511351",[35,26,17]],
    ["657577551717113553717755735715753115711333735777373155511153355755171155355135111",[80,17,26]],
    ["677575751557131773513553555757711155731777155573153115517137731713531533355131311",[26,80,35]],
    ["677775773555571111511177553755117731757535533717155731717151531713371771351131131",[44,80,53]],
    ["677555551517777551735517753555311711517553753733515735535535155777313315111351311",[17,44,71]],
    ["655755773773753555511315555755515555755711551771351133575575735537171155313135111",[53,71,80]],
    ["677555553517575731733333133533317511713517753757715715711331735775131551135551131",[44,17,62]],
    ["655775573773575151515137173713537155755117351777711171511357131777537571113113131",[80,35,62]]]];
  function training(g,l){
    const {n,real,targets}=rules(g,l);
    if(g===1)return {cells:deck(60)};
    if(g===2){
      const cells=deck(n*n).slice(0,real),hints=new Set();
      for(const gem of cells){
        const choices=neighbors(gem,n).filter(i=>!cells.includes(i));
        const witness=choices[random(choices.length)];
        for(const i of [witness,...neighbors(witness,n)])if(!cells.includes(i))hints.add(i);
      }
      const free=deck(n*n).filter(i=>!cells.includes(i)&&!hints.has(i));
      if(free.length<=rules(g,l).pits)return training(g,l);
      return {cells,hints:[...hints],spare:free.pop(),pits:free.slice(0,rules(g,l).pits)};
    }
    const [pattern,ends]=circuits[l-1][random(circuits[l-1].length)];
    const tiles=Array.from(pattern,Number);
    for(let i=1;i<tiles.length;i++)for(let k=random(4);k;k--)tiles[i]=rotate(tiles[i]);
    for(const [i,bit] of [[1,8],[n,1]])while(tiles[i]&bit)tiles[i]=rotate(tiles[i]);
    return {tiles,targets:ends.slice()};
  }
  function neighbors(cell,n){
    const row=Math.floor(cell/n),col=cell%n,out=[];
    for(let y=Math.max(0,row-1);y<=Math.min(row+1,n-1);y++)
      for(let x=Math.max(0,col-1);x<=Math.min(col+1,n-1);x++)
        if(y*n+x!==cell)out.push(y*n+x);
    return out;
  }
  function clue(cell,left,n){
    return neighbors(cell,n).filter(i=>left.includes(i)).length;
  }
  function field(board,moves,n){
    const {cells,hints,pits,spare}=board;
    const open=new Set(moves.length?[...moves,...hints]:[]);
    const cracks=pits.map(i=>i===moves[0]?spare:i);
    const falls=moves.filter(i=>cracks.includes(i)).length;
    const left=cells.filter(i=>!open.has(i));
    return {open,falls,left,count:i=>clue(i,left,n),cracked:i=>cracks.includes(i)};
  }
  return {games,tiers,prizes,themes,rules,rotate,powered,training,clue,field};
})();
