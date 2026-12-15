(()=>{'use strict';
const traits=['coragem','compaixão','ambição','prudência','lealdade','astúcia',"mentiroso","traidor","manipulador","impiedoso","vingativo","oportunista","ganancioso","corrupto","intimidador","egoísta"];
const day=()=>Math.max(1,Math.min(62,Number(state.realDay)||1));
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
function data(){return state.p23??={entries:[],pending:[],lastSeedDay:0,serial:0};}
function dominant(){const t=state.p22?.traits||{};const ranked=traits.slice().sort((a,b)=>(t[b]||0)-(t[a]||0));return (t[ranked[0]]||0)>=5?ranked[0]:null;}
const echoes={coragem:'Uma presença reconhece sua disposição de enfrentar o desconhecido.',compaixão:'Uma presença recorda a atenção que você dedicou aos outros.',ambição:'Uma presença percebe sua busca por novos horizontes.',prudência:'Uma presença reconhece seu cuidado diante do risco.',lealdade:'Uma presença recorda os compromissos que você assumiu.',astúcia:'Uma presença reconhece sua habilidade de encontrar outros caminhos.'};
Object.assign(echoes,{"mentiroso":"Uma presença recorda uma versão dos fatos que você inventou.","traidor":"Uma presença recorda um compromisso que você rompeu.","manipulador":"Uma presença recorda como você influenciou uma decisão.","impiedoso":"Uma presença recorda sua recusa em conceder misericórdia.","vingativo":"Uma presença recorda uma antiga ofensa que você decidiu cobrar.","oportunista":"Uma presença recorda a oportunidade que você aproveitou.","ganancioso":"Uma presença recorda sua busca por riquezas.","corrupto":"Uma presença recorda uma vantagem negociada em segredo.","intimidador":"Uma presença recorda a pressão que você exerceu.","egoísta":"Uma presença recorda a prioridade que você deu aos próprios interesses."});
const returns={
traidor:'Uma presença ligada ao antigo acordo reconhece você. A notícia de sua decisão circulou entre os negociadores.',
corrupto:'Um emissário adulto de bronze reconhece o precedente da negociação secreta e menciona que outros comerciantes souberam dela.',
mentiroso:'Um arquivista adulto de cristal menciona que encontrou versões divergentes daquele relato.',
manipulador:'Uma presença adulta de névoa recorda a influência que você exerceu sobre a antiga negociação.',
oportunista:'Um mercador adulto de âmbar recorda a oportunidade que você aproveitou e comenta que agora observa seus negócios com atenção.',
ganancioso:'Um avaliador adulto de quartzo menciona que sua antiga negociação se tornou conhecida entre os colecionadores.',
intimidador:'Um emissário adulto de ferro recorda a pressão exercida na antiga disputa.',
egoísta:'Uma presença adulta de pedra recorda que você priorizou seus próprios interesses.',
lealdade:'Um emissário adulto de prata recorda o compromisso que você manteve.',
compaixão:'Uma presença adulta de luz recorda a ajuda que você ofereceu.'
};
function prepare(k,scene){const d=data(), n=day();const allowed=['exp','fenda','ancestral','prova'];if(!allowed.includes(k))return scene;
const pending=d.pending.find(m=>!m.resolved&&m.due<=n&&!m.offered);
// Reserve only once; if a session is abandoned, make the memory eligible again next day.
const m=pending&&!pending.offered?pending:d.pending.find(m=>!m.resolved&&m.due<=n&&m.offered<n);
if(m){m.offered=n;return {...scene,memoryId:m.id,prompt:`Uma lembrança do dia ${m.day} retorna. Naquela ocasião, você decidiu: “${m.choice}”. ${returns[m.trait]||echoes[m.trait]||'O passado encontra seu caminho até você.'} Agora, uma nova situação exige sua atenção. ${scene.prompt}`};}
const t=dominant();if(t&&Number(scene.id.split('-').pop())%5===0)return {...scene,prompt:`${echoes[t]} ${scene.prompt}`};return scene;}
function record(c,scene){if(!scene||!c)return;const recognized=traits.includes(c.trait);if(!recognized&&!scene.memoryId)return;const d=data(),n=day();if(scene.memoryId){const m=d.pending.find(x=>x.id===scene.memoryId&&!x.resolved);if(m){m.resolved=true;d.entries.push({day:n,title:'O passado retorna',text:`A lembrança do dia ${m.day} encontrou um novo desfecho: ${c.label}.`,trait:c.trait});}}
else if(recognized&&d.lastSeedDay!==n&&n<62){d.lastSeedDay=n;const id='mem-'+n+'-'+(++d.serial);d.entries.push({day:n,title:'Uma escolha que permanece',text:`${scene.prompt} Sua decisão: ${c.label}.`,trait:c.trait});d.pending.push({id,day:n,due:Math.min(62,n+(n>=56?1:3+Math.floor(Math.random()*5))),choice:c.label,trait:c.trait,resolved:false});}
d.entries=d.entries.slice(-150);d.pending=d.pending.filter(m=>!m.resolved).slice(-62);render();}
const traitLabels={coragem:'Corajoso',compaixão:'Compassivo',ambição:'Ambicioso',prudência:'Prudente',lealdade:'Leal',astúcia:'Astuto'};
function personality(t){
 const ranked=traits.map(k=>({k,n:Math.max(0,Number(t[k])||0)})).filter(x=>x.n>0).sort((a,b)=>b.n-a.n);
 const total=ranked.reduce((sum,x)=>sum+x.n,0);
 return ranked.map(x=>({...x,pct:100*x.n/total}));
}
function render(){const el=document.getElementById('p23Diary');if(!el||!state?.initialized)return;const d=data(),t=state.p22?.traits||{};const ranked=personality(t);const history=(state.expeditionHistory||[]).slice(0,10);el.innerHTML='<h2>Diário da Existência</h2><h3>Personalidade da Persona</h3><p>Sua personalidade é moldada pelas escolhas que você faz ao longo das missões.</p>'+ (ranked.length?ranked.map(x=>{const label=traitLabels[x.k]||x.k.charAt(0).toUpperCase()+x.k.slice(1);const pct=x.pct.toLocaleString('pt-BR',{maximumFractionDigits:2});return '<div style="margin:10px 0"><div style="display:flex;justify-content:space-between;gap:12px"><span>'+esc(label)+'</span><strong>'+esc(pct)+'%</strong></div><div style="height:7px;background:#202D40;border-radius:8px;overflow:hidden;margin-top:5px"><div style="height:100%;background:#D4B675;width:'+x.pct+'%"></div></div></div>';}).join(''):'<p>Sua personalidade ainda está se revelando.</p>')+'<h3>Memórias da jornada</h3>'+ (d.entries.length?d.entries.slice().reverse().map(e=>'<details><summary>Dia '+esc(e.day)+' · '+esc(e.title)+'</summary><p>'+esc(e.text)+'</p></details>').join(''):'<p>As próximas decisões começarão a escrever seu diário.</p>')+(history.length?'<h3>Expedições anteriores</h3>'+history.map(e=>'<p>Dia '+esc(e.day)+' · '+esc(e.title)+' · '+esc(e.points)+' Passos</p>').join(''):'');}
window.aeterna23={prepare,record,render};
})();
