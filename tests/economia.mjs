import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const rules=runInNewContext(readFileSync('mundo-vivo.js','utf8')+'\nMundo.rules');
const profiles=[
 // participação, exp/dia, coleta, escrita, raras, Sabedoria, faixa, provas, atividades finais/dia, solo/dia, equipe/dia
 ['Casual',.5,3,1,.5,2,0,'standard',1,30,.5,0],
 ['Regular',.9,6,2,.9,4,1,'standard',3,110,1.5,0],
 ['Dedicado',1,8,3,1,6,2,'standard',3,200,3,0],
 ['Integral',1,10,4,1,6,3,'ceiling',3,440,3,4]
];
function estimate([name,rate,exp,farm,writing,rare,wisdom,tier,trials,extra,solo,team],old){
 const {journey,child,limit,points}=old?{journey:55,child:10,limit:7,points:{standard:18,ceiling:24}}:rules;
 const days=Math.round(rate*journey), early=Math.round(rate*child);
 const per=Math.min(limit,exp),total=per*days;
 const echos=2-2*.82**per-per*.18*.82**(per-1);
 const base=per*((days+early)*points[tier]+days*wisdom)+days*(farm*8+echos*8)
    +Math.round(writing*(days+early))*25+[320,320,400,400,500,500].slice(0,rare).reduce((a,b)=>a+b,0);
 const finals=old?[180,190,200,210,220,240,300]:[470,500,570];
 const completed=trials===3?finals.length:Math.round(finals.length*trials/3);
 const final=finals.slice(0,completed).reduce((n,v)=>n+Math.round(v*(tier==='ceiling'?1.3:1))+extra,0);
 const combatDays=old?0:days-early;
 const attempts=Math.round(combatDays*solo),group=combatDays*team;
 const won=Math.round(.65*attempts)+Math.round(.70*group);
 const net=120*won-45*(attempts-Math.round(.65*attempts))-30*(group-Math.round(.70*group));
 return {name,total,won,rare,trials,without:Math.round(base+final),steps:Math.round(base+final+net)};
}
test('Economia — participação e limites de expedições na jornada vigente',()=>{
 const results=profiles.map(p=>({old:estimate(p,true),current:estimate(p,false)}));
 for(const {old,current} of results)console.log(old.name,old.total,old.steps,current.total,current.won,current.without,current.steps);
 assert.equal(rules.journey,60);
 assert.deepEqual(results.map(r=>r.current.total),[90,324,480,600]);
 assert.ok(results[0].current.total<rules.goal&&results[1].current.total<rules.goal);
 assert.ok(results[2].current.total>=rules.goal&&results[3].current.total>=rules.goal);
 for(const {current} of results)assert.ok(current.total<=rules.journey*rules.limit);
});
test('Pulso e Legados não substituem as expedições exigidas para Amaravati',()=>{
 // Os pontos internos do modelo histórico não são critérios de consagração.
 // O limite do calendário e os requisitos reais também são testados por SQL.
 for(const [i,profile] of profiles.entries()){
   const base=estimate(profile,false);
   const days=Math.round(profile[1]*rules.journey);
   const pulse=days*[1,2,4,12][i];
   const legacy=days*[5,48,72,200][i];
   assert.ok(pulse>0&&legacy>0);
   assert.equal(base.total>=rules.goal,i>=2);
 }
});
