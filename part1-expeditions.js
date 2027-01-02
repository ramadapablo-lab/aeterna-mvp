/* Crônicas de Aeterna — Parte 1: Expedições, Farm, Runas e calendário diário.
   Integração aditiva: preserva o HTML/CSS e os sistemas existentes. */
(function () {
  'use strict';

  const PART1 = {
    dailyCap: Mundo.rules.limit,
    initialCharges: Mundo.rules.capacity,
    maxCharges: Mundo.rules.capacity,
    rechargeMs: Mundo.rules.regen,
    farmCap: 4,
    farmDurationMs: 150 * 1000,

    goalExpeditions: 350,
    points: Mundo.rules.points,
    styleScenes: {
      'Bastião': {
        title: 'Patrulha da Muralha', place: 'Muralha de Âmbar', enemy: 'Batedor da Fenda',
        ability: 'Escudo de Ferro', intro: 'Sinais de impacto surgem nas pedras da muralha. Algo se aproxima pela névoa.',
        rounds: [
          { prompt: 'Uma criatura tenta romper o portão lateral. Como você reage?', choices: [
            { label: 'Firmar o escudo e proteger a passagem', quality: 2, text: 'Você absorve o impacto e mantém a formação.' },
            { label: 'Avançar sem observar o terreno', quality: 0, text: 'O avanço precipitado abre uma brecha na defesa.' },
            { label: 'Recuar e reorganizar a patrulha', quality: 1, text: 'A equipe se recompõe, mas perde terreno.' }
          ]},
          { prompt: 'O batedor deixa a guarda aberta por um instante. Qual é sua decisão?', choices: [
            { label: 'Contra-atacar no momento certo', quality: 2, text: 'O contra-golpe encerra a ameaça.' },
            { label: 'Perseguir sem cobertura', quality: 0, text: 'A perseguição custa energia e vantagem.' },
            { label: 'Manter a posição e observar', quality: 1, text: 'Você evita o pior e conclui a patrulha com cautela.' }
          ]}
        ]
      },
      'Sombra': {
        title: 'Infiltração nas Ruínas', place: 'Ruínas Veladas', enemy: 'Vigia Espectral',
        ability: 'Emboscada', intro: 'Passagens estreitas cortam as ruínas. Há movimento atrás das colunas partidas.',
        rounds: [
          { prompt: 'O vigia patrulha a entrada principal. Como atravessar?', choices: [
            { label: 'Usar a passagem lateral e ocultar os passos', quality: 2, text: 'Você cruza sem revelar sua presença.' },
            { label: 'Correr diretamente pela entrada', quality: 0, text: 'O ruído alerta os vigias.' },
            { label: 'Criar uma distração distante', quality: 1, text: 'A distração funciona, mas consome tempo.' }
          ]},
          { prompt: 'Você encontra o ponto de observação do inimigo. O que fazer?', choices: [
            { label: 'Neutralizar a ameaça com precisão', quality: 2, text: 'A emboscada é executada sem alarde.' },
            { label: 'Atacar antes de avaliar a saída', quality: 0, text: 'Você fica exposto no corredor.' },
            { label: 'Marcar a posição e contornar', quality: 1, text: 'A rota fica segura, embora mais longa.' }
          ]}
        ]
      },
      'Sentinela': {
        title: 'Vigília da Torre', place: 'Torre do Horizonte', enemy: 'Rastreador da Fenda',
        ability: 'Disparo Preciso', intro: 'Do alto da torre, você identifica rastros recentes e uma silhueta em movimento.',
        rounds: [
          { prompt: 'O alvo cruza uma área aberta. Qual é a melhor leitura?', choices: [
            { label: 'Aguardar a linha de visão limpa', quality: 2, text: 'Você identifica o alvo sem desperdiçar recursos.' },
            { label: 'Disparar às cegas', quality: 0, text: 'O disparo não encontra o alvo.' },
            { label: 'Reposicionar para ampliar o campo visual', quality: 1, text: 'A nova posição ajuda, mas atrasa a ação.' }
          ]},
          { prompt: 'O rastreador percebe sua presença. Como concluir a vigília?', choices: [
            { label: 'Fazer um disparo preciso e encerrar', quality: 2, text: 'A ameaça é afastada com precisão.' },
            { label: 'Abandonar a torre sem cobertura', quality: 0, text: 'A retirada desorganizada compromete a missão.' },
            { label: 'Sinalizar a equipe e manter distância', quality: 1, text: 'A equipe controla a situação com segurança.' }
          ]}
        ]
      },
      'Arcanista': {
        title: 'Coleta de Éter', place: 'Santuário das Centelhas', enemy: 'Eco Instável',
        ability: 'Rajada Arcana', intro: 'Fragmentos de éter vibram no ar. A energia ao redor do santuário está instável.',
        rounds: [
          { prompt: 'A primeira centelha oscila e ameaça se dissipar. Como agir?', choices: [
            { label: 'Estabilizar o fluxo antes de coletar', quality: 2, text: 'A centelha é preservada em sua forma íntegra.' },
            { label: 'Absorver toda a energia de uma vez', quality: 0, text: 'O excesso dispersa parte da energia.' },
            { label: 'Isolar a área e coletar aos poucos', quality: 1, text: 'A coleta é segura, mas incompleta.' }
          ]},
          { prompt: 'Um eco instável bloqueia o último fragmento. Qual técnica usar?', choices: [
            { label: 'Concentrar uma Rajada Arcana controlada', quality: 2, text: 'O eco se dissipa e o fragmento é recuperado.' },
            { label: 'Liberar energia sem direcionamento', quality: 0, text: 'A descarga consome energia sem resolver o bloqueio.' },
            { label: 'Desviar o fluxo e contornar o eco', quality: 1, text: 'Você conclui a coleta com rendimento parcial.' }
          ]}
        ]
      }
    },
    runes: [
      { id: 'runa_contragolpe', name: 'Runa do Contra-Golpe', desc: 'Marca a disciplina de quem transforma defesa em oportunidade.' },
      { id: 'runa_colheita', name: 'Runa da Colheita Rápida', desc: 'Símbolo dos exploradores que encontram valor nos pequenos sinais.' },
      { id: 'runa_muralha', name: 'Runa da Muralha', desc: 'Relíquia de perseverança e proteção.' },
      { id: 'runa_centelha', name: 'Runa da Centelha', desc: 'Fragmento raro da energia antiga de Aeterna.' }
    ]
  };

  const $ = (id) => document.getElementById(id);
  const now = Mundo.now;
  const safeArray = (v) => Array.isArray(v) ? v : [];
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

  function brasiliaDayKey(ts = now()) {
    const shifted = new Date(ts - 10 * 60 * 60 * 1000);
    const p = new Intl.DateTimeFormat('en-CA', { timeZone: 'UTC', year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(shifted);
    const get = (k) => p.find(x => x.type === k)?.value || '00';
    return `${get('year')}-${get('month')}-${get('day')}`;
  }
  function nextResetAt(ts = now()) {
    const [y,m,d] = brasiliaDayKey(ts).split('-').map(Number);
    return Date.UTC(y, m - 1, d + 1, 10, 0, 0);
  }
  function dayDiff(a, b) {
    const [ay,am,ad] = a.split('-').map(Number), [by,bm,bd] = b.split('-').map(Number);
    return Math.max(0, Math.floor((Date.UTC(by,bm-1,bd) - Date.UTC(ay,am-1,ad)) / 86400000));
  }
  function initPart1State() {
    const defaults = {
      dailyResetKey: null, expeditionCharges: PART1.initialCharges, expeditionChargeRegenAt: 0,
      expeditionsToday: 0, expeditionsTotal: 0, expeditionActive: null,
      expeditionHistory: [], farmSessionsToday: 0, farmActive: null,
      farmStepsToday: 0, runeInventory: [], equippedRunes: [],
      part1Version: 7, shieldExpiresAt: 0
    };
    Object.keys(defaults).forEach(k => { if (state[k] === undefined || state[k] === null) state[k] = defaults[k]; });
    if(state.part1Version<4){
      state.expeditionCharges=Math.min(PART1.maxCharges,Number(state.expeditionCharges));
      if(state.part1Version<3 && state.expeditionChargeRegenAt)state.expeditionChargeRegenAt=Math.min(state.expeditionChargeRegenAt,now()+rechargeMs());
      state.part1Version=4;
    }
    if(state.part1Version===4){
      if(state.expeditionChargeRegenAt)state.expeditionChargeRegenAt-=bonus('Vitalidade')>=6?270000:300000;
      state.part1Version=5;
    }
    if(state.part1Version===5||state.part1Version===6)state.part1Version=7;
    state.expeditionHistory = safeArray(state.expeditionHistory);
    state.runeInventory = safeArray(state.runeInventory);
    state.equippedRunes = safeArray(state.equippedRunes).slice(0,2);
    if (!state.dailyResetKey) state.dailyResetKey = brasiliaDayKey();
    if (!state.expeditionChargeRegenAt) state.expeditionChargeRegenAt = 0;
    updateShieldRemaining();
    applyDailyReset();
    applyChargeRegen();
  }
  function updateShieldRemaining() {
    const remaining = Math.max(0, Number(state.shieldExpiresAt || 0) - now());
    state.shieldDays = remaining > 0 ? Math.ceil(remaining / 86400000) : 0;

  }
  function applyDailyReset() {
    const today = brasiliaDayKey();
    const delta = dayDiff(state.dailyResetKey || today, today);
    if (!state.initialized || !Mundo.era) return false;
    const nextDay=Mundo.day();
    const ageChanged=state.realDay!==nextDay;
    const previousTrial=Number(state.raptureDay||0);
    const nextTrial=Math.max(0,nextDay-Mundo.rules.journey);
    state.realDay=nextDay;
    if(nextTrial!==previousTrial){
      state.raptureDay=nextTrial;
      if(nextTrial>0){state.raptureHourLocked=false; state.raptureRescheduledToday=false; state.raptureRemarquesToday=0; state.raptureSoloPowerUsedToday=false; state.raptureScheduleAt=0; state.raptureTrial=null; state.abyssActive=null; state.abyssToday=0; state.expeditionActive=null; state.farmActive=null; state.alliance=null; state.apprentices=[];}
    }
    if(delta<=0){
      if(ageChanged&&typeof saveState==='function')saveState(true);
      return ageChanged;
    }
    state.hoursElapsed = Number(state.hoursElapsed || 0) + delta * 24;
    state.soloRaidsToday = 0; state.teamRaidsToday = 0;
    state.autoProtHours = Math.max(0, Number(state.autoProtHours || 0) - delta * 24);
    state.completedDaily = []; state.dailyAnswers = {};

    state.expeditionsToday = 0; state.expeditionCharges = PART1.maxCharges-(state.expeditionActive?1:0); state.expeditionChargeRegenAt = state.expeditionActive ? now()+rechargeMs() : 0;
    // Uma sessão iniciada antes das 07h pode terminar normalmente depois da virada.
    state.farmSessionsToday = state.farmActive ? 1 : 0; state.farmStepsToday = 0;

    state.dailyResetKey = today;
    if (typeof saveState === 'function') saveState(true);
    return true;
  }
  function applyChargeRegen() {
    const charges = Math.max(0, Math.min(PART1.maxCharges, Number(state.expeditionCharges ?? PART1.initialCharges)));
    state.expeditionCharges = charges;
    let at = Number(state.expeditionChargeRegenAt || 0);
    if (!at && charges < PART1.maxCharges) { startRegenIfNeeded(); return; }
    if (!at || charges >= PART1.maxCharges) { if (charges >= PART1.maxCharges) state.expeditionChargeRegenAt = 0; return; }
    const t = now();
    if (t >= at) {
      const gained = 1 + Math.floor((t - at) / rechargeMs());
      state.expeditionCharges = Math.min(PART1.maxCharges, charges + gained);
      state.expeditionChargeRegenAt = state.expeditionCharges >= PART1.maxCharges ? 0 : at + gained * rechargeMs();
    }
  }
  function startRegenIfNeeded() {
    if (state.expeditionCharges < PART1.maxCharges && !Number(state.expeditionChargeRegenAt || 0)) {
      state.expeditionChargeRegenAt = now() + rechargeMs();
    }
  }
  const rarities = [['Comum',25,50,'#aaa'],['Incomum',50,27,'#42d77d'],['Rara',100,15,'#60a5fa'],['Épica',200,6,'#c084fc'],['Lendária',400,1.8,'#ffd166'],['Mítica',800,.2,'#fb7185']];
  const legacy = {runa_contragolpe:'Fúria',runa_colheita:'Fortuna',runa_muralha:'Guardião',runa_centelha:'Abissal'};
  const runeGlyphs = {'Fúria':'⚔','Guardião':'⬡','Fortuna':'✦','Sabedoria':'◉','Vitalidade':'❋','Abissal':'☾','Divindade':'✧'};
  function runeInfo(r) { const tier = Math.max(0,Math.min(5,Number(r.rarity)||0)); return {tier,type:r.type||legacy[r.id]||'Divindade',power:rarities[tier][1],color:rarities[tier][3],rarity:rarities[tier][0]}; }
  function equippedOf(d) { return safeArray(d.runeInventory).filter(r=>safeArray(d.equippedRunes).slice(0,2).includes(r.instanceId)).map(runeInfo); }
  function bonus(type,d=state) { return Math.min(6,equippedOf(d).filter(r=>r.type===type||r.type==='Divindade').reduce((n,r)=>n+Math.min(3,r.tier+1),0)); }
  function powerOf(d) { return 500+Math.min(Mundo.rules.days,Math.max(1,Number(d.realDay)||1))*20+safeArray(d.unlockedTitles).length*60+equippedOf(d).reduce((n,r)=>n+r.power,0); }
  function rechargeMs(d=state) { return Math.floor(PART1.rechargeMs*(100-Math.min(40,equippedOf(d).filter(r=>r.type==='Vitalidade').reduce((n,r)=>n+[2,4,6,10,15,20][r.tier],0)))/100); }
  function roundCount(day=state.realDay) { return Mundo.tier(day)+2; }
  const events = [
    ['Uma passagem estreita ameaça desabar.','Contornar pelo terreno firme','Atravessar antes que desabe','Investigar as fissuras','A passagem segura preserva sua energia.','Pedras caem e dificultam o avanço.','Você encontra uma rota alternativa.'],
    ['Uma criatura ferida bloqueia a trilha.','Ajudar e observar seus sinais','Afastá-la à força','Esperar que ela se mova','A criatura revela uma passagem.','O confronto atrai atenção.','A espera permite seguir em segurança.'],
    ['Uma névoa luminosa encobre os rastros.','Seguir os sinais naturais','Correr na direção do brilho','Marcar o caminho antes de avançar','Você distingue os rastros verdadeiros.','A névoa desorienta seus sentidos.','As marcas garantem o retorno.'],
    ['Um eco ancestral oferece um atalho incerto.','Testar o caminho com cautela','Aceitar sem investigar','Recusar e seguir pela rota conhecida','O eco revela um caminho estável.','O atalho cobra energia inesperada.','A rota conhecida evita surpresas.'],
    ['O terreno vibra sob suas patas.','Observar o ritmo e atravessar','Ignorar as vibrações','Buscar abrigo até cessarem','Você atravessa no intervalo seguro.','O tremor interrompe o avanço.','O abrigo protege, mas exige desvio.'],
    ['Uma centelha se divide em três direções.','Identificar a fonte da energia','Perseguir a mais brilhante','Guardar um fragmento e retornar','A fonte revela a energia verdadeira.','O brilho se desfaz em uma ilusão.','O fragmento permanece intacto.']
  ];
  function shuffle(a) { return a.map(v=>({v,k:Math.random()})).sort((a,b)=>a.k-b.k).map(x=>x.v); }
  function makeRounds(scene,day) { return [...scene.rounds,...shuffle(events).slice(0,roundCount(day)-2).map(e=>({prompt:e[0],choices:[{label:e[1],quality:2,text:e[4]},{label:e[2],quality:0,text:e[5]},{label:e[3],quality:1,text:e[6]}]}))].map(r=>({...r,choices:shuffle(r.choices)})); }
  function sceneForPlayer() { const style = state.expeditionActive?.style || state.style; return PART1.styleScenes[style] || PART1.styleScenes['Bastião']; }
  function roundsFor(a) { return a.rounds || sceneForPlayer().rounds; }
  function pointsForOutcome(score,count,day) { const ratio=score/(2*count); const tier=ratio<.4?'floor':ratio<.8?'standard':'ceiling'; return {tier,points:PART1.points[tier]}; }
  function beginExpedition() {if(globalThis.Vigilia?.stop())return;
    applyDailyReset(); applyChargeRegen();
    if (state.realDay>Mundo.rules.journey || state.raptureDay > 0) return showToast('As expedições encerram aos 70 anos.');
    if (state.expeditionActive) return showToast('Você já tem uma expedição em andamento.');
    if (state.expeditionsToday >= PART1.dailyCap) return showToast('Limite de 10 expedições atingido. As próximas surgem às 7h de Brasília.');
    if (state.expeditionCharges < 1) return showToast('Sem cargas disponíveis. Confira o tempo para a próxima carga.');
    const scene = sceneForPlayer();
    const durationMs = 0;
    state.expeditionCharges -= 1;
    state.expeditionActive = { id: `exp-${now()}`, startedAt: now(), endsAt: now() + durationMs, durationMs, round: 0, score: 0, answers: [], title: scene.title, place: scene.place, style: state.style, day: state.realDay, rounds:aeterna22.draw("exp",roundCount(state.realDay)) };
    startRegenIfNeeded();
    saveState(true); renderPart1Panel();
  }
  function chooseExpeditionOption(index) {
    if(typeof pendingRetry==='function'&&pendingRetry()){
      showToast('Aguardando confirmação da expedição. Confira a conexão.');
      return;
    }
    if (applyDailyReset() || state.realDay>Mundo.rules.journey) return renderAll(false);
    const active = state.expeditionActive; if (!active) return;
    const round = roundsFor(active)[active.round];
    const choice = round?.choices?.[index]; if (!choice) return;
    aeterna22.record(choice,round); active.score += Number(choice.quality || 0);
    active.answers.push({ prompt: round.prompt, choice: choice.label, quality: choice.quality, result: choice.text });
    active.round += 1; if(active.round>=roundsFor(active).length) return finishExpedition(); saveState(true); renderPart1Panel();
  }
  function finishExpedition() {
    const a = state.expeditionActive; if (!a) return;
    if (a.round < roundsFor(a).length) return;
    const outcome = pointsForOutcome(a.score,roundsFor(a).length,a.day);
    state.steps = Number(state.steps || 0) + outcome.points;
    state.totalMissionsDone = Number(state.totalMissionsDone || 0) + 1;
    state.expeditionsToday = Number(state.expeditionsToday || 0) + 1;
    state.expeditionsTotal = Number(state.expeditionsTotal || 0) + 1;
    const echo=aeterna22.echo();
    state.expeditionHistory.unshift({ id:a.id, day:a.day, style:a.style, title:a.title, outcome:outcome.tier, points:outcome.points+echo, completedAt:now(), rune:null });
    state.expeditionHistory = state.expeditionHistory.slice(0, 80);
    state.expeditionActive = null;
    if (state.expeditionCharges < PART1.maxCharges && !state.expeditionChargeRegenAt) startRegenIfNeeded();
    const label = outcome.tier === 'ceiling' ? 'TETO' : outcome.tier === 'standard' ? 'PADRÃO' : 'PISO';
    showToast(`${a.answers.at(-1)?.result||""} Expedição concluída: ${label}! +${Mundo.rewardValue(outcome.points)} Áureos.${echo ? " Eco de Sorte: +1 Áureo!" : ""}`);
    if (typeof evaluateHonorTitles === 'function') evaluateHonorTitles();
    saveState(true); renderAll(true);
  }
  function startFarm() {if(globalThis.Vigilia?.stop())return;
    applyDailyReset();
    if (state.realDay>Mundo.rules.journey || state.raptureDay > 0) return showToast('O Campo de Coleta encerra aos 70 anos.');
    if (state.farmActive) return showToast('Você já está em uma sessão de coleta.');
    if (state.farmSessionsToday >= PART1.farmCap) return showToast('Limite de 4 sessões de farm atingido. Retorne após as 7h.');
    state.farmSessionsToday += 1;
    state.farmActive = { startedAt:now(), endsAt:now()+PART1.farmDurationMs };
    saveState(true); renderPart1Panel();
  }
  function finishFarm() {
    if (!state.farmActive) return;
    if (now() < state.farmActive.endsAt) return showToast('A patrulha de coleta ainda está em andamento.');
    const gain = 10;
    state.steps = Number(state.steps || 0) + gain;
    state.farmStepsToday = Number(state.farmStepsToday || 0) + gain;
    state.farmActive = null;
    showToast(`Coleta concluída: +${Mundo.rewardValue(gain)} Áureos.`);
    saveState(true); renderAll(true);
  }
  function completePart1Written() {if(globalThis.Vigilia?.stop())return;
    if (applyDailyReset()) return renderAll(true);
    if (state.realDay>Mundo.rules.journey || state.raptureDay>0) return;
    const m = (typeof getTodayDailyMissions === 'function' ? getTodayDailyMissions() : []).find(x => x.style === state.style && x.slot === 2);
    if (!m || safeArray(state.completedDaily).includes(m.id)) return showToast('A missão escrita de hoje já foi concluída ou não está disponível.');
    const input = $('part1WrittenInput');
    const check = validateText(input ? input.value : '', 12);
    if (!check.ok) return showToast(check.reason);
    const pts = 50;
    state.completedDaily.push(m.id); state.dailyAnswers[m.id] = check.text;
    state.steps = Number(state.steps || 0) + pts; state.totalMissionsDone = Number(state.totalMissionsDone || 0) + 1;
    showToast(`Missão escrita concluída! +${Mundo.rewardValue(pts)} Áureos.`);
    if (typeof evaluateHonorTitles === 'function') evaluateHonorTitles();
    saveState(true); renderAll(true);
  }
  function toggleRune(instanceId) {if(globalThis.Vigilia?.stop())return;
    const equipped = safeArray(state.equippedRunes);
    if (equipped.includes(instanceId)) state.equippedRunes = equipped.filter(x => x !== instanceId);
    else if (equipped.length >= 2) return showToast('Você só pode equipar 2 runas. Desequipe uma antes.');
    else if (state.runeInventory.some(r => r.instanceId === instanceId)) state.equippedRunes = [...equipped, instanceId];
    saveState(true); renderPart1Panel(); renderAura();
  }
  function fmt(ms) { const s = Math.max(0, Math.ceil(ms/1000)); if(s>=3600) return `${Math.floor(s/3600)}h ${String(Math.floor(s/60)%60).padStart(2,'0')}min ${String(s%60).padStart(2,'0')}s`; return `${String(Math.floor(s/60)).padStart(2,'0')}:${String(s%60).padStart(2,'0')}`; }
  function progressMarkup(start, end, id) {
    const total = Math.max(1, end-start), pct = Math.max(0,Math.min(100,((now()-start)/total)*100));
    return `<div class="p1-progress"><span id="${id}" style="width:${pct}%"></span></div>`;
  }
  function renderExpeditionBlock() {
    applyChargeRegen();
    const a = state.expeditionActive, scene = sceneForPlayer();
    const next = state.expeditionChargeRegenAt ? Math.max(0,state.expeditionChargeRegenAt-now()) : 0;
    const remaining = a ? Math.max(0,a.endsAt-now()) : 0;
    let activeHtml = '';
    if (a) {
      const rounds=roundsFor(a), round = rounds[a.round];
      activeHtml = `<div class="p1-active asc-expedition"><div class="asc-expedition-scene" data-landscape="${({"Bastião":"vulcao","Sombra":"sombras","Sentinela":"montanhas","Arcanista":"cristal"})[a.style||state.style]||"montanhas"}"><div class="p1-meta">EXPEDIÇÃO EM CURSO · ${esc(a.place)}</div><h3>${esc(a.title)}</h3><p>${esc(scene.intro)}</p></div>${a.answers.length?`<p class="p1-done">${esc(a.answers.at(-1).result)}</p>`:''}
        ${round ? `<div class="p1-decision"><div class="asc-decision-heading"><strong>Decisão ${a.round+1}/${rounds.length}</strong><span aria-hidden="true">${rounds.map((_,i)=>`<i class="${i<a.round?"done":i===a.round?"current":""}"></i>`).join("")}</span></div><p>${esc(round.prompt)}</p><div class="p1-choices">${round.choices.map((c,i)=>`<button class="choice-btn" onclick="window.aeternaPart1.choose(${i})"><span class="asc-choice-number" aria-hidden="true">${String(i+1).padStart(2,"0")}</span><span>${esc(c.label)}</span></button>`).join('')}</div></div>` : `<p class="p1-done">Decisões concluídas. Aguarde o encerramento da expedição.</p>`}
        <div class="p1-progress"><span style="width:${a.round/rounds.length*100}%"></span></div></div>`;
    } else {
      activeHtml = `<div class="p1-launch"><div><div class="p1-meta">${esc(scene.title)} · ${esc(scene.ability)}</div><h3>Uma nova trilha aguarda sua Persona</h3><p>${esc(scene.intro)}</p><p class="stat-sub">${roundCount()} decisões narrativas · sem espera · resultado por escolhas.</p></div><button id="p1Start" onclick="window.aeternaPart1.start()" ${state.expeditionCharges<1||state.expeditionsToday>=PART1.dailyCap?'disabled':''}>${state.expeditionsToday>=PART1.dailyCap?'Limite diário · volta às 07h':state.expeditionCharges<1?'Aguardando recarga':'Iniciar expedição'}</button></div>`;
    }
    return `<section class="panel p1-panel"><div class="p1-heading"><div><div class="p1-kicker">JORNADA ATIVA · ANTES DO ARREBATAMENTO</div><h2>Expedições de Aeterna</h2></div><div class="p1-count">${state.expeditionsToday||0}<small>/${PART1.dailyCap} hoje</small></div></div>
      <div class="p1-resource-row"><div class="p1-resource"><span>Cargas</span><strong id="p1Charges">${state.expeditionCharges||0}/${PART1.maxCharges}</strong><small id="p1ChargeTimer">${state.expeditionCharges<PART1.maxCharges?`Próxima em ${fmt(next)}`:'Cargas completas'}</small></div><div class="p1-resource"><span>Expedições totais</span><strong>${state.expeditionsTotal||0}</strong><small>Meta Divo/Diva: 350</small></div><div class="p1-resource"><span>Próxima renovação</span><strong id="p1ResetTimer">${fmt(nextResetAt()-now())}</strong><small>07h · horário de Brasília</small></div></div>
      ${activeHtml}</section>`;
  }
  function renderFarmBlock() {
    const active = state.farmActive, left = active ? Math.max(0,active.endsAt-now()) : 0;
    return `<section class="panel p1-panel"><div class="p1-heading"><div><div class="p1-kicker">ATIVIDADE COMPLEMENTAR</div><h2>Campo de Coleta / Patrulha Rápida</h2><p class="desc">Sessões de 2min30s, sem consumir cargas de expedição. Até 4 por dia.</p></div><div class="p1-count">${state.farmSessionsToday||0}<small>/4 hoje</small></div></div>
      ${active ? `<div class="p1-active"><div class="p1-time"><span>Patrulha em andamento</span><strong id="p1FarmTimer">${fmt(left)}</strong></div>${progressMarkup(active.startedAt,active.endsAt,'p1FarmProgress')}<button class="gold-btn" id="p1FinishFarm" onclick="window.aeternaPart1.finishFarm()" ${left>0?'disabled':''}>Recolher achados</button></div>` : `<div class="p1-launch"><div><h3>Explore enquanto as cargas se recompõem</h3><p>Recompensa-base: +1 Áureo por sessão. Há uma pequena chance de encontrar uma Runa.</p></div><button id="p1Farm" onclick="window.aeternaPart1.farm()" ${state.farmSessionsToday>=4?'disabled':''}>${state.farmSessionsToday>=4?'Limite diário · volta às 07h':'Iniciar coleta'}</button></div>`}
      <p class="stat-sub">Áureos obtidos no farm hoje: ${Mundo.rewardValue(state.farmStepsToday||0)}</p></section>`;
  }
  const dfDailyPrompts={
    "Bastião": [
        "Uma estante de cristal ameaça tombar numa oficina vazia. Descreva como você a estabilizaria.",
        "Uma ponte de cordas precisa de reforço. Explique onde colocaria os suportes.",
        "Uma caixa pesada bloqueia um corredor. Relate como a moveria sem danificar o piso.",
        "Um portão de bronze não fecha completamente. Descreva como verificaria suas dobradiças.",
        "Uma plataforma de carga está desequilibrada. Explique como distribuiria os pesos.",
        "Um duelista adulto de ferro exige uma revanche. Relate como prepararia sua defesa.",
        "Dois artesãos adultos disputam o uso de uma oficina. Explique como garantiria o acesso que deseja.",
        "Uma muralha apresenta uma fissura. Descreva como protegeria o depósito atrás dela.",
        "Um mercador adulto oferece pagamento para reservar uma passagem pública. Explique sua decisão.",
        "Um rival adulto exige a entrega de seu escudo como garantia. Relate sua resposta.",
        "Os mineiros de ardósia elegem quem sustentar a tribuna durante o tremor. Como você dividiria o esforço e a autoridade?",
        "Um clã de basalto exige que você remova o marco de uma fronteira durante a madrugada. Que posição assumiria na disputa?",
        "Um depósito disputado possui duas entradas. Explique qual defenderia e por quê.",
        "Um comandante de ferro prometeu abrigo a duas caravanas inimigas no mesmo pátio. Como garantiria a trégua ao assumir o turno?",
        "Uma fortaleza de seres minerais perde seu comandante. Descreva como disputaria ou recusaria a liderança."
    ],
    "Sombra": [
        "Na festa do orvalho, você precisa esconder uma surpresa no meio do cortejo. Como evitaria que os dançarinos de luz percebessem?",
        "Uma trilha de pó revela pegadas. Explique como atravessaria sem deixar marcas evidentes.",
        "Na brincadeira das folhas, sua fita precisa chegar ao cesto sem tocar o chão. Descreva sua acrobacia.",
        "Uma sala de espelhos confunde a direção da saída. Descreva como se orientaria.",
        "Uma cortina de fitas marca a direção do vento. Explique como escolheria a rota mais discreta.",
        "Um corredor de sal desafia você a uma corrida pelos telhados do porto. Como escolheria entre velocidade e discrição?",
        "Um mensageiro adulto perdeu um envelope lacrado. Explique o que faria ao encontrá-lo.",
        "Um colecionador adulto oferece acesso a um catálogo reservado. Descreva como negociaria.",
        "Uma guilda suspeita de um informante adulto. Explique como verificaria a suspeita.",
        "Um rival de vapor decorou o ritmo dos seus passos na pista de dança. Como surpreendê-lo na próxima apresentação?",
        "Um aliado adulto confia a você o segredo de uma concessão. Explique se o preservaria ou negociaria.",
        "Um espião adulto oferece uma identidade falsa para entrar numa assembleia. Relate sua escolha.",
        "Dois negociadores adultos querem contratar seus serviços para objetivos incompatíveis. Explique como agiria.",
        "Um círculo de fumaça usa seu antigo disfarce para fazer promessas em seu nome. Como recuperaria o controle dessa identidade?",
        "Uma sociedade secreta oferece acesso a seu conselho em troca de uma promessa de silêncio. Explique sua resposta."
    ],
    "Sentinela": [
        "Três marcas de tinta indicam rotas diferentes. Descreva como identificaria a mais recente.",
        "Uma nuvem em forma de espiral surge sobre as tendas da festa. Como distinguiria chuva de uma nuvem de pólen?",
        "Um conjunto de alvos móveis testa sua precisão. Relate como escolheria o momento do disparo.",
        "Uma trilha termina diante de pedras lisas. Descreva como procuraria sua continuação.",
        "Um observatório possui lentes desalinhadas. Explique como recuperaria a visão distante.",
        "Os barcos da regata parecem empatar vistos da torre inclinada. Onde você se posicionaria para decidir o vencedor?",
        "Um posto de observação recebe sinais incompatíveis. Explique como decidiria qual registrar.",
        "Um explorador adulto oferece uma recompensa por localizar uma ruína. Descreva sua estratégia de busca.",
        "Uma competição de precisão tem um alvo parcialmente encoberto. Explique como avaliaria o disparo.",
        "Um fiscal adulto pede que você confirme um relato sem evidências. Relate sua resposta.",
        "Um posto de vigia foi abandonado de propósito durante a votação. Relate como reconstruiria a troca de turnos.",
        "Um rival adulto reivindica o crédito por sua descoberta. Descreva como responderia.",
        "O sino de alerta da cidadela dispara a cada voo de uma nuvem de cinzas. Como distinguiria um alarme falso de uma evacuação necessária?",
        "Um registro de fronteira contradiz o depoimento de um aliado adulto. Relate qual informação apresentaria.",
        "Cada observador da muralha enxerga apenas um bairro. Como organizaria a vigilância para detectar uma revolta sem revelar a posição da equipe?"
    ],
    "Arcanista": [
        "Um feitiço fez as letras de um livro pularem de página. Como devolveria cada palavra ao seu lugar?",
        "Uma inscrição luminosa perdeu parte do brilho. Explique como restauraria a leitura com magia.",
        "Um pequeno receptáculo transborda energia. Relate como conteria o fluxo.",
        "Três prismas respondem a frequências arcanas distintas. Descreva como identificaria cada uma.",
        "Uma esfera de luz se divide em fragmentos. Explique como reuniria sua energia.",
        "Uma companhia de teatro de bruma pede uma ilusão de mar aberto. Como manteria o palco visível para os artistas?",
        "O nevoeiro que você conjurou para uma regata esconde também as boias de chegada. Como ajustaria o feitiço sem favorecer uma equipe?",
        "Um pesquisador adulto de cristal pede acesso a suas anotações arcanas. Descreva sua resposta.",
        "Uma relíquia reage de modo inesperado a um feitiço. Explique como interromperia a reação.",
        "Um mercador adulto oferece um prisma de origem duvidosa. Relate como avaliaria a oferta.",
        "Um encantamento seu ainda protege a sede de uma guilda que o expulsou. O que faria ao receber o pedido de renovação?",
        "Um conselho adulto de seres minerais oferece exclusividade sobre uma descoberta mágica. Relate sua decisão.",
        "Um contrato exige que você oculte uma propriedade de um artefato. Explique se aceitaria.",
        "Um emissário de prata quer que você altere a própria voz por magia para assumir o lugar dele no julgamento. O que responderia?",
        "Um antigo parceiro adulto reivindica parte de uma descoberta arcana. Explique como resolveria a disputa."
    ]
};
  function dfDailyPrompt(style,day){
    const prompts=dfDailyPrompts[style];
    if(!prompts)return null;
    const n=Math.max(1,Number(day)||1);
    const start=n<=5?0:n<=20?5:10;
    const d=state.p22??={used:{},traits:{},echoKey:'',echoCount:0};
    const history=d.daily??={};
    const key=style+'-'+start;
    const first=start===0?1:start===5?6:21;
    // Na migração, manter a pergunta que o jogador já viu hoje.
    const rotation=history[key]??={index:start+(n-first)%5,day:n};
    if(rotation.day<n){
      rotation.index=start+(rotation.index-start+1)%5;
      rotation.day=n;
    }
    return prompts[rotation.index];
  }
  function renderWrittenBlock() {
    const m = (typeof getTodayDailyMissions === 'function' ? getTodayDailyMissions() : []).find(x => x.style === state.style && x.slot === 2);
    if (!m) return '';
    const done = safeArray(state.completedDaily).includes(m.id), pts = 50;
    return `<section class="panel p1-panel"><div class="p1-kicker">COMPROMISSO DIÁRIO</div><h2>Registro do ${esc(state.style)}</h2><p class="desc">${esc(dfDailyPrompt(state.style,state.realDay) || m.writePrompt || m.title)} · +${Mundo.rewardValue(pts)} Áureos</p>${done?`<p class="p1-done">Registro concluído hoje.</p><div class="rule-note">“${esc(state.dailyAnswers[m.id]||'')}”</div>`:`<textarea id="part1WrittenInput" placeholder="Registre em 1 ou 2 linhas o que você cumpriu hoje..."></textarea><button style="margin-top:8px" onclick="window.aeternaPart1.written()">Registrar missão escrita</button>`}</section>`;
  }
  function renderBirthdayBlock(){
    const age=getProgressInfo().years,pending=Array.from({length:Math.max(0,Math.min(72,age)-10)},(_,i)=>i+11).filter(y=>!safeArray(state.celebratedBirthdays).includes(y));
    if(!pending.length)return '';
    return `<section class="panel p1-panel"><h2>Aniversário da Persona</h2><p>${pending.length} marco(s) de idade disponíveis · 5 Áureos cada.</p><button onclick="celebrateAvailableBirthdays(${age})">Celebrar (+${pending.length*5} Áureos)</button></section>`;
  }
  let runeTab='inventory',runeGroup='',runeContext='',runeSelected=null;
  const convergenceValue={Fortuna:10,Sabedoria:20,Vitalidade:30,Abissal:40,Guardião:50,Fúria:60,Divindade:70};
  function renderRunesBlock() {
    const items=safeArray(state.runeInventory), equipped=safeArray(state.equippedRunes), power=powerOf(state);
    const modern=globalThis.Militar?.rules?.()?.version==='B2-1';
    const descriptions={Fúria:'Ataque militar',Guardião:'Defesa militar',Fortuna:'Aumenta chance de runas',Sabedoria:'Reduz tempo de fabricação',Vitalidade:'Reduz intervalo das cargas',Abissal:'Aumenta materiais por carroça',Divindade:'Ataque e defesa militares'};
    const value=q=>{const points=globalThis.Militar?.rules?.()?.rune_points?.[q.tier];if(points==null)return descriptions[q.type]||'';if(modern&&['Fortuna','Sabedoria','Vitalidade','Abissal'].includes(q.type))return descriptions[q.type]+' · '+(q.type==='Fortuna'?[0.5,1,2,3,4,5][q.tier]+' pontos percentuais':[2,4,6,10,15,20][q.tier]+'%');const amount=modern&&q.type==='Divindade'?points/2:points;return '+'+(['Fúria','Divindade'].includes(q.type)?amount:0)+' pts ataque · +'+(['Guardião','Divindade'].includes(q.type)?amount:0)+' pts defesa · '+(descriptions[q.type]||'');};
    if(runeContext!==state.chronicleCode){runeContext=state.chronicleCode;runeTab='inventory';runeGroup='';runeSelected=null;}
    const groups=new Map();for(const r of items){if(equipped.includes(r.instanceId)||Number(r.rarity)>=5||!r.type)continue;const key=String(r.rarity);if(!groups.has(key))groups.set(key,[]);groups.get(key).push(r);}
    const validGroups=[...groups.entries()].sort((a,b)=>Number(b[1].length>=4)-Number(a[1].length>=4));
    if(!groups.has(runeGroup)||groups.get(runeGroup).length<4&&validGroups[0]?.[1].length>=4)runeGroup=validGroups[0]?.[0]||'';
    const available=groups.get(runeGroup)||[], ordered=[...available].sort((a,b)=>convergenceValue[a.type]-convergenceValue[b.type]||String(a.instanceId).localeCompare(String(b.instanceId)));
    const initial=ordered.length>=4?[ordered.at(-1),...ordered.slice(0,3)]:ordered;
    if(!runeSelected||runeSelected.some(id=>!available.some(r=>r.instanceId===id)))runeSelected=initial.map(r=>r.instanceId);
    const selected=runeSelected.map(id=>available.find(r=>r.instanceId===id)).filter(Boolean),first=[...selected].sort((a,b)=>convergenceValue[b.type]-convergenceValue[a.type])[0],info=first?runeInfo(first):null,next=selected.length===4?runeInfo({...first,rarity:info.tier+1}):null;
    const rarityName=q=>modern&&q.tier===5?'Ancestral':q.rarity;
    const glyph=q=>runeGlyphs[q?.type]||'✧';
    const cards=new Map();for(const r of items){const q=runeInfo(r),key=equipped.includes(r.instanceId)?'equipped:'+r.instanceId:q.type+'|'+q.tier;if(!cards.has(key))cards.set(key,[]);cards.get(key).push(r);}
    const inventory='<div class="p1-runes">'+([...cards.values()].map(g=>{const r=g[0],q=runeInfo(r),on=equipped.includes(r.instanceId);return '<div class="p1-rune asc-rune" data-rarity="'+q.tier+'" data-equipped="'+on+'" style="--rune-color:'+q.color+';border-color:'+q.color+'"><span class="asc-rune-glyph" aria-hidden="true">'+glyph(q)+'</span><div><strong style="color:'+q.color+'">'+esc(r.name)+' · '+esc(rarityName(q))+(g.length>1?' ×'+g.length:'')+'</strong><p>'+esc(value(q))+'</p></div><button class="secondary small-btn" data-rune-equip="'+esc(r.instanceId)+'" onclick="window.aeternaPart1.toggleRune(this.dataset.runeEquip)">'+(on?'Desequipar':'Equipar')+'</button></div>';}).join('')||'Nenhuma runa encontrada.')+'</div>';
    const opts=validGroups.map(([k,g])=>{const q=runeInfo(g[0]);return '<button type="button" class="secondary rune-option" aria-pressed="'+(k===runeGroup)+'" data-rune-group="'+esc(k)+'" onclick="window.aeternaPart1.pickRuneGroup(this.dataset.runeGroup)"><span style="color:'+q.color+'">◇</span><strong>'+esc(rarityName(q))+'</strong><small>'+g.length+'/4'+(g.length>=4?' · Disponível':'')+'</small></button>';}).join('');
    const slots=Array.from({length:4},(_,i)=>'<span class="rune-altar-slot'+(selected[i]?' filled':'')+'" style="--rune-color:'+(info?.color||'#617084')+'">'+(selected[i]?glyph(runeInfo(selected[i])):'◇')+'</span>').join('');
    const merge='<div class="rune-altar-heading"><h3>Altar de Convergência</h3><p>Quatro runas livres da mesma raridade, de qualquer natureza. A mais forte define o tipo da próxima raridade.</p></div><div class="rune-options">'+(opts||'<p>Nenhuma runa compatível disponível.</p>')+'</div>'+ (available.length>4?'<div class="rune-options">'+available.map(r=>'<button type="button" class="secondary" aria-pressed="'+runeSelected.includes(r.instanceId)+'" data-rune-id="'+esc(r.instanceId)+'" onclick="window.aeternaPart1.pickRune(this.dataset.runeId)">'+glyph(runeInfo(r))+' '+esc(r.type)+' · '+convergenceValue[r.type]+'</button>').join('')+'</div>':'')+'<div class="rune-altar" aria-label="'+Math.min(4,selected.length)+' de quatro runas selecionadas">'+slots+'<span class="rune-altar-core">'+Math.min(4,selected.length)+'/4</span></div>'+(next?'<div class="rune-preview"><small>Resultado previsto</small><strong style="color:'+next.color+'">'+glyph(next)+' '+esc(next.type)+' · '+esc(rarityName(next))+'</strong><p>'+esc(value(next))+'</p></div>':'')+'<button type="button" class="gold-btn rune-merge-submit" data-rune-merge="'+esc(JSON.stringify(selected.slice(0,4).map(r=>r.instanceId)))+'" onclick="window.aeternaPart1.mergeRunes(this)" '+(selected.length<4?'disabled':'')+'>Realizar Convergência</button><p class="rule-note">Sucesso garantido. Sem custo adicional. Runas equipadas não podem ser consumidas.</p>';
    return '<section class="panel p1-panel rune-workspace"><h2>Runas · '+equipped.length+'/2 equipadas</h2><div class="rune-tabs" role="group" aria-label="Seções de runas"><button type="button" class="secondary" aria-pressed="'+(runeTab==='inventory')+'" onclick="window.aeternaPart1.runeTab(\'inventory\')">Minhas Runas</button><button type="button" class="secondary" aria-pressed="'+(runeTab==='merge')+'" onclick="window.aeternaPart1.runeTab(\'merge\')">Convergência Rúnica</button></div>'+(runeTab==='merge'?merge:inventory)+'</section>';
  }
  function showRuneFusion(r){const q=runeInfo(r),previous=runeInfo({...r,rarity:q.tier-1});const d=document.createElement('dialog');d.className='rune-fusion-dialog';d.setAttribute('aria-label','Convergência concluída');d.innerHTML='<div class="rune-fusion-orbit" aria-hidden="true">'+Array.from({length:4},(_,i)=>'<span style="--angle:'+i*90+'deg;color:'+previous.color+'">'+(runeGlyphs[q.type]||'✧')+'</span>').join('')+'</div><div class="rune-fusion-result"><span style="color:'+q.color+'">'+(runeGlyphs[q.type]||'✧')+'</span><h2>Convergência concluída</h2><p>'+esc(r.name)+'</p><button type="button" class="gold-btn">Continuar</button></div>';d.querySelector('button').onclick=()=>d.close();d.addEventListener('close',()=>d.remove(),{once:true});document.body.append(d);d.showModal();}
  function renderAura() { const frame=$('portraitFrame'); if(!frame)return; const power=powerOf(state), tier=power<900?1:power<1500?2:power<2300?3:4; frame.dataset.powerTier=tier; let aura=$('p1Aura'); if(!aura){aura=document.createElement('div');aura.id='p1Aura';frame.appendChild(aura);} aura.innerHTML=equippedOf(state).map((r,i)=>`<span style="color:${r.color};--orbit:${i*180}deg">${runeGlyphs[r.type]||"✧"}</span>`).join(''); let label=$('p1PowerLabel');if(!label){label=document.createElement('p');label.id='p1PowerLabel';$('portraitCaption')?.after(label);}label.hidden=true; }
  function renderGoalBlock() {
    const militaryGoal=Mundo.amaravati();
    const goals = [
      ['Provações concluídas',new Set(state.raptureCompletedDays||[]).size,3,'missoes','Arrebatamento'],
      ['Expedições concluídas',Number(state.expeditionsTotal||0),350,'missoes','Expedições'],
      ['Insígnias militares',militaryGoal.insignias,militaryGoal.goal,'militar','Domínio Militar'],
      ['Missões raras concluídas',(state.completedRare||[]).length,4,'raras','Missões Raras'],
      ['Títulos de Honra',HonorTitles.qualifies(state)?1:0,1,'raras','Títulos']
    ];
    return `<section class="panel p1-panel"><div class="p1-kicker">CAMINHO DE AMARAVATI</div><h2>Requisitos de Divo / Diva</h2><p class="desc">Conclua as três provações e cumpra os quatro requisitos até o fim da crônica. Caso contrário, sua consagração será como Etéreo.</p>
      ${goals.map(([label,value,target,tab,where])=>target==null||value==null?`<div class="p1-goal"><span>${label}</span><p>Consultando meta do servidor…</p></div>`:`<div class="p1-goal"><div><span>${label}</span><strong>${value.toLocaleString('pt-BR')} / ${target.toLocaleString('pt-BR')}</strong></div><div class="p1-progress"><span style="width:${Math.max(0,Math.min(100,value/target*100))}%"></span></div><small>${value>=target?'Requisito alcançado':'Faltam '+(target-value).toLocaleString('pt-BR')} · <button type="button" onclick="Array.from(document.querySelectorAll('#mainNavTabs button')).find(b=>b.getAttribute('onclick')?.startsWith(&quot;openTab('${tab}'&quot;))?.click()">${where}</button></small></div>`).join('')}
      <p class="stat-sub">Expedições disponíveis antes do Arrebatamento. Média de referência: 6 expedições por dia de jornada.</p></section>`;
  }
  function renderRunes(){if(!state?.initialized)return;for(const id of ['runeInventoryPanel','habitatRuneInventory']){const el=$(id);if(el&&el.closest('.section')?.classList.contains('active'))el.innerHTML=renderRunesBlock();}}
  let lastDecisionMotion;
  function renderPart1Panel() {
    if (!state || !state.initialized || typeof getProgressInfo !== 'function') return;
    initPart1State(); renderAura(); renderRunes();
    const prog = getProgressInfo();
    if (prog.inRapture || prog.inEternal || state.realDay>Mundo.rules.journey) return;
    const target = $('missionsContent'); if (!target) return;
    target.innerHTML = `${renderExpeditionBlock()}${renderFarmBlock()}${renderWrittenBlock()}${renderBirthdayBlock()}${renderGoalBlock()}`;
    const decision=state.expeditionActive;
    const key=decision?decision.id+':'+decision.round:null;
    if(key&&key!==lastDecisionMotion){target.querySelector('.p1-choices')?.classList.add('aet-stagger');}
    lastDecisionMotion=key;
    if($('powerRank'))Pesquisa.nodes($('powerRank'));
    tickTimers();
  }
  function tickTimers() {
    if (!state?.initialized||globalThis.militaryLocked) return;
    applyDailyReset(); applyChargeRegen(); updateShieldRemaining();
    const a = state.expeditionActive;
    if(a && a.round>=roundsFor(a).length && state.realDay<=Mundo.rules.journey && !state.raptureDay) { finishExpedition(); return; }
    const charge=$('p1Charges'), timer=$('p1ChargeTimer'), start=$('p1Start');
    if(charge)charge.textContent=`${state.expeditionCharges}/${PART1.maxCharges}`;
    if(timer)timer.textContent=state.expeditionCharges>=PART1.maxCharges?'Cargas completas':`Próxima em ${fmt(state.expeditionChargeRegenAt-now())}`;
    if(start){
      const blocked=state.expeditionCharges<1||state.expeditionsToday>=PART1.dailyCap;
      if(blocked!==start.disabled){
        start.disabled=blocked;
        start.textContent=blocked?'Aguardando recarga':'Iniciar expedição';
      }
    }
    const f = state.farmActive;
    if (f) {
      const left = Math.max(0,f.endsAt-now()), el = $('p1FarmTimer'), btn = $('p1FinishFarm');
      if (el) el.textContent = fmt(left);
      if (btn) btn.disabled = left>0;
    }
    globalThis.Atividades?.tick();
    const reset = $('p1ResetTimer'); if (reset) reset.textContent = fmt(nextResetAt()-now());
    const expProgress = $('p1ExpProgress'), farmProgress = $('p1FarmProgress');

    if (f && farmProgress) farmProgress.style.width = `${Math.min(100,Math.max(0,(now()-f.startedAt)/PART1.farmDurationMs*100))}%`;
  }

  function installStyles() {
    const style = document.createElement('style');
    style.textContent = `
      #portraitFrame{position:relative} #p1Aura{position:absolute;inset:0;pointer-events:none} #p1Aura span{position:absolute;top:15%;left:45%;font-size:2rem;text-shadow:0 0 12px currentColor;animation:p1orbit 5s linear infinite;transform-origin:50% 150%;} @keyframes p1orbit{from{transform:rotate(var(--orbit)) translateY(-10px)}to{transform:rotate(calc(var(--orbit) + 360deg)) translateY(-10px)}} #portraitFrame[data-power-tier="2"]{box-shadow:0 0 18px #60a5fa} #portraitFrame[data-power-tier="3"]{box-shadow:0 0 24px #c084fc} #portraitFrame[data-power-tier="4"]{box-shadow:0 0 30px #ffd166} #p1PowerLabel{color:var(--gold);font-weight:bold} @media(prefers-reduced-motion:reduce){#p1Aura span{animation:none}}
      .p1-panel{margin-bottom:14px;border:1px solid rgba(255,209,102,.24)}
      .p1-heading{display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:14px}
      .p1-kicker,.p1-meta{font-size:.68rem;letter-spacing:.12em;color:var(--gold);font-weight:800;text-transform:uppercase}
      .p1-count{min-width:62px;text-align:center;font-size:1.45rem;font-weight:900;color:var(--gold);border:1px solid var(--border);border-radius:12px;padding:7px 10px;line-height:1.1}
      .p1-count small{display:block;font-size:.62rem;color:var(--muted);font-weight:600}
      .p1-resource-row{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px;margin:12px 0}
      .p1-resource{background:rgba(10,5,25,.45);border:1px solid var(--border);border-radius:10px;padding:10px}
      .p1-resource span,.p1-resource small{display:block;color:var(--muted);font-size:.72rem}
      .p1-resource strong{display:block;color:var(--gold);font-size:1.25rem}
      .p1-active,.p1-launch{background:rgba(10,5,25,.42);border:1px solid var(--border);border-radius:12px;padding:14px;margin-top:12px}
      .p1-active h3,.p1-launch h3{color:var(--gold);margin:4px 0}
      .p1-decision{margin:14px 0;padding:12px;border-radius:10px;background:rgba(168,85,247,.09)}
      .asc-expedition{padding:0!important;overflow:hidden;background:#080C15;border:1px solid #D4B67555;border-radius:18px}
      .asc-expedition-scene{min-height:180px;display:flex;flex-direction:column;justify-content:flex-end;gap:8px;padding:24px;background:linear-gradient(0deg,#080C15 0%,rgba(8,12,21,.75) 45%,rgba(8,12,21,.25) 100%),url('./bg_missoes.jpg') center/cover}
      .asc-expedition-scene[data-landscape="vulcao"]{background-image:linear-gradient(0deg,#080C15 0%,rgba(8,12,21,.75) 45%,rgba(8,12,21,.25) 100%),url('./cenario_vulcao.webp'),url('./bg_missoes.jpg')}
.asc-expedition-scene[data-landscape="sombras"]{background-image:linear-gradient(0deg,#080C15 0%,rgba(8,12,21,.75) 45%,rgba(8,12,21,.25) 100%),url('./cenario_sombras.webp'),url('./bg_missoes.jpg')}
.asc-expedition-scene[data-landscape="montanhas"]{background-image:linear-gradient(0deg,#080C15 0%,rgba(8,12,21,.75) 45%,rgba(8,12,21,.25) 100%),url('./cenario_montanhas.webp'),url('./bg_missoes.jpg')}
.asc-expedition-scene[data-landscape="cristal"]{background-image:linear-gradient(0deg,#080C15 0%,rgba(8,12,21,.75) 45%,rgba(8,12,21,.25) 100%),url('./cenario_cristal.webp'),url('./bg_missoes.jpg')}
.asc-expedition-scene h3{font-family:Cinzel,serif;font-size:clamp(1.25rem,3vw,1.8rem);color:#D4B675}
      .asc-expedition-scene p,.asc-expedition .p1-decision p{color:#E4E6ED;font-size:1rem;line-height:1.65}
      .asc-expedition .p1-decision{margin:0;padding:20px;background:transparent;border:0}
      .asc-expedition>.p1-done{margin:12px 20px;padding:12px;border-left:2px solid #43B89C;background:#121B2B}
      .asc-expedition>.p1-progress{margin:0 20px 20px}
      .asc-decision-heading{display:flex;align-items:center;justify-content:space-between;gap:12px;color:#D4B675;margin-bottom:12px}
      .asc-decision-heading span{display:flex;gap:6px}
      .asc-decision-heading i{width:8px;height:8px;border:1px solid #8D78C7;transform:rotate(45deg)}
      .asc-decision-heading i.done{background:#43B89C;border-color:#43B89C}
      .asc-decision-heading i.current{background:#D4B675;border-color:#D4B675}
      .asc-expedition .choice-btn{display:flex;align-items:center;gap:12px;text-align:left;min-height:52px;padding:12px;background:#202D40;color:#E4E6ED;border:1px solid #8D78C755;border-radius:10px;white-space:normal}
      .asc-expedition .choice-btn:hover,.asc-expedition .choice-btn:focus-visible{border-color:#D4B675;background:#29364A}
      .asc-choice-number{flex:none;color:#D4B675;font-size:.8rem;font-weight:700}
      @media(max-width:620px){.asc-expedition-scene{padding:16px;min-height:150px}.asc-expedition .p1-decision{padding:14px}}
      .p1-choices{display:grid;gap:7px;margin-top:10px}
      .p1-time{display:flex;justify-content:space-between;align-items:center;margin:12px 0 6px;color:var(--muted);font-size:.8rem}
      .p1-time strong{color:var(--gold);font-size:1.2rem;font-variant-numeric:tabular-nums}
      .p1-progress{height:8px;background:rgba(255,255,255,.1);border-radius:99px;overflow:hidden;margin:8px 0 12px}
      .p1-progress span{display:block;height:100%;width:0;background:linear-gradient(90deg,#a855f7,#ffd166);transition:width .4s linear}
      .p1-done{color:var(--ok);font-weight:800;margin:8px 0}
      .p1-runes{display:grid;gap:8px;margin:10px 0}
      .p1-rune{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:10px;border:1px solid var(--border);border-radius:10px}
      .asc-rune{position:relative;display:grid;grid-template-columns:48px minmax(0,1fr) auto;gap:12px;background:linear-gradient(115deg,#202D40,#080C15);border-radius:14px}
      .asc-rune-glyph{display:grid;place-items:center;width:46px;height:46px;border:1px solid var(--rune-color);border-radius:12px;color:var(--rune-color);font-size:26px;background:#080C15;text-shadow:0 0 12px currentColor}
      .asc-rune[data-rarity="3"] .asc-rune-glyph,.asc-rune[data-rarity="4"] .asc-rune-glyph,.asc-rune[data-rarity="5"] .asc-rune-glyph{box-shadow:0 0 14px var(--rune-color)}
      .asc-rune[data-rarity="5"] .asc-rune-glyph{animation:asc-rune-pulse 3s ease-in-out infinite}
      .asc-rune[data-equipped="true"]{border-left-width:4px}
      @keyframes asc-rune-pulse{50%{filter:brightness(1.4)}}
      @media(max-width:620px){.asc-rune{grid-template-columns:48px minmax(0,1fr)}.asc-rune button{grid-column:2;justify-self:start;min-height:44px}}
      @media(prefers-reduced-motion:reduce){.asc-rune-glyph,#p1Aura span{animation:none!important}}
      .rune-tabs,.rune-options{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px;margin:12px 0}.rune-tabs button[aria-pressed=true],.rune-option[aria-pressed=true]{border-color:#d4b675;background:#393345;color:#fff0c5}.rune-option{display:grid;gap:4px;text-align:left;white-space:normal;min-width:0}.rune-option span{font-size:1.4rem}.rune-option small{color:#b8c6d6}.rune-altar-heading{padding:18px;border-radius:12px;border:1px solid #786541;background:radial-gradient(ellipse at 50% 100%,#59437255,transparent 65%),linear-gradient(115deg,#151d2d,#26314b)}.rune-altar-heading p{margin:6px 0;color:#cad2e0}.rune-altar{position:relative;width:min(270px,90%);aspect-ratio:1;margin:16px auto;background:radial-gradient(circle,#c49d5d22 0 23%,#26354b88 24% 47%,#111a2b 48%);border:1px solid #89754e;border-radius:50%;display:grid;place-items:center}.rune-altar-slot{position:absolute;display:grid;place-items:center;width:23%;aspect-ratio:1;border:1px dashed #728299;border-radius:12px;color:#728299;font-size:clamp(24px,6vw,36px);background:#111a2b}.rune-altar-slot.filled{border:1px solid var(--rune-color);color:var(--rune-color);box-shadow:0 0 12px #bfa36940}.rune-altar-slot:nth-child(1){top:5%;left:38.5%}.rune-altar-slot:nth-child(2){right:5%;top:38.5%}.rune-altar-slot:nth-child(3){bottom:5%;left:38.5%}.rune-altar-slot:nth-child(4){left:5%;top:38.5%}.rune-altar-core{font-size:1.35rem;color:#e6c983;font-weight:700}.rune-preview{display:grid;gap:4px;text-align:center;padding:12px;background:#151e30;border:1px solid #796643;border-radius:12px}.rune-preview strong{font-size:1.2rem}.rune-merge-submit{width:100%;margin:12px 0;min-height:44px}.rune-fusion-dialog{width:min(420px,90vw);color:#ece6db;background:#111a2b;border:1px solid #d4b675;border-radius:16px;text-align:center;padding:22px}.rune-fusion-dialog::backdrop{background:#080c15cc}.rune-fusion-orbit{position:relative;width:140px;height:140px;margin:auto;animation:rune-fuse .85s ease-in forwards}.rune-fusion-orbit span{position:absolute;left:50%;top:50%;font-size:32px;transform:translate(-50%,-50%) rotate(var(--angle)) translateY(-50px) rotate(calc(-1 * var(--angle)));animation:rune-pull .85s ease-in forwards}.rune-fusion-result{animation:rune-reveal .35s .85s both}.rune-fusion-result>span{font-size:48px}.rune-fusion-result button{margin-top:12px;width:100%}@keyframes rune-fuse{to{transform:rotate(270deg);opacity:0}}@keyframes rune-pull{to{transform:translate(-50%,-50%);filter:brightness(3)}}@keyframes rune-reveal{from{opacity:0;transform:scale(.9)}to{opacity:1;transform:scale(1)}}@media(prefers-reduced-motion:reduce){.rune-fusion-orbit{display:none}.rune-fusion-result{animation:none}}
      .p1-rune p{font-size:.78rem;color:var(--muted)}
      .p1-goal{margin:12px 0}.p1-goal>div:first-child{display:flex;justify-content:space-between;gap:10px;font-size:.82rem}.p1-goal strong{color:var(--gold)}
      @media(max-width:620px){.p1-resource-row{grid-template-columns:1fr}.p1-heading{align-items:center}.p1-rune{align-items:flex-start;flex-direction:column}}
    `;
    document.head.appendChild(style);
  }

  const originalRenderAll = renderAll;
  renderAll = function (shouldSyncCloud = false) {
    initPart1State();
    if(state.initialized && state.realDay<=Mundo.rules.journey && !isAdminRoute()){
      dfDailyPrompt(state.style,state.realDay);
    }
    originalRenderAll(shouldSyncCloud);
    renderPart1Panel();
  };

  window.aeternaPart1 = {
    start: beginExpedition, choose: chooseExpeditionOption, finishExpedition,
    render:renderPart1Panel, renderRunes, dailyPrompt:dfDailyPrompt, bonus, rechargeMs, farm: startFarm, finishFarm, written: completePart1Written, toggleRune, runeTab:tab=>{runeTab=tab==='merge'?'merge':'inventory';renderRunes();}, pickRuneGroup:key=>{runeGroup=key;runeSelected=null;renderRunes();}, pickRune:id=>{if(runeSelected.includes(id))runeSelected=runeSelected.filter(x=>x!==id);else if(runeSelected.length<4)runeSelected=[...runeSelected,id];renderRunes();}, mergeRunes:async button=>{if(button.disabled||!confirm('Consumir as quatro runas selecionadas para criar uma de raridade superior?'))return;try{const result=await globalThis.convergeRunes(JSON.parse(button.dataset.runeMerge));if(result)showRuneFusion(result);}catch(e){showToast(e?.message||'Convergência indisponível.');}}
  };

  // Atualiza timers e renova as missões automaticamente às 07h de Brasília,
  // inclusive quando a página permanece aberta.
  installStyles();
  initPart1State();
  setInterval(() => {
    if(document.hidden||!state?.initialized||globalThis.activityRechargeBusy||globalThis.militaryLocked)return; const before=state.expeditionCharges; const changed = applyDailyReset(); applyChargeRegen(); updateShieldRemaining(); if(before!==state.expeditionCharges)saveState(true);
    if (changed) renderAll(true); else tickTimers();
  }, 1000);
  window.addEventListener('load', () => { initPart1State(); renderPart1Panel(); }, { once:true });
})();

