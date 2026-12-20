import {createHmac,timingSafeEqual} from 'node:crypto';
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export function validSignature(req,secret){
 const id=req.query?.['data.id'], rid=req.headers['x-request-id'], sig=req.headers['x-signature'];
 if(typeof id!=='string'||!/^\d{1,40}$/.test(id)||typeof rid!=='string'||!rid||typeof sig!=='string')return false;
 const parts=Object.fromEntries(sig.split(',').map(x=>x.trim().split('=')));
 if(!/^\d+$/.test(parts.ts||'')||!/^([a-fA-F0-9]{64})$/.test(parts.v1||''))return false;
 const expected=createHmac('sha256',secret).update('id:'+id+';request-id:'+rid+';ts:'+parts.ts+';').digest();
 return timingSafeEqual(expected,Buffer.from(parts.v1,'hex'));
}
export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 if(req.method!=='POST')return res.status(405).json({error:'Método não permitido.'});
 const {MP_ACCESS_TOKEN:mp,MP_WEBHOOK_SECRET:secret,SUPABASE_URL:url,SUPABASE_SERVICE_ROLE_KEY:key}=process.env;
 if(!mp||!secret||!url||!key)return res.status(503).json({error:'Integração indisponível.'});
 const topic=req.query?.type||req.body?.type;
 if(topic!=='payment')return res.status(200).json({ignored:true});
 if(!validSignature(req,secret))return res.status(401).json({error:'Assinatura inválida.'});
 try{
  const id=req.query['data.id'];
  const result=await fetch('https://api.mercadopago.com/v1/payments/'+encodeURIComponent(id),{headers:{Authorization:'Bearer '+mp}});
  if(!result.ok)return res.status(503).json({error:'Consulta pendente.'});
  const p=await result.json(), ref=String(p.external_reference||'');
  if(!ref.startsWith('aureos:')||!uuid.test(ref.slice(7)))return res.status(200).json({ignored:true});
  if(String(p.id)!==id||p.live_mode!==true||typeof p.transaction_amount!=='number'||!Number.isFinite(p.transaction_amount)||Math.abs(p.transaction_amount*100-Math.round(p.transaction_amount*100))>0.0001)return res.status(422).json({error:'Pagamento inválido.'});
  const cents=Math.round(p.transaction_amount*100);
  if(!Number.isSafeInteger(cents)||cents<0||cents>2147483647)return res.status(422).json({error:'Valor inválido.'});
  const rpc=await fetch(url+'/rest/v1/rpc/mp_aureos_confirm',{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({order_in:ref.slice(7),payment_in:id,status_in:Number(p.transaction_amount_refunded||0)>0?'refunded':p.status,cents_in:cents,currency_in:p.currency_id})});
  if(!rpc.ok)return res.status(503).json({error:'Confirmação pendente.'});
  const data=await rpc.json();
  if(['review','unknown_order','payment_conflict'].includes(data.status))console.warn('mp payment requires review',id,data.status);
  return res.status(200).json({received:true,status:data.status});
 }catch(e){console.error('mp confirmation failed',e?.name);return res.status(503).json({error:'Confirmação pendente.'});}
}
