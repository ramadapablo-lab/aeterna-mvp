const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ORIGIN='https://aeterna-mvp.vercel.app';
export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 if(!['POST','GET'].includes(req.method))return res.status(405).json({error:'Método não permitido.'});
 const {MP_ACCESS_TOKEN:mp,MP_WEBHOOK_SECRET:secret,SUPABASE_URL:url,SUPABASE_SERVICE_ROLE_KEY:key,SUPABASE_ANON_KEY:anon,MP_AUREOS_ENABLED:enabled,MP_AUREOS_PUBLIC:publicEnabled,MP_AUREOS_TEST_OWNER:testOwner,MP_AUREOS_TEST_OWNER_SECOND:secondOwner,MP_AUREOS_TEST_OWNER_THIRD:thirdOwner}=process.env;
 if(!mp||!secret||!url||!key||!anon)return res.status(503).json({error:'Loja temporariamente indisponível.'});
 const bearer=req.headers.authorization;
 if(typeof bearer!=='string'||!/^Bearer [^ ]+$/.test(bearer))return res.status(401).json({error:'Entre na sua conta.'});
 try{
  const u=await fetch(url+'/auth/v1/user',{headers:{apikey:anon,Authorization:bearer}});
  if(!u.ok)return res.status(401).json({error:'Sessão inválida. Entre novamente.'});
  const user=await u.json();
  if(!uuid.test(user.id))return res.status(401).json({error:'Conta inválida.'});
  const rpc=async(name,body)=>fetch(url+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify(body)});
  const available=enabled==='true'&&(publicEnabled==='true'||[testOwner,secondOwner,thirdOwner].some(id=>uuid.test(id||'')&&id.toLowerCase()===user.id.toLowerCase()));
  if(req.method==='GET'){
   const order=req.query?.order;
   if(!order)return res.status(200).json({available});
   if(typeof order!=='string'||!uuid.test(order))return res.status(400).json({error:'Pedido inválido.'});
   const result=await rpc('mp_aureos_status',{owner_in:user.id,order_in:order});
   if(!result.ok)return res.status(503).json({error:'Consulta indisponível.'});
   const data=await result.json();
   return data?res.status(200).json(data):res.status(404).json({error:'Pedido não encontrado.'});
  }
  if(!available)return res.status(503).json({error:'Loja temporariamente indisponível.'});
  const pack=String(req.body?.pack||'');
  if(!['250','500','1050','1575','2750','5750'].includes(pack))return res.status(400).json({error:'Pacote inválido.'});
  const result=await rpc('mp_aureos_create',{owner_in:user.id,pack_in:pack});
  if(!result.ok)return res.status(409).json({error:'Não foi possível iniciar o pedido. Confira sua crônica e tente novamente mais tarde.'});
  const order=await result.json();
  if(!uuid.test(order.id)||!Number.isInteger(order.gold)||!Number.isInteger(order.cents))throw Error('Pedido inválido');
  const giftNames={small:'Escudo Comum (6 h)',large:'Escudo Raro (12 h)',attack_2:'Crista de Impacto Incomum',attack_3:'Crista de Impacto Raro'};
  const bonus=Array.isArray(order.gifts)?order.gifts.map(id=>giftNames[id]).filter(Boolean):[];
  const back=ORIGIN+'/?mp_order='+order.id;
  const pay=await fetch('https://api.mercadopago.com/checkout/preferences',{method:'POST',headers:{Authorization:'Bearer '+mp,'Content-Type':'application/json'},body:JSON.stringify({items:[{id:pack,title:'Crônicas de Aeterna — '+order.gold+' Áureos'+(bonus.length?' + '+bonus.join(' + '):''),quantity:1,currency_id:'BRL',unit_price:order.cents/100}],external_reference:'aureos:'+order.id,notification_url:ORIGIN+'/api/mp/webhook?source_news=webhooks',back_urls:{success:back,pending:back,failure:back},auto_return:'approved',expires:true,expiration_date_from:new Date().toISOString(),expiration_date_to:new Date(Date.now()+30*60*1000).toISOString()})});
  if(!pay.ok)return res.status(502).json({error:'Mercado Pago indisponível. Tente mais tarde.'});
  const data=await pay.json(), dest=new URL(data.init_point);
  if(dest.protocol!=='https:'||!['www.mercadopago.com.br','www.mercadopago.com','mercadopago.com.br','mercadopago.com'].includes(dest.hostname))throw Error('Destino inválido');
  return res.status(200).json({order:order.id,init_point:dest.href});
 }catch(e){console.error('mp checkout failed',e?.name);return res.status(502).json({error:'Não foi possível consultar o pagamento.'});}
}

