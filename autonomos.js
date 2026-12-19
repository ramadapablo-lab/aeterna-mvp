// A lista pública não entra em state, no salvamento, nas alianças ou no contador de presença.
const Autonomos=(()=>{
  const el=id=>document.getElementById(id);
  const text=value=>String(value??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
  const date=value=>value?new Date(value).toLocaleString('pt-BR'):'—';
  const activities={campo:'No Campo de Coleta',coleta:'Retornou da coleta',missão:'Concluiu a missão escrita',
    expedição:'Retornou da expedição',descanso:'Em descanso',repouso:'Jornada encerrada'};
  const rarity=['Comum','Incomum','Rara','Épica','Lendária','Mítica'];
  let agents=[];
  function receive(list){
    agents=list.filter(x=>x.agent===true && /^AUT-\d+$/.test(x.code)).map(x=>({
      ...x, name:text(x.name),style:text(x.style),level:Math.max(1,Mundo.legacyAge(Mundo.day())+Math.floor(x.steps/(Mundo.rules?.levelSteps||1231)))
    }));
  }
  function ranking(humans,me,day){
    const rows=[...humans,...agents.map(x=>({...x,phaseTier:Mundo.tier(day)}))];
    const self={code:me.chronicleCode,steps:me.steps};
    const board=[self,...rows.filter(x=>!x.historical)].sort((a,b)=>b.steps-a.steps||a.code.localeCompare(b.code));
    const pos=new Map(board.map((r,i)=>[r.code,i+1]));
    const banner=el('realmRank');
    if(banner)banner.textContent='Classificação da Era · Você em '+pos.get(self.code)+'º de '+board.length+' · '+agents.length+' Autônomos';
    return rows.map(r=>({...r,rank:pos.get(r.code)})).sort((a,b)=>(a.rank??Infinity)-(b.rank??Infinity));
  }
  function detail(r){
    if(!r.agent)return '';
    const runes=(r.runes||[]).map(v=>text(v.type)+' · '+rarity[v.rarity]).join(' / ');
    const recent=(r.history||[]).map(h=>'<li>'+Mundo.age(h.day)+' anos'+' · '+activities[h.activity]+' · +'+Number(h.points)+'</li>').join('');
    return `<div class="auto-body">
      <span class="auto-tag">✦ Autônomo · ${text(r.personality)}</span>
      ${r.epithet?'<em>'+text(r.epithet)+'</em>':''}
      <div>${activities[r.activity]||'Aguardando a jornada'}${r.last&&r.activity!=='repouso'?' · '+date(r.last):''}</div>
      <details data-auto="${r.code}"><summary>Poder ${Number(r.power)} · Runas e histórico</summary>
      <div>Defesas vencidas · ${Number(r.defenses)}</div>${runes||'Sem runas equipadas'}<ul>${recent}</ul></details></div>`;
  }
  function news(value){return typeof value==='string'&&value.startsWith('auto-')?value.slice(5):'';}
  async function admin(save=false){
    if(!adminUnlocked)return;
    const root=el('autoAdmin'),status=el('autoStatus');
    if(root.inert)return;
    root.inert=true;
    try{
      const config=save?{enabled:el('autoEnabled').checked,maintenance:el('autoPause').checked,
        batch:Number(el('autoBatch').value),quota:Number(el('autoQuota').value)}:null;
      const {data:s,error}=await sbClient.rpc('agent_admin',{config});
      if(error||!s||!adminUnlocked)throw Error();
      el('autoEnabled').checked=s.enabled;
      el('autoPause').checked=s.maintenance;
      el('autoBatch').value=s.batch;
      el('autoQuota').value=s.quota;
      status.textContent=[s.maintenance?'Manutenção':s.enabled?'Ativo':'Desativado',
        s.population+' habilitados',s.processed+' ações hoje','Última execução '+date(s.last_run),
        'Próxima prevista '+date(s.next),'Falhas '+s.failures+(s.failed_at?' · '+date(s.failed_at)+' ('+s.last_error+')':'')].join(' • ');
      el('autoSave').disabled=false;
    }catch{
      status.textContent='Não foi possível consultar ou aplicar os limites. Atualize e tente novamente.';
      el('autoSave').disabled=true;
    }finally{root.inert=false;}
  }
  return {receive,ranking,detail,news,admin,get count(){return agents.length}};
})();
