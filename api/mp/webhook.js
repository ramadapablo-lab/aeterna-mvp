import {createHmac,timingSafeEqual} from 'node:crypto';
import {confirmPayment,paymentId} from '../../lib/mp-payments.js';
export function validSignature(req,secret){
 const id=req.query?.['data.id'], rid=req.headers['x-request-id'], sig=req.headers['x-signature'];
 if(typeof id!=='string'||!paymentId.test(id)||typeof rid!=='string'||!rid||typeof sig!=='string')return false;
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
 const topic=req.query?.type||req.body?.type||req.query?.topic||req.body?.topic;
 if(topic!=='payment'&&!String(req.body?.action||'').startsWith('payment.')){console.info('mp webhook ignored category');return res.status(200).json({ignored:true});}
 if(!validSignature(req,secret)){console.warn('mp webhook signature invalid');return res.status(401).json({error:'Assinatura inválida.'});}
 try{
  const data=await confirmPayment(req.query['data.id'],{mp,url,key});
  if(data.status==='ignored')return res.status(200).json({ignored:true});
  if(data.status==='invalid')return res.status(422).json({error:'Pagamento inválido.'});
  console.info('mp webhook handled',data.status);
  return res.status(200).json({received:true,status:data.status});
 }catch(e){console.warn('mp webhook confirmation failed',e.message);return res.status(503).json({error:'Confirmação pendente.'});}
}
