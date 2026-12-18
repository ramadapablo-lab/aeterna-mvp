const ArteReino=(()=>{
 const people={alvor:'Alvor',nyxel:'Nyxel',ametis:'Ametis',solis:'Solis',zefiro:'Zéfiro',florael:'Florael',coralim:'Coralim',rosalia:'Rosália',aquaris:'Aquaris',rubion:'Rubion'};
 const kinds={material:'recursos',gear:'equipamentos',counter:'equipamentos',decor:'decoracoes',use:'consumiveis',aspect:'aspectos',relic:'reliquias'};
 const url=name=>'./assets/riquezas/'+name+'.webp';
 const home=(p,n)=>url('habitats/'+p+'/'+p+'_nivel_0'+n);
 const item=a=>url(kinds[a.kind]+'/'+a.id);
 const map=p=>url('mapas/'+(p||'global'));
 return {people,url,home,item,map};
})();
