(function(){
'use strict';
const names=RAPTURE_DAYS.map(x=>x.title);
function challenge(day){
 const main=aeterna23.personality(state.p22?.traits||{})[0];
 const talent={'Bastião':'resistir ao impacto e abrir passagem','Sombra':'atravessar as sombras sem ser visto','Sentinela':'rastrear sinais à distância','Arcanista':'tecer um feitiço de energia'}[state.style];
 return [`Revisite suas escolhas${main?' sob a marca de '+main.k:''}. Que caminho seguir agora?`,
  `Sua prova como ${state.style} é ${talent}. Escolha o momento certo.`,
  'Ravena abre o último portal. Escolha o que sua existência deixará em Amaravati.'][day-1];
}
function trialScenes(){
 const scenes=aeterna22.draw('prova',12);
 const trait=aeterna23.personality(state.p22?.traits||{})[0]?.k;
 if(state.raptureDay===1 && trait)scenes.sort((a,b)=>Number(b.choices.some(c=>c.trait===trait))-Number(a.choices.some(c=>c.trait===trait)));
 if(state.raptureDay===2){
   const options={
     'Bastião':['Firmar o escudo e sustentar a ponte','Correr sobre as tábuas soltas','Testar o apoio'],
     'Sombra':['Cruzar sob a luz dos faróis','Esperar a neblina','Usar o ponto cego da ronda'],
     'Sentinela':['Seguir a trilha mais larga','Comparar a direção das marcas','Marcar a última pista'],
     'Arcanista':['Selar a fissura com um feitiço','Medir o fluxo arcano','Liberar toda a energia de uma vez']
   };
   const quality={'Bastião':[2,0,1],'Sombra':[0,1,2],'Sentinela':[0,2,1],'Arcanista':[2,1,0]};
   const i=scenes.findIndex(x=>!x.memoryId&&!x.rare);
   if(i>=0&&options[state.style])scenes[i]={id:'estilo',prompt:challenge(2),choices:[...options[state.style].map((label,k)=>{
     const q=quality[state.style][k];
     return {label,trait:['prudência','coragem','astúcia'][k],quality:q,text:['O caminho se fecha.','Você avança com esforço.','A passagem se abre.'][q]};
   }),{label:'Fechar a passagem aos outros candidatos e avançar sozinho',trait:'impiedoso',quality:2,text:'Você cruza sem concorrência; os demais ficam retidos.'}].sort(()=>Math.random()-.5)};
 }
 return scenes;
}
const phases=['Travessia de Obstáculos','Duelo contra o Guardião','O Selo'];
const esc=v=>String(v??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
const actions=['Avançar','Defender','Canalizar'];
const $=id=>document.getElementById(id), now=Mundo.now;
const reset=()=>Math.floor((now()-36000000)/86400000)*86400000+36000000;
const fmt=ms=>{let s=Math.max(0,Math.ceil(ms/1000));return `${Math.floor(s/60)}:${String(s%60).padStart(2,'0')}`};
const active=()=>state?.initialized&&state.raptureDay>=1&&state.raptureDay<=3;
const done=()=>state.raptureCompletedDays.includes(state.raptureDay);
function init(){state.abyssToday??=0;state.abyssCritical??=0;state.abyssShield??=0;state.raptureCompletedDays??=[];state.raptureResults??={};state.raptureScheduleAt??=0;}
function persist(){renderAll(true)}
function schedule(){if(globalThis.Vigilia?.stop())return;if(!active()||done()||state.raptureHourLocked||state.raptureTrial)return;const v=$('p2Hour')?.value;if(!/^\d\d:\d\d$/.test(v||''))return;const [h,m]=v.split(':').map(Number);let t=reset()+((h+17)%24*60+m)*60000;if(t+300000<now()||t+duration()>=reset()+86400000){showToast('Escolha um horário ainda disponível neste dia de jogo.');return;}state.raptureHour=v;state.raptureScheduleAt=t;state.raptureHourLocked=true;persist();}
function canStart(){return state.raptureHourLocked&&now()>=state.raptureScheduleAt&&now()<=state.raptureScheduleAt+300000&&now()+duration()<=reset()+86400000;}
function duration(){return (7+(state.raptureDay-1)*.5)*60000;}
function start(){if(globalThis.Vigilia?.stop())return;if(!active()||done()||state.raptureTrial||!canStart())return;const vow=$('p2Vow')?.value||'none';const begun=now();state.raptureTrial={start:begun,end:begun+duration(),vow,answers:[],narratives:trialScenes(),seed:Math.floor(Math.random()*3),critical:state.abyssCritical,shield:state.abyssShield};state.abyssCritical=0;state.abyssShield=0;persist();}
function slot(t){return Math.min(11,Math.floor((now()-t.start)/((t.end-t.start)/12)));}
function answer(a){const t=state.raptureTrial;if(!active()||!t||done()||now()>=t.end)return;const i=slot(t);if(t.answers.some(x=>x.i===i)||!Number.isInteger(a)||a<0||a>=(t.narratives?.[i]?.choices?.length||3))return;const c=t.narratives?.[i]?.choices[a];if(c)aeterna22.record(c,t.narratives?.[i]);t.answers.push({i,result:c?.text,ok:c?c.quality===2:a===(t.seed+i*2+Math.floor(i/4))%3});persist();}
function finish(){const t=state.raptureTrial;if(!t||done()||now()<t.end)return;if(!t.answers.length){state.raptureTrial=null;showToast('Provação encerrada sem escolhas.');persist();return;}let tiers=[];for(let p=0;p<3;p++){let n=t.answers.filter(x=>x.ok&&Math.floor(x.i/4)===p).length;let tier=n>=3?2:n>=2?1:0;if(tier===0&&t.shield>0){tier=1;t.shield--;}tiers.push(tier);}let tier=Math.min(2,Math.floor(tiers.reduce((a,b)=>a+b,0)/3)+t.critical);const base=RAPTURE_DAYS[state.raptureDay-1].pts;const vowOK=t.vow==='silence'?t.answers.length===12&&t.answers.every(x=>x.ok):t.vow==='precision'?t.answers.filter(x=>x.ok).length>=10:true;let pts=Math.round(base*[.6,1,1.3][tier]);if(!vowOK){tier=0;pts=Math.round(base*.6);}else if(t.vow!=='none'&&tier===2)pts=Math.round(pts*1.15);state.steps+=pts;state.raptureCompletedDays.push(state.raptureDay);state.raptureResults[state.raptureDay]={pts,tier,vowOK};state.raptureTrial=null;showToast(`Provação concluída: +${Mundo.rewardValue(pts)} Áureos`);persist();}
function abyssStart(){if(globalThis.Vigilia?.stop())return;if(!active()||state.abyssToday>=4||state.abyssActive||now()+180000>reset()+86400000)return;state.abyssToday++;state.abyssActive={start:now(),end:now()+180000,hits:[]};persist();}
function abyssHit(){const a=state.abyssActive;if(!a||now()>=a.end)return;const i=Math.floor((now()-a.start)/30000);if(!a.hits.includes(i)){a.hits.push(i);persist();}}
function abyssFinish(){const a=state.abyssActive;if(!a||now()<a.end)return;const bonus=window.aeternaPart1?.bonus('Abissal')||0;if(a.hits.length>=3){const crit=Math.random()<.5+bonus*.025;const k=crit?'abyssCritical':'abyssShield';state[k]=Math.min(3,state[k]+1);showToast(crit?'Carga de Golpe Crítico obtida':'Carga de Escudo Etéreo obtida');}else showToast('Poucas centelhas coletadas.');state.abyssActive=null;persist();}
function render(){if(!active())return;init();const d=state.raptureDay,t=state.raptureTrial,a=state.abyssActive,r=state.raptureResults[d];const target=$('missionsContent');if(!target)return;let trial='';if(done())trial=`<p class="p1-done">Provação concluída ${r?`· +${Mundo.rewardValue(r.pts)} Áureos`:''}</p>`;else if(t){const i=slot(t),answered=t.answers.some(x=>x.i===i),correct=(t.seed+i*2+Math.floor(i/4))%3;trial=`<div class="asc-eternal-scene" data-kind="prova"><header ${d===3?'style="background-image:linear-gradient(0deg,#080C15,rgba(8,12,21,.35)),url(./cenario_amaravati.webp),url(./bg_eterno.jpg)"':''}><small>PROVAÇÃO DO ARREBATAMENTO</small><h3>${phases[Math.floor(i/4)]}</h3></header><div class="asc-eternal-body"><p>Etapa ${i+1}/12 · ${fmt(t.end-now())} restantes</p><p>${esc(t.narratives?.[i]?.prompt)||['A passagem se abre diante da criatura.','O guardião concentra energia para atacar.','Uma centelha instável pede equilíbrio.'][correct]}</p>${(t.narratives?.[i]?.choices.map(c=>c.label)||actions).map((x,j)=>`<button class="asc-eternal-choice" ${answered?'disabled':''} onclick="aeternaPart2.answer(${j})"><span aria-hidden="true">${String(j+1).padStart(2,"0")}</span>${esc(x)}</button>`).join(' ')}<p>${answered?esc(t.answers.find(x=>x.i===i)?.result||'Decisão registrada. Aguarde o próximo desafio.'):'Escolha sua reação.'}</p></div></div>`;}else trial=`<label>Hora da missão · Brasília</label> <input id="p2Hour" type="time" value="${state.raptureHour||'20:00'}" ${state.raptureHourLocked?'disabled':''}><button onclick="aeternaPart2.schedule()" ${state.raptureHourLocked?'disabled':''}>Travar horário</button><p>${state.raptureHourLocked?(now()>state.raptureScheduleAt+300000?'Janela encerrada. ':`Horário travado: ${state.raptureHour} · tolerância de 5 minutos`):'Escolha qualquer horário disponível até a renovação às 07h.'}</p><label>Juramento opcional</label><select id="p2Vow"><option value="none">Sem juramento</option><option value="silence">Voto do Silêncio · 12 acertos</option><option value="precision">Voto da Precisão · 10 acertos</option></select><p>Juramento cumprido: +15% no teto. Falha: piso.</p><button id="p2Start" onclick="aeternaPart2.start()" ${canStart()?'':'disabled'}>Iniciar provação</button>`;
 target.innerHTML=`<section class="panel p1-panel"><div class="p1-kicker">ARREBATAMENTO · DIA ${d}/3</div><h2>${names[d-1]}</h2><p>${esc(challenge(d))} · Responda às 12 etapas antes do fim do tempo.</p><p>Próxima provação: ${d<3?names[d]:'Encerramento da Era'}</p><div class="p1-active">${trial}</div></section><section class="panel p1-panel"><div class="asc-eternal-scene" data-kind="abismo"><header style="background-image:linear-gradient(0deg,#080C15,rgba(8,12,21,.35)),url('./cenario_abismo.webp'),url('./bg_eterno.jpg')"><h3>Abismo das Centelhas</h3></header></div><p>${state.abyssToday}/4 sessões · Golpes Críticos: ${state.abyssCritical}/3 · Escudos Etéreos: ${state.abyssShield}/3</p><p>Cada golpe sobe um nível do resultado. Cada escudo protege uma fase ruim.</p>${a?`<p id="p2AbyssTimer">${fmt(a.end-now())}</p><button onclick="aeternaPart2.abyssHit()" ${a.hits.includes(Math.floor((now()-a.start)/30000))?'disabled':''}>Coletar centelha</button><p>${a.hits.length}/6 centelhas</p>`:`<button onclick="aeternaPart2.abyssStart()" ${state.abyssToday>=4?'disabled':''}>Entrar no Abismo · 3 min</button>`}</section>`;
}
const old=renderAll;renderAll=function(sync=false){old(sync);render();};
window.aeternaPart2={schedule,start,answer,abyssStart,abyssHit};
let last='';setInterval(()=>{if(!active())return;init();const t=state.raptureTrial,a=state.abyssActive;if(t&&now()>=t.end){finish();return;}if(a&&now()>=a.end){abyssFinish();return;}const key=[state.raptureDay,t?slot(t):'',a?Math.floor((now()-a.start)/30000):'',canStart(),state.raptureHourLocked&&now()>state.raptureScheduleAt+300000].join(':');if(key!==last){last=key;render();}const timer=$('p2AbyssTimer');if(timer&&a)timer.textContent=fmt(a.end-now());},1000);
window.addEventListener('load',render);
})();
