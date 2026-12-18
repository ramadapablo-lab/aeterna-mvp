const fs=require('fs'),assert=require('assert/strict');
global.window={};require('../part22-narratives.js');
const bank=window.aeterna22.bank;
const profiles={
alvor:['Alvor','Galeria Opalina','Pátio dos Espelhos','Trilha da Raposa Branca','Arquivo do Prisma','Vale das Pérolas'],
nyxel:['Nyxel','Observatório das Sombras','Galeria da Lua','Bosque Silencioso','Arquivo da Noite','Varanda das Estrelas'],
ametis:['Ametis','Galeria Violeta','Salão de Ametista','Trilha das Gemas','Pátio do Crepúsculo','Arco Púrpura'],
solis:['Solis','Terraço Solar','Praça da Aurora','Caminho Dourado','Galeria do Sol','Pátio do Poente'],
zefiro:['Zéfiro','Cais dos Ventos','Mirante das Velas','Arco de Arenito','Pátio das Nuvens','Escarpa de Marfim'],
florael:['Florael','Bosque Primordial','Clareira das Raízes','Jardim das Folhas','Galeria de Trepadeiras','Santuário Verde'],
coralim:['Coralim','Pátio das Brasas','Galeria de Basalto','Terraço da Forja','Caminho das Cinzas','Arco do Vulcão'],
rosalia:['Rosália','Jardim das Rosas','Pátio de Pétalas','Galeria de Espinhos','Clareira Rosada','Arco de Primavera'],
aquaris:['Aquaris','Salão das Marés','Pátio de Nácar','Galeria de Calcário','Mirante das Correntes','Arco de Coral'],
rubion:['Rubion','Salão Rubro','Terraço de Rubis','Galeria Dracônica','Pátio das Chamas','Trilha Escarlate']
};
const dark=fs.readFileSync('scripts/narrative-fourth.txt','utf8').trim().split('\n').filter(l=>l&&!l.startsWith('#'));
const fourth={};let phase;for(const l of dark){if(/^\d$/.test(l)){phase=+l;fourth[phase]=[];}else fourth[phase].push(l.split('|'))}
const trait=(s,child)=>/trai|entregar o aliado|vender a rota|abandonar os aliados/i.test(s)?'traidor':/suborn|propina|comprar votos|corrup/i.test(s)?'corrupto':/ameaç|coagir|intimid|chantage|extor/i.test(s)?'intimidador':/atacar|agredir|golpear|executar|aprisionar|incendiar|emboscada|capturar/i.test(s)?'impiedoso':/fals|ment|inventar|engan|incrimin|culpar|fraud|atribuir/i.test(s)?'mentiroso':/destru|sabot|apagar/i.test(s)?'vingativo':child?'egoísta':'ganancioso';
const all=[];const add=(phase,kind,source,choices)=>{const i=all.filter(x=>x.phase===phase).length;all.push({...source,phase,kind,ordinal:i+1,sourceId:source.id,minDay:[0,1,6,21,60][phase],choices});};
const addOld=(phase,kind,source,alt)=>{assert(alt);const cs=source.choices.map(c=>({...c}));const [label,text]=alt;cs.push({label,trait:trait(label,phase===1),quality:phase===1?(all.length%3===0?2:1):[2,1,2,0][all.length%4],text});add(phase,kind,source,cs)};
for(let p=1;p<=3;p++){const entries=bank.exp.filter(x=>x.id.startsWith('df-')&&x.minDay===[0,1,6,21][p]);assert.equal(entries.length,fourth[p].length);entries.forEach((x,i)=>addOld(p,'exp',x,fourth[p][i]));}
for(const line of fs.readFileSync('scripts/narrative-additions.txt','utf8').trim().split('\n').filter(l=>!l.startsWith('#'))){const [p,prompt,...a]=line.split('|');assert.equal(a.length,8);const n=+p,i=all.filter(x=>x.phase===n).length;const qualities=[[1,2,1,2],[2,1,2,0],[1,2,0,2],[2,1,1,2]][i%4];const traits=['compaixão','prudência','ambição',trait(a[6],n===1)];add(n,'exp',{id:'novo-'+p+'-'+i,prompt},traits.map((t,j)=>({label:a[j*2],text:a[j*2+1],trait:t,quality:qualities[j]})));}
let j=0;for(const [k,n] of Object.entries({prova:22,fenda:8,espectro:8,ancestral:6,oraculo:6})){for(const x of bank[k].filter(x=>x.id.startsWith('df-')&&!x.style).slice(0,n))addOld(4,k,x,fourth[4][j++]);}assert.equal(j,fourth[4].length);
for(let p=1;p<=4;p++)assert.equal(all.filter(x=>x.phase===p).length,50);assert.equal(all.length,200);
const payload=JSON.stringify(all);const prof=JSON.stringify(profiles);
const code='// Catálogo de cenas-base e contextos locais. Gerado por scripts/build-natureza.cjs.\nwindow.NaturezaDez=(()=>{const bases='+payload+',profiles='+prof+';function catalog(species){const p=profiles[species];if(!p)return [];return bases.map(b=>({...b,id:"nd-"+species+"-"+b.phase+"-"+b.ordinal,prompt:p[1+(b.ordinal-1)%5]+" · "+b.prompt}));}return {catalog,profiles};})();\n';fs.writeFileSync('natureza-catalogo.js',code);
const sql=`-- Catálogo editorial isolado; não altera crônicas nem sessões.
create table public.aeterna_narratives (
 id text primary key,
 species text not null check (species in ('${Object.keys(profiles).join("','")}')),
 phase smallint not null check (phase between 1 and 4),
 kind text not null check (kind in ('exp','prova','fenda','espectro','ancestral','oraculo')),
 ordinal smallint not null check (ordinal between 1 and 50),
 scene jsonb not null check (jsonb_typeof(scene->'choices')='array' and jsonb_array_length(scene->'choices')=4),
 unique(species,phase,ordinal)
);
alter table public.aeterna_narratives enable row level security;
revoke all on public.aeterna_narratives from public, anon, authenticated;
grant select on public.aeterna_narratives to authenticated;
create policy narrative_catalog_read on public.aeterna_narratives for select to authenticated using (true);
with bases as (select value b from jsonb_array_elements($catalog$${payload}$catalog$::jsonb)),
profiles as (select key species,value profile from jsonb_each($profiles$${prof}$profiles$::jsonb)),
expanded as (select species,(b->>'phase')::smallint phase,b->>'kind' kind,(b->>'ordinal')::smallint ordinal,
  'nd-'||species||'-'||(b->>'phase')||'-'||(b->>'ordinal') id,
  b, profile->>(1+(((b->>'ordinal')::integer-1)%5)) place from bases cross join profiles)
insert into public.aeterna_narratives(id,species,phase,kind,ordinal,scene)
select id,species,phase,kind,ordinal,b||jsonb_build_object('id',id,'prompt',place||' · '||(b->>'prompt')) from expanded;
`;
fs.writeFileSync('supabase/migrations/027_natureza_dos_dez.sql',sql);
console.log('200 cenas-base, 2000 registros, 8000 alternativas; bytes SQL',Buffer.byteLength(sql));
