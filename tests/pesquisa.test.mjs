import {test} from 'node:test';
import assert from 'node:assert/strict';
import {JSDOM} from 'jsdom';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
test('Busca local antes da paginação, posição, acentos, limpeza e listas independentes',()=>{
 const {document}=new JSDOM('<div id="geral"></div><div id="aliados"><div data-player="João Sá">Aliado</div><div data-player="Joana">Aliada</div></div>').window;
 const P=runInNewContext(readFileSync('pesquisa.js','utf8')+';Pesquisa',{document});
 const list=Array.from({length:33},(_,i)=>({name:i===32?'João Sá':'Joana',rank:i+1}));
 let rows;
 function render(){rows=P.filter('geral',list,render).slice(0,15);}
 render();
 const search=document.querySelector('input');
 search.value='ÃO sa';search.oninput();
 assert.equal(rows[0].rank,33);
 const allies=document.querySelector('#aliados');
 P.nodes(allies);
 const other=document.querySelector('#buscar-aliados');
 other.value='joao sa';other.oninput();
 assert.equal(allies.lastChild.hidden,true);
 other.value='ninguem';other.oninput();
 assert.match(other.parentNode.textContent,/Nenhum jogador/);
 other.nextSibling.click();
 assert.equal(allies.lastChild.hidden,false);
 assert.equal(rows.length,1);
 search.nextSibling.click();
 assert.equal(rows.length,15);
 assert.equal(rows[0].rank,1);
});
