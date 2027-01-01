import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const source=fs.readFileSync('rare-trials.js','utf8'),sql=fs.readFileSync('supabase/migrations/062_missoes_raras.sql','utf8'),html=fs.readFileSync('index.html','utf8');
test('six proofs integrated; old written-only completion removed',()=>{
 new vm.Script(source);
 assert.match(source,/durations=\[30,60,60,75,90,120\]/);
 assert.match(html,/rare-trials\.js\?v=68/);
 assert.ok(!html.includes('function completeRareMission('));
 assert.ok(!html.includes('rare_input_'));
});
test('official result is recorded only after server proof and choice',()=>{
 const claim=source.slice(source.indexOf(' async function claim()'));
 assert.ok(claim.indexOf("rpc({op:'claim'")<claim.indexOf('state.completedRare.push'));
 assert.match(sql,/a\.narrative_choice is not null/);
 assert.match(sql,/create trigger rare_proof before insert or update/);
 assert.match(sql,/primary key\(owner_id,code,mission\)/);
 assert.match(sql,/revoke all on function public\.rare_trial\(jsonb\) from public,anon/);
 assert.match(sql,/activated_at timestamptz/);
});
test('public RPC uses invoker and elevated function is isolated',()=>{
 const migration=fs.readFileSync('supabase/migrations/063_rare_api_isolation.sql','utf8');
 assert.match(migration,/alter function public\.rare_trial\(jsonb\) set schema aeterna_rare_api/);
 assert.match(migration,/language sql security invoker/);
 assert.match(migration,/grant usage on schema aeterna_rare_api to authenticated/);
});

test('068: alerta não libera missão sem estado oficial e janela de recuperação preserva tentativas',()=>{
 const migration=fs.readFileSync('supabase/migrations/068_convocacoes_habitat.sql','utf8');
 assert.match(source,/renderBanner/);assert.match(source,/m.status==='available'/);assert.match(source,/listError/);
 assert.match(migration,/recovery_started_at/);assert.match(migration,/"home":\[0,1440,4320,10080\]/);assert.match(migration,/available_until/);
 assert.ok(!/delete from aeterna_private.rare_attempts/i.test(migration));
});
