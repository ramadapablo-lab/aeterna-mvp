import {timingSafeEqual} from 'node:crypto';
import {uuid,rpc,reconcileOrder} from '../../lib/mp-payments.js';
function equalSecret(a,b){if(typeof a!=='string'||typeof b!=='string')return false;const x=Buffer.from(a),y=Buffer.from(b);return x.length===y.length&&timingSafeEqual(x,y);}
export default async function handler(req,res){
 res.setHeader('Cache-Control','no-store');
 if(!['GET','POST'].includes(req.method))return res.status(405).json({error:'Método não permitido.'});
 const {MP_ACCESS_TOKEN:mp,SUPABASE_URL:url,SUPABASE_SERVICE_ROLE_KEY:key,SUPABASE_ANON_KEY:anon,CRON_SECRET:cron}=process.env;
 if(!mp||!url||!key||!anon)return res.status(503).json({error:'Consulta indisponível.'});
 let owner=null,order=null;
 const bearer=req.headers.authorization;
 try{
  if(req.method==='GET'){
   if(!cron||!equalSecret(bearer,'Bearer '+cron))return res.status(401).json({error:'Não autorizado.'});
  }else{
   if(typeof bearer!=='string'||!/^Bearer [^ ]+$/.test(bearer))return res.status(401).json({error:'Entre na sua conta.'});
   const a=await fetch(url+'/auth/v1/user',{headers:{apikey:anon,Authorization:bearer},signal:AbortSignal.timeout(8000)});
   if(!a.ok)return res.status(401).json({error:'Sessão inválida.'});
   const user=await a.json();if(!uuid.test(user.id))return res.status(401).json({error:'Conta inválida.'});
   owner=user.id;order=req.body?.order||null;if(order&&!uuid.test(order))return res.status(400).json({error:'Pedido inválido.'});
  }
  const config={mp,url,key};
  const candidates=await rpc('mp_aureos_candidates',{owner_in:owner,order_in:order},config);
  if(!Array.isArray(candidates))throw Error('Invalid candidate list');
  let credited=0,errors=0;
  for(let i=0;i<candidates.length;i+=5){
   await Promise.all(candidates.slice(i,i+5).map(async id=>{try{credited+=await reconcileOrder(id,config);}catch(e){errors++;console.warn('mp reconciliation failed',e.message);}}));
  }
  if(owner){
   const notices=await rpc('mp_aureos_notifications',{owner_in:owner,order_in:order},config);
   return res.status(200).json({...notices,temporarilyUnavailable:errors>0});
  }
  console.info('mp scheduled reconciliation',{checked:candidates.length,credited,errors});
  return res.status(errors?503:200).json({checked:candidates.length,credited,errors});
 }catch(e){console.warn('mp reconciliation unavailable',e.message);return res.status(503).json({error:'Confirmação pendente.'});}
}
