import test from 'node:test';
import assert from 'node:assert/strict';
import {createHmac} from 'node:crypto';
import checkout from '../api/mp/create-preference.js';
import hook,{validSignature} from '../api/mp/webhook.js';
const order='00000000-0000-0000-0000-000000000001';
const user='00000000-0000-0000-0000-000000000002';
const originalFetch=globalThis.fetch;
const env={MP_ACCESS_TOKEN:'mock',MP_WEBHOOK_SECRET:'mocksecret',SUPABASE_URL:'https://mock.invalid',SUPABASE_SERVICE_ROLE_KEY:'mockservice',SUPABASE_ANON_KEY:'mockanon',MP_AUREOS_ENABLED:'true',MP_AUREOS_TEST_OWNER:user};
Object.assign(process.env,env);
const response=()=>({statusCode:0,body:null,setHeader(){},status(n){this.statusCode=n;return this;},json(v){this.body=v;return this;}});
const json=(data,status=200)=>new Response(JSON.stringify(data),{status});
const event=()=>{const req={method:'POST',query:{type:'payment','data.id':'123'},headers:{'x-request-id':'abc'}}; const ts='1700000000';req.headers['x-signature']='ts='+ts+',v1='+createHmac('sha256',env.MP_WEBHOOK_SECRET).update('id:123;request-id:abc;ts:'+ts+';').digest('hex');return req;};
test('checkout: autenticação e flag',async()=>{let r=response();await checkout({method:'POST',headers:{}},r);assert.equal(r.statusCode,401);process.env.MP_AUREOS_ENABLED='false';globalThis.fetch=async()=>json({id:user});try{r=response();await checkout({method:'POST',headers:{authorization:'Bearer mock'}},r);assert.equal(r.statusCode,503);}finally{globalThis.fetch=originalFetch;process.env.MP_AUREOS_ENABLED='true';}});
test('checkout: servidor define preço, pacote e referência, ignora identidade externa',async()=>{
 let calls=[];globalThis.fetch=async(url,init)=>{calls.push([url,init]);if(url.endsWith('/auth/v1/user'))return json({id:user});if(url.endsWith('/mp_aureos_create'))return json({id:order,gold:1050,cents:2000});return json({init_point:'https://www.mercadopago.com.br/checkout'});};
 try{const r=response();await checkout({method:'POST',headers:{authorization:'Bearer mock'},body:{pack:'1050',price:0,owner_id:order}},r);assert.equal(r.statusCode,200);assert.deepEqual(JSON.parse(calls[1][1].body),{owner_in:user,pack_in:'1050'});const p=JSON.parse(calls[2][1].body);assert.equal(p.items[0].unit_price,20);assert.equal(p.external_reference,'aureos:'+order);assert.equal(p.notification_url,'https://aeterna-mvp.vercel.app/api/mp/webhook?source_news=webhooks');}finally{globalThis.fetch=originalFetch;}
});
test('webhook: rejeita assinatura adulterada',async()=>{const req=event();assert.equal(validSignature(req,env.MP_WEBHOOK_SECRET),true);req.query['data.id']='124';const r=response();await hook(req,r);assert.equal(r.statusCode,401);});
test('webhook: consulta API, não confia no POST; testa estorno e ausência de modo real',async()=>{
 let calls=[],payment={id:123,live_mode:true,external_reference:'aureos:'+order,transaction_amount:5,currency_id:'BRL',status:'approved'};
 globalThis.fetch=async(url,init)=>{calls.push([url,init]);return url.includes('/v1/payments/')?json(payment):json({status:'credited'});};
 try{let r=response();await hook(event(),r);assert.equal(r.statusCode,200);assert.deepEqual(JSON.parse(calls.at(-1)[1].body),{order_in:order,payment_in:'123',status_in:'approved',cents_in:500,currency_in:'BRL'});
 payment.transaction_amount_refunded=1;r=response();await hook(event(),r);assert.equal(JSON.parse(calls.at(-1)[1].body).status_in,'refunded');
 payment.live_mode=false;r=response();await hook(event(),r);assert.equal(r.statusCode,422);
 payment.live_mode=true;payment.external_reference='OLD|shield_1d';r=response();await hook(event(),r);assert.equal(r.body.ignored,true);
 }finally{globalThis.fetch=originalFetch;}
});
test('falha no banco é reenviável, sem confirmar entrega',async()=>{globalThis.fetch=async(url)=>url.includes('/v1/payments/')?json({id:123,live_mode:true,external_reference:'aureos:'+order,transaction_amount:5,currency_id:'BRL',status:'approved'}):json({},503);try{const r=response();await hook(event(),r);assert.equal(r.statusCode,503);}finally{globalThis.fetch=originalFetch;}});

test('homologação aceita apenas as três contas autorizadas',async()=>{
 const second='00000000-0000-0000-0000-000000000003';
 process.env.MP_AUREOS_TEST_OWNER_SECOND=second;
 const third='00000000-0000-0000-0000-000000000005';process.env.MP_AUREOS_TEST_OWNER_THIRD=third;
 try{
  for(const [id,allowed] of [[user,true],[second,true],[third,true],['00000000-0000-0000-0000-000000000004',false]]){
   globalThis.fetch=async()=>json({id});const r=response();
   await checkout({method:'GET',headers:{authorization:'Bearer mock'},query:{}},r);
   assert.equal(r.statusCode,200);assert.equal(r.body.available,allowed);
  }
 }finally{globalThis.fetch=originalFetch;delete process.env.MP_AUREOS_TEST_OWNER_SECOND;delete process.env.MP_AUREOS_TEST_OWNER_THIRD;}
});
import reconcile from '../api/mp/reconcile.js';
test('conciliação consulta pagamento real pela referência e só então credita',async()=>{
 let calls=[];
 globalThis.fetch=async(url,init)=>{
  calls.push([url,init]);
  if(url.endsWith('/auth/v1/user'))return json({id:user});
  if(url.endsWith('/mp_aureos_candidates'))return json([order]);
  if(url.includes('/payments/search?'))return json({results:[{id:321,status:'approved',external_reference:'aureos:'+order},{id:999,status:'approved',external_reference:'other'}]});
  if(url.endsWith('/payments/321'))return json({id:321,live_mode:true,external_reference:'aureos:'+order,status:'approved',transaction_amount:5,currency_id:'BRL'});
  if(url.endsWith('/mp_aureos_confirm'))return json({status:'credited',gold:250});
  if(url.endsWith('/mp_aureos_notifications'))return json({credits:[{id:order,gold:250}],pending:false});
  throw Error(url);
 };
 try{
  const r=response();await reconcile({method:'POST',headers:{authorization:'Bearer mock'},body:{order}},r);
  assert.equal(r.statusCode,200);assert.deepEqual(r.body.credits,[{id:order,gold:250}]);
  assert.equal(calls.filter(x=>x[0].endsWith('/payments/321')).length,1);assert.equal(calls.filter(x=>x[0].endsWith('/payments/999')).length,0);
  const r2=response();await reconcile({method:'GET',headers:{}},r2);assert.equal(r2.statusCode,401);
 }finally{globalThis.fetch=originalFetch;}
});
test('Loja pública: sexto pacote exato, conta autenticada e flag de pausa',async()=>{
 const stranger='00000000-0000-0000-0000-000000000007';process.env.MP_AUREOS_PUBLIC='true';
 let calls=[];globalThis.fetch=async(url,init)=>{calls.push([url,init]);if(url.endsWith('/auth/v1/user'))return json({id:stranger});if(url.endsWith('/mp_aureos_create'))return json({id:order,gold:1575,cents:3000});return json({init_point:'https://www.mercadopago.com.br/checkout'});};
 try{
 const req={method:'POST',headers:{authorization:'Bearer mock'},body:{pack:'1575',price:1}};let r=response();await checkout(req,r);assert.equal(r.statusCode,200);assert.equal(JSON.parse(calls.at(-1)[1].body).items[0].unit_price,30);
 process.env.MP_AUREOS_ENABLED='false';r=response();await checkout(req,r);assert.equal(r.statusCode,503);
 }finally{globalThis.fetch=originalFetch;delete process.env.MP_AUREOS_PUBLIC;process.env.MP_AUREOS_ENABLED='true';}
});
