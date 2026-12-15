(()=>{'use strict';
const traits=['coragem','compaixão','ambição','prudência','lealdade','astúcia'];
const day=()=>Math.max(1,Math.min(62,Number(state.realDay)||1));
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
function data(){return state.p23??={entries:[],pending:[],lastSeedDay:0,serial:0};}
function dominant(){const t=state.p22?.traits||{};const ranked=traits.slice().sort((a,b)=>(t[b]||0)-(t[a]||0));return (t[ranked[0]]||0)>=5?ranked[0]:null;}
const echoes={coragem:'Uma presença reconhece sua disposição de enfrentar o desconhecido.',compaixão:'Uma presença recorda a atenção que você dedicou aos outros.',ambição:'Uma presença percebe sua busca por novos horizontes.',prudência:'Uma presença reconhece seu cuidado diante do risco.',lealdade:'Uma presença recorda os compromissos que você assumiu.',astúcia:'Uma presença reconhece sua habilidade de encontrar outros caminhos.'};
function prepare(k,scene){const d=data(), n=day();const allowed=['exp','fenda','ancestral','prova'];if(!allowed.includes(k))return scene;
const pending=d.pending.find(m=>!m.resolved&&m.due<=n&&!m.offered);
// Reserve only once; if a session is abandoned, make the memory eligible again next day.
const m=pending&&!pending.offered?pending:d.pending.find(m=>!m.resolved&&m.due<=n&&m.offered<n);
if(m){m.offered=n;return {...scene,memoryId:m.id,prompt:`Uma lembrança do dia ${m.day} retorna. Naquela ocasião, você decidiu: “${m.choice}”. ${echoes[m.trait]||'O passado encontra seu caminho até você.'} Agora, uma nova situação exige sua atenção. ${scene.prompt}`};}
const t=dominant();if(t&&Number(scene.id.split('-').pop())%5===0)return {...scene,prompt:`${echoes[t]} ${scene.prompt}`};return scene;}
function record(c,scene){if(!scene||!traits.includes(c.trait))return;const d=data(),n=day();if(scene.memoryId){const m=d.pending.find(x=>x.id===scene.memoryId&&!x.resolved);if(m){m.resolved=true;d.entries.push({day:n,title:'O passado retorna',text:`A lembrança do dia ${m.day} encontrou um novo desfecho: ${c.label}.`,trait:c.trait});}}
else if(d.lastSeedDay!==n&&n<62){d.lastSeedDay=n;const id='mem-'+n+'-'+(++d.serial);d.entries.push({day:n,title:'Uma escolha que permanece',text:`${scene.prompt} Sua decisão: ${c.label}.`,trait:c.trait});d.pending.push({id,day:n,due:Math.min(62,n+(n>=56?1:3+Math.floor(Math.random()*5))),choice:c.label,trait:c.trait,resolved:false});}
d.entries=d.entries.slice(-150);d.pending=d.pending.filter(m=>!m.resolved).slice(-62);render();}
function render(){const el=document.getElementById('p23Diary');if(!el||!state?.initialized)return;const d=data(),t=state.p22?.traits||{};const total=traits.reduce((s,k)=>s+(Number(t[k])||0),0);const history=(state.expeditionHistory||[]).slice(0,10);el.innerHTML='<h2>Diário da Existência</h2><p>Nem todas as escolhas desaparecem com o tempo.</p><h3>Traços que despertam</h3>'+ (total<5?'<p>Sua personalidade ainda está se revelando.</p>':traits.map(k=>`<p>${esc(k.charAt(0).toUpperCase()+k.slice(1))}: ${Number(t[k]||0)>=5?'Presença marcante':Number(t[k]||0)>0?'Em formação':'Ainda silenciosa'}</p>`).join(''))+'<h3>Memórias da jornada</h3>'+ (d.entries.length?d.entries.slice().reverse().map(e=>`<details><summary>Dia ${e.day} · ${esc(e.title)}</summary><p>${esc(e.text)}</p></details>`).join(''):'<p>As próximas decisões começarão a escrever seu diário.</p>')+(history.length?'<h3>Expedições anteriores</h3>'+history.map(e=>`<p>Dia ${esc(e.day)} · ${esc(e.title)} · ${esc(e.points)} Passos</p>`).join(''):'');}
window.aeterna23={prepare,record,render};
})();
