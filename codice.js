// Arquivo do Reino. Sem consultas ou gravações ao banco.
(() => {
 const root=document.getElementById('codexPanel');
 if(!root||!Array.isArray(window.AETERNA_CODEX))return;
 const entries=window.AETERNA_CODEX;
 const nav=document.createElement('nav');nav.className='codex-nav';nav.setAttribute('aria-label','Povos de Aeterna');
 const article=document.createElement('article');article.className='codex-page';article.setAttribute('aria-live','polite');
 const element=(tag,value,cls)=>{const x=document.createElement(tag);if(value!==undefined)x.textContent=value;if(cls)x.className=cls;return x;};
 const render=id=>{
   for(const b of nav.querySelectorAll('button'))b.setAttribute('aria-pressed',String(b.dataset.people===id));
   article.replaceChildren();article.classList.toggle('codex-eternal',id==='ravena');
   if(id==='ravena'){article.append(element('p','Ravena é a Eterna.'));return;}
   const x=entries.find(e=>e.id===id);if(!x)return;
   const intro=element('header',undefined,'codex-intro');
   const image=document.createElement('img');image.alt='Arte do povo '+x.name;image.loading='lazy';
   image.src=typeof getCreaturePortraitPath==='function'?getCreaturePortraitPath({creatureId:x.id,phaseTier:3,portraitVariant:x.id==="rosalia"?"f":"m"}):'./mai_'+x.id+'.jpg';
   image.onerror=()=>{image.hidden=true;};
   const facts=element('div');facts.append(element('h3',x.name),element('p',x.race),element('p','Cor primordial: '+x.color),element('p','Habitat ancestral: '+x.habitat),element('p','Legado: '+x.legacy));
   intro.append(image,facts);article.append(intro);
   for(const s of x.sections){
     if(!s.paragraphs.length)continue;
     const section=element('section');section.append(element('h4',s.heading));
     for(const para of s.paragraphs)section.append(element('p',para));
     article.append(section);
   }
   article.append(element('blockquote',x.motto));
 };
 for(const x of [...entries,{id:'ravena',name:'Ravena'}]){
   const b=element('button',x.name,'secondary');b.type='button';b.dataset.people=x.id;b.addEventListener('click',()=>render(x.id));nav.append(b);
 }
 root.append(nav,article);render(entries[0].id);
})();
