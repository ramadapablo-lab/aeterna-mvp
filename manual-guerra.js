// Manual público e simulador local: configuração recebida do motor militar.
window.ManualGuerra=(()=>{
 const fmt=n=>Number(n).toLocaleString('pt-BR',{maximumFractionDigits:2});
 const esc=s=>String(s??'').replace(/[<>&"']/g,c=>'&#'+c.charCodeAt(0)+';');
 const i=n=>Math.max(0,Math.trunc(Number(n)||0));
 const input=(key,label,value=0)=>'<label>'+esc(label)+'<input name="'+key+'" type="number" min="0" max="100000000" step="1" value="'+value+'" required></label>';
 const chapter=(title,body)=>'<details><summary>'+esc(title)+'</summary>'+body+'</details>';
 const p=t=>'<p>'+esc(t)+'</p>';
 const table=(heads,rows)=>'<div style="overflow:auto"><table><thead><tr>'+heads.map(h=>'<th>'+esc(h)+'</th>').join('')+'</tr></thead><tbody>'+rows.map(r=>'<tr>'+r.map(v=>'<td>'+esc(v)+'</td>').join('')+'</tr>').join('')+'</tbody></table></div>';
 function calculate(c,v){
   const mode=v.mode,duel=mode==='duel'||mode==='alliance_duel',team=mode==='alliance_duel';
   const normalize=(x,side)=>x.attack==null||x.defense==null?x:{points:side==='attack'?i(x.attack)+Math.floor(i(x.defense)*.3):i(x.defense)+Math.floor(i(x.attack)*.3),power:Math.floor((i(x.attack)+i(x.defense))/2)};
   const attackers=v.attack.map(x=>normalize(x,'attack')).slice(0,mode==='duel'?1:4).filter((x,j)=>j===0||i(x.points)>0||i(x.power)>0);
   const defenders=v.defense.map(x=>normalize(x,'defense')).slice(0,mode==='duel'?1:4).filter((x,j)=>j===0||i(x.points)>0||i(x.power)>0);
   const total=(a,k)=>a.reduce((s,x,j)=>s+Math.floor(i(x[k])*(j===0||team?100:c.support_pct)/100),0);
   const baseAttack=total(attackers,'points'),baseDefense=total(defenders,'points');
   const attackPower=total(attackers,'power'),defensePower=total(defenders,'power')+(mode==='raid'?i(v.territory):0);
   const ap=baseAttack-Math.min(baseAttack,i(v.attackReduction));
   const dp=baseDefense-Math.min(baseDefense,i(v.defenseReduction))+(mode==='raid'?i(v.territory):0);
   const honor=duel?null:defensePower*100>=attackPower*c.honor_pct&&!(attackers.length>=3&&defenders.length===1);
   const outcome=ap>dp?'attack':duel&&ap===dp?'draw':'defense';
   const protection=c.warehouse_protection[Math.min(c.warehouse_protection.length-1,Math.max(0,i(v.warehouse)-1))];
   const stock=i(v.stock),protectedQty=Math.ceil(stock*protection/100),exposed=stock-protectedQty;
   let taken=0;
   if(mode==='raid'&&c.loot_curve){const ratio=dp?ap*100/dp:ap>0?200:0;const nodes=c.loot_curve;let pct=nodes[0][1];for(let j=1;j<nodes.length;j++){const [x,y]=nodes[j], [a,b]=nodes[j-1];if(ratio>=x){pct=y;continue;}if(ratio>a)pct=b+(ratio-a)*(y-b)/(x-a);break;}taken=Math.floor(exposed*Math.min(pct,honor?c.normal_loot_pct:c.dishonorable_loot_pct)/100);}
   else if(mode==='raid'&&outcome==='attack'){
     const cap=BigInt(honor?c.normal_loot_pct:Math.min(c.normal_loot_pct,c.dishonorable_loot_pct));
     const divisor=dp===0?1n:BigInt(dp);
     const raw=dp===0?cap:BigInt(c.normal_loot_pct)*BigInt(ap-dp);
     const numerator=raw<cap*divisor?raw:cap*divisor;
     taken=Number(BigInt(exposed)*numerator/(100n*divisor));
   }
   return {ap,dp,attackPower,defensePower,requiredPower:Math.ceil(attackPower*c.honor_pct/100),honor,outcome,protectedQty,exposed,taken,remaining:stock-taken};
 }
 function html(c){
   const time=n=>n/60+' min';
   const row=(n)=>[n+1,fmt(c.habitat_points[n]),fmt(c.sentinel_points[n])];
   const points=(key)=>c[key].map(fmt).join(' · ');
   const simulator='<h4>Simulador de combate</h4>'+p('Informe ataque pessoal e defesa pessoal já consolidados de cada participante. Use zero nos espaços sem reforço. A defesa territorial só entra no saque. Os dados são hipotéticos; o simulador não consulta adversários nem altera a crônica.')+
   '<form id="warSimulator"><label>Modalidade<select name="mode"><option value="attack">Ataque direto</option><option value="raid">Saque do habitat</option><option value="alliance_duel">Duelo de alianças</option></select></label>'+
   ['attack','defense'].map((side)=>'<fieldset><legend>'+(side==='attack'?'Atacantes':'Defensores')+'</legend>'+[0,1,2,3].map(j=>'<div class="war-sim-row">'+input(side+j+'p',(j?'Apoio '+j:'Principal')+' · ataque pessoal',j?0:600)+input(side+j+'h','Defesa pessoal',j?0:400)+'</div>').join('')+'</fieldset>').join('')+
   input('territory','Defesa territorial (só em saques)',250)+input('aReduction','Contrapesos que reduzem o ataque')+input('dReduction','Contrapesos que reduzem a defesa')+
   '<label>Armazém<select name="warehouse">'+c.warehouse_protection.map((x,j)=>'<option value="'+(j+1)+'">Nível '+(j+1)+' · protege '+x+' de cada 100 unidades</option>').join('')+'</select></label>'+
   input('stock','Quantidade de um recurso ou objeto exposto à regra do armazém',1000)+'<button type="submit">Calcular resultado</button><output id="warSimResult" aria-live="polite"></output></form>';
   return '<h3>Manual de Guerra</h3>'+
   chapter('1. Modalidades',table(['Modalidade','Preparação','Saque'],[['Ataque solo ou em grupo',c.attack_seconds+' s','Não'],['Invasão de habitat solo ou em grupo',c.attack_seconds+' s',c.loot_curve?'Sim, conforme a proporção dos pontos':'Sim, se vencer'],['Duelo Tático','15 s de aceite + 7 × 15 s','Não'],['Duelo de alianças',c.alliance_duel_seconds+' s','Não']])+p('Sem limite diário, sem consumo de cargas e sem compensação pela quantidade de participantes. Um combate ativo por personagem.'))+
   chapter('2. Atributos, estilos e fórmulas',(c.age_curve?p('Ataque ou defesa pessoal = base da idade + equipamento + runas + estilo + herança. Arcanista usa magia; Sombra recebe 20 pontos por 100 de ataque próprio, Arcanista 15 de ataque e 5 de defesa; Bastião 20 de defesa pessoal. A herança não recebe multiplicadores de estilo. Ataque efetivo: 100% ataque pessoal + 30% defesa pessoal. Defesa efetiva: 100% defesa pessoal + 30% ataque pessoal. Em saques, somar toda a defesa territorial.')+table(['Idade','Pontos base'],c.age_curve):p('Ataque = 3 × Força + 2 × Velocidade + Armadura + bônus. Defesa pessoal = Força + 2 × Velocidade + 3 × Armadura + bônus. Arcanistas usam Magia em lugar da Força. Os bônus de estilo, equipamento, runas e herança aparecem em pontos no seu perfil militar. Velocidade equipada já entra no atributo. Não somar poder geral novamente.')+
    p('Bastião soma defesa pessoal; Sombra soma ataque; Arcanista soma ataque mágico; Sentinela soma defesa territorial. O bônus pessoal de estilo é '+c.style_base+' + '+c.style_per_day+' por dia da jornada, até o dia 60. Os contrapesos reduzem somente os pontos pessoais do estilo adversário aplicável. Ataque estritamente maior vence; empate favorece a defesa, salvo duelo.'))+
    p('Contrapesos: somente um ativo, redução de 100, 200, 300 ou 400 pontos do estilo correspondente. Runas ofensivas e defensivas por raridade: '+points('rune_points')+' pontos. No máximo duas runas equipadas. Divindade divide os pontos igualmente entre ataque e defesa.'))+
   chapter('3. Honra e covardia',p('O poder de honra é a média entre ataque pessoal e defesa pessoal (arredondada para baixo), somando apoios na proporção aplicável. Em saques, soma-se também a defesa territorial do habitat atacado ao poder comparável do defensor. A defesa precisa ter '+c.honor_pct+' pontos a cada 100 de poder ofensivo. Três ou quatro atacantes contra apenas um defensor são desonrosos mesmo que esse requisito seja atendido. Duelos não usam a regra de honra.')+p('Um ataque desonroso continua possível: sem recompensa militar ofensiva, saque reduzido a até '+c.dishonorable_loot_pct+' de cada 100 bens expostos e Marca da Covardia por '+c.cowardice_seconds/3600+' horas.'))+
   chapter('4. Ataques e reforços',p('A confirmação inicia '+c.attack_seconds+' segundos de preparação. O atacado fica impedido de movimentar seus bens ou mudar seu estado, podendo pedir reforços no chat. Atributos congelados na declaração e no aceite do apoio. Só o iniciador pode cancelar antes da resolução.')+p('Cada um dos até três reforços entrega '+c.support_pct+' pontos de cada 100 de seus próprios pontos pessoais. Exemplo: 1.000 pontos rendem '+Math.floor(1000*c.support_pct/100)+' pontos de apoio. O principal usa todos os pontos. Reforços não levam a defesa do próprio habitat.'))+
   chapter('5. Duelos',p('Duelo Tático consentido, sem idade mínima: 15 segundos para aceitar o desafio e 7 rodadas com até 25 segundos para escolher uma ação secreta por jogador e 5 segundos de revelação do resultado antes da próxima escolha. Energia começa em 3 e tem máximo 5; Atacar e Defender recuperam 1; Concentrar recupera 2; Esquivar gasta 1; Contra-atacar gasta 2; Especial gasta 3. Sem ação, Defesa automática. O vencedor rouba Vitalidade do perdedor; ganha o duelo quem obtiver maior ganho líquido ou zerar o rival. A Vitalidade inicia em 1.000 às 07h, sem regeneração ou compra durante o dia. O excedente integra Soberanos da Arena; somente participantes de duelos concluídos aparecem no ranking. Intervalo de 1 h entre o mesmo par. A janela de reconhecimento militar continua sendo de 6 h. Duelo não usa honra, não saqueia, não remove nem concede escudo. O duelo de alianças mantém as regras anteriores: '+c.alliance_duel_seconds+' s, pontos pessoais e política de aceite da aliança. Sem aceite, expira; após aceito, não pode ser cancelado.')+(globalThis.TacticalDuel?.help?.()||''))+
   chapter('6. Saques e armazéns',table(['Habitat','Defesa natural (pontos)','Sentinela adicional (pontos)'],c.habitat_points.map((x,j)=>row(j)))+p('Até duas estruturas armadas; seus bônus especializados só valem durante defesa do próprio habitat. Baluarte: '+points('fort_points')+' pontos territoriais nos níveis I a IV. Informe os bônus pessoais aplicáveis na simulação. Até quatro decorações defensivas instaladas, contando as mais fortes. Defesa por objeto instalado: '+points('decor_points')+' pontos por raridade. Apenas saques somam defesa territorial.')+
    table(['Armazém','Protegido de cada 100 unidades'],c.warehouse_protection.map((x,j)=>[j+1,x]))+
    (c.loot_curve?p('Mesmo uma derrota pode render saque parcial. Consulte a relação entre pontos finais de ataque e defesa, após contrapesos. Entre os valores da tabela, o saque aumenta proporcionalmente. Desonra limita a 20 de cada 100 bens expostos.')+table(['Ataque a cada 100 de defesa','Bens saqueados a cada 100 expostos'],c.loot_curve):p('O saque retira de cada estoque a parcela exposta após a proteção, arredondada para baixo. Se o ataque vencer, a diferença de pontos dividida pela defesa multiplica o teto de '+c.normal_loot_pct+' de cada 100 expostos; o limite cai para '+c.dishonorable_loot_pct+' em desonra. Defesa zero e ataque positivo aplicam o teto. Madeira, ferro e demais materiais e objetos fabricados elegíveis seguem o mesmo cálculo.'))+
    p('Equipamentos, runas, escudos, Áureos, objetos instalados, estrutura, itens premium, carga das carroças já fora e reconhecimento militar não podem ser saqueados. O principal recebe tudo se estiver sozinho; com apoios, recebe '+c.attack_leader_share+' de cada 100 e o restante é dividido igualmente pelos apoios. Restos são distribuídos pelo maior resto fracionário, com principal primeiro e código em empate.'))+
   chapter('7. Escudos',p('Infância protegida contra ataques não consentidos; pode duelar. No Arrebatamento, apenas duelo individual consentido. O escudo automático dura '+time(c.post_attack_seconds)+' somente quando o defensor é atacado e derrotado. Não pode ativar escudo durante a preparação; o iniciador perde a proteção ativa ao declarar ofensiva. Escudos guardados permanecem no inventário e podem ser acumulados. Cancelar ataque impede nova declaração contra o mesmo alvo por '+time(c.cancel_attack_seconds)+'.'))+
   chapter('8. Insígnias, Glória e rankings',table(['Resultado','Insígnias'],[['Vitória em duelo',5],['Ataque direto solo',5],['Ataque direto em grupo (principal)',3],['Saque (principal)',2],['Defesa pessoal (principal)',7],['Defesa de habitat (principal)',5],['Apoio ofensivo vitorioso',1],['Apoio defensivo vitorioso',2],['Derrota ofensiva',-3],['Derrota defensiva',-1]])+p('Glória é a soma histórica de Insígnias positivas, não diminui com derrotas. Insígnias podem diminuir, sem saldo negativo. Condecorações são permanentes. Quatro rankings: Alianças Temíveis, Alianças Inabaláveis, Os Mais Letais e Os Implacáveis Guardiões. A mesma vitória válida contra o mesmo adversário conta uma vez a cada '+c.ranking_window_seconds/3600+' horas por papel. Saques podem continuar respeitando proteções. Autônomos, empates e vitórias ofensivas desonrosas não geram pontuação.'))+
   chapter('9. Alianças e Transcendência',p('Até quatro membros. Ao entrar no Arrebatamento, você sai da aliança; se for líder, o remanescente de maior poder assume. Como o calendário da Era é coletivo, todos podem sair juntos. O ranking histórico permanece. A Transcendência conserva o patrimônio e herda '+c.inherit_attack_pct+' pontos de cada 100 de ataque permanente e '+c.inherit_defense_pct+' de cada 100 de defesa permanente; equipamentos e runas não entram duas vezes. O Selo das Existências registra a geração.'))+
   chapter('10. Integridade da guerra',p('Combates combinados para manipular pontuação, derrotas intencionais e saques disfarçados podem gerar alertas para análise da administração. Um alerta não é prova de fraude nem punição automática.'))+
   simulator;
 }
 function bind(root,c){
  const form=root.querySelector('#warSimulator');if(!form)return;
  form.addEventListener('submit',e=>{
    e.preventDefault();const f=new FormData(form),side=name=>[0,1,2,3].map(j=>({attack:i(f.get(name+j+'p')),defense:i(f.get(name+j+'h'))}));
    const r=calculate(c,{mode:f.get('mode'),attack:side('attack'),defense:side('defense'),territory:f.get('territory'),attackReduction:f.get('aReduction'),defenseReduction:f.get('dReduction'),warehouse:f.get('warehouse'),stock:f.get('stock')});
    const title={attack:'Vitória do atacante',defense:'Vitória do defensor',draw:'Empate'}[r.outcome];
    form.querySelector('output').innerHTML='<strong>'+title+'</strong>'+p('Ataque: '+fmt(r.ap)+' pontos · Defesa: '+fmt(r.dp)+' pontos')+(r.honor===null?p('Duelo consentido: sem regra de honra.'):p((r.honor?'Honroso':'Desonroso')+' · defesa possui '+fmt(r.defensePower)+' de '+fmt(r.requiredPower)+' pontos exigidos para honra.'))+(f.get('mode')==='raid'?p('Protegidas: '+fmt(r.protectedQty)+' · Expostas: '+fmt(r.exposed)+' · Retiradas: '+fmt(r.taken)+' · Restantes: '+fmt(r.remaining)+' unidades.'):'');
  });
 }
 return {html,bind,calculate};
})();
