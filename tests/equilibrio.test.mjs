import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {PGlite} from '@electric-sql/pglite';
import vm from 'node:vm';
const read=p=>readFileSync(p,'utf8');
const migration=read('supabase/migrations/057_equilibrio.sql');
function definition(sql,name){
 const start=sql.search(new RegExp('CREATE OR REPLACE FUNCTION wealth\\.'+name+'\\(','i'));
 assert.ok(start>=0,name);const tail=sql.slice(start);
 const end=tail.indexOf('$function$;',tail.indexOf('$function$')+10);
 assert.ok(end>=0,name);return tail.slice(0,end+'$function$;'.length);
}
test('Fórmula 100+30 para duelo e saque, reforços e contrapesos',async t=>{
 const db=new PGlite();t.after(()=>db.close());await db.exec('create schema wealth;');
 for(const n of ['military_rules','production_times','military_team','military_result'])await db.exec(definition(migration,n));
 await db.exec(`create function wealth.military_counter_loss(target_team jsonb,opponent_team jsonb) returns bigint language sql immutable as $$select coalesce(sum(least(value::bigint,coalesce((opponent_team->'counters'->>key)::bigint,0))),0)::bigint from jsonb_each_text(target_team->'by_style')$$;`);
 const scalar=async(s,args=[])=>Object.values((await db.query('select '+s,args)).rows[0])[0];
 const a={version:'B2-1',code:'A',style:'Sombra',attack:600,defense:400,power:500,territorial:500,counters:{}},d={...a,code:'D',style:'Bastião',territorial:250};
 const fight=(m,aa=[a],dd=[d])=>scalar('wealth.military_result($1,$2::jsonb,$3::jsonb)',[m,JSON.stringify(aa),JSON.stringify(dd)]);
 let r=await fight('duel');assert.equal(r.attack_points,720);assert.equal(r.defense_points,580);
 r=await fight('raid');assert.equal(r.attack_points,720);assert.equal(r.defense_points,830);assert.equal(r.outcome,'defense');
 r=await fight('raid',[a,{...a,code:'C'}]);assert.equal(r.attack_points,828);
 r=await fight('duel',[a],[{...d,counters:{Sombra:100}}]);assert.equal(r.attack_points,620);
 const times=await scalar('wealth.production_times()');assert.deepEqual(times.equipment,[60,120,240,480,720,1440]);assert.deepEqual(times.depot,[0,60,240,600,1440,4320]);assert.deepEqual(times.craft,[10,20,40,60,120,240]);
 const cfg=await scalar('wealth.military_rules()');const scope={window:{}};vm.runInNewContext(read('manual-guerra.js'),scope);
 const sim=scope.window.ManualGuerra.calculate(cfg,{mode:'raid',attack:[a],defense:[d],territory:250,warehouse:4,stock:500,attackReduction:0,defenseReduction:0});
 assert.equal(sim.ap,720);assert.equal(sim.dp,830);assert.equal(sim.protectedQty,250);
});
test('Relatórios não retornam patrimônio do defensor e runas têm aba própria',()=>{
 assert.match(migration,/b\.result - 'loot_fraction' - 'warehouse_protection'/);
 assert.match(migration,/as loot,p\.side/);
 assert.doesNotMatch(read('militar.js'),/x\.eligible|x\.protected|x\.exposed|r\.loot_fraction/);
 assert.match(read('index.html'),/tab-runas/);assert.match(read('part1-expeditions.js'),/quatro runas não equipadas/);
});
