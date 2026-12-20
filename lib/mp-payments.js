export const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const paymentId=/^\d{1,40}$/;
export async function rpc(name,args,{url,key}){
 const r=await fetch(url+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify(args),signal:AbortSignal.timeout(8000)});
 if(!r.ok)throw Error('DB '+name+' '+r.status);
 return await r.json();
}
export async function confirmPayment(id,config,expectedOrder){
 if(!paymentId.test(String(id)))throw Error('Invalid payment ID');
 const result=await fetch('https://api.mercadopago.com/v1/payments/'+encodeURIComponent(id),{headers:{Authorization:'Bearer '+config.mp},signal:AbortSignal.timeout(8000)});
 if(!result.ok)throw Error('MP payment '+result.status);
 const p=await result.json(),ref=String(p.external_reference||'');
 if(!ref.startsWith('aureos:')||!uuid.test(ref.slice(7)))return {status:'ignored'};
 const order=ref.slice(7);
 if(expectedOrder&&order!==expectedOrder)return {status:'ignored'};
 if(String(p.id)!==String(id)||p.live_mode!==true||typeof p.transaction_amount!=='number'||!Number.isFinite(p.transaction_amount)||Math.abs(p.transaction_amount*100-Math.round(p.transaction_amount*100))>0.0001)return {status:'invalid'};
 const cents=Math.round(p.transaction_amount*100);
 if(!Number.isSafeInteger(cents)||cents<0||cents>2147483647)return {status:'invalid'};
 const response=await rpc('mp_aureos_confirm',{order_in:order,payment_in:String(id),status_in:Number(p.transaction_amount_refunded||0)>0?'refunded':p.status,cents_in:cents,currency_in:p.currency_id},config);
 if(['review','unknown_order','payment_conflict'].includes(response.status))console.warn('mp payment requires review',response.status);
 return response;
}
export async function reconcileOrder(order,config){
 if(!uuid.test(order))throw Error('Invalid order');
 const query=new URLSearchParams({external_reference:'aureos:'+order,sort:'date_created',criteria:'desc',limit:'20'});
 const result=await fetch('https://api.mercadopago.com/v1/payments/search?'+query,{headers:{Authorization:'Bearer '+config.mp},signal:AbortSignal.timeout(8000)});
 if(!result.ok)throw Error('MP search '+result.status);
 const data=await result.json();
 if(!Array.isArray(data.results))throw Error('Invalid MP search response');
 // Search is a discovery mechanism only: the individual authenticated payment API remains authoritative.
 const matches=data.results.filter(p=>p.external_reference==='aureos:'+order&&paymentId.test(String(p.id))&&['approved','refunded','charged_back','in_mediation'].includes(p.status));
 let confirmed=0;
 for(const p of matches.slice(0,5)){const x=await confirmPayment(String(p.id),config,order);if(x.status==='credited'&&!x.duplicate)confirmed++;}
 return confirmed;
}
