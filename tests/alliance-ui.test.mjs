import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {test} from 'node:test';
test('Aliança: leitura, envio seguro e Realtime somente na aba visível',async()=>{
 const nodes=new Map(),handlers={};
 class Node{
   constructor(tag){this.tagName=tag;this.children=[];this.style={};this.dataset={};this.textContent='';this.value='';this.scrollHeight=0;this.scrollTop=0;this.clientHeight=0;this.classList={contains:()=>this.active};}
   append(...children){this.children.push(...children);}
   replaceChildren(...children){this.children=children;}
   setAttribute(){}
   set id(value){this._id=value;nodes.set(value,this);}
   get id(){return this._id;}
 }
 for(const id of ['tab-alianca','tab-perfis','allianceHeaderBadge','allianceContainer','allianceOpsGrid','conflicts']){const n=new Node('div');n.id=id;}
 nodes.get('tab-alianca').active=true;
 const doc={hidden:false,getElementById:id=>nodes.get(id)||null,createElement:tag=>new Node(tag),
  addEventListener:(name,cb)=>{handlers[name]=cb;},documentElement:{classList:{toggle(){}}},querySelectorAll:()=>[]};
 let added=0,removed=0,listener,requests=[];
 const group={id:'group123',name:'Bravos',leader:'A',members:[{code:'A',name:'Bravos'},{code:'B',name:'Aliado'}],pending:[],messages:[]};
 const sbClient={rpc:async(name,args)=>{
   requests.push([name,args]);
   if(name==='world_profiles')return {data:[]};if(name==='conflict_book')return {data:{offers:['B'],invites:['B'],alliance_name:'Bravos'}};
   if(name==='named_alliance_room'){
     if(args.req.op==='send')group.messages.push({id:1,sender:'Bravos',body:args.req.body,created_at:'2026-12-19T12:00:00Z'});
     return {data:structuredClone({eligible:true,me:'A',group,invites:[]})};
   }
   throw Error(name);
 },channel:()=>{added++;return {on(event,filter,fn){assert.equal(filter.table,'named_alliance_chat');assert.equal(filter.filter,'alliance_id=eq.group123');listener=fn;return this;},subscribe(){return this;}};},removeChannel:()=>{removed++;}};
 const ctx={document:doc,sbClient,state:{initialized:true,chronicleCode:'A',realDay:7},ascReady:true,isAdminRoute:()=>false,
   Mundo:{day:()=>7,rules:{journey:60}},cloudChronicles:[],Vigilia:{stop:()=>false},setInterval:()=>0,showToast:m=>{throw Error(m);},
   confirm:()=>true,console,Pesquisa:{nodes(){}}};
 runInNewContext(readFileSync('mundo-ui.js','utf8')+'\nthis.ui=MundoUI;',ctx);
 const settle=()=>new Promise(resolve=>setImmediate(resolve));
 ctx.ui.tab('alianca');await settle();await settle();
 assert.equal(added,1);assert.equal(nodes.get('allianceHeaderBadge').textContent,'Aliança: Bravos');
 const input=nodes.get('allianceChatText');assert.ok(input);assert.equal(input.maxLength,300);
 const find=(n,p)=>p(n)?n:n.children.filter(x=>x instanceof Node).map(x=>find(x,p)).find(Boolean);
 const form=find(nodes.get('allianceOpsGrid'),n=>n.tagName==='form'&&n.children.includes(input));
 input.value='<img src=x onerror=alert(1)>';input.oninput();form.onsubmit({preventDefault(){}});await settle();
 assert.equal(requests.filter(([n,a])=>n==='named_alliance_room'&&a.req.op==='send').length,1);
 const chat=nodes.get('allianceChatMessages');
 assert.ok(find(chat,n=>n.tagName==='p'&&n.textContent==='<img src=x onerror=alert(1)>'));
 listener({new:{alliance_id:'group123',id:2,sender_name:'Aliado',body:'Olá',created_at:'2026-12-19T12:01:00Z'}});
 assert.ok(find(chat,n=>n.tagName==='p'&&n.textContent==='Olá'));
 nodes.get('tab-alianca').active=false;ctx.ui.tab('missoes');
 assert.equal(removed,1);assert.equal(nodes.get('allianceOpsGrid').children.length,0);
});
