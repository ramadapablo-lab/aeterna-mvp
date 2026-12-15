import {createHash,createHmac,randomBytes,scrypt} from 'node:crypto';
import {promisify} from 'node:util';

const derive=promisify(scrypt);
const random=()=>randomBytes(32).toString('hex');
const digest=value=>createHash('sha256').update(value).digest('hex');
const cookieName='__Host-aeterna-device';

export default async function handler(req,res){
  res.setHeader('Cache-Control','private, no-store');
  const reply=(mode,status=200,extra={})=>res.status(status).json({mode,...extra});
  const health=req.method==='GET'&&req.query?.health==='1';
  if(!health&&req.method!=='POST')return reply('invalid',405);
  if(!health&&(!/^application\/json(?:;|$)/i.test(req.headers['content-type']||'') ||
    req.headers.origin!=='https://'+req.headers.host))return reply('invalid',403);
  const {SUPABASE_URL:url,SUPABASE_SERVICE_ROLE_KEY:secret,SUPABASE_ANON_KEY:anon,PIN_PEPPER:pepper}=process.env;
  if(!url||!secret||!anon||!pepper||pepper.length<32)return reply('unavailable',503);

  async function call(path,body,key=secret,bearer){
    const headers={apikey:key,'Content-Type':'application/json'};
    if(bearer)headers.Authorization=bearer;
    else if(key.startsWith('eyJ'))headers.Authorization='Bearer '+key;
    const response=await fetch(new URL(path,url),{
      method:body?'POST':'GET',headers,body:JSON.stringify(body),redirect:'error',cache:'no-store'
    });
    if(!response.ok)throw new Error(response.status===401?'unauthorized':'unavailable');
    return response.json();
  }
  const db=body=>call('/rest/v1/rpc/pin_access',body);
  // Só ler claims de um token já validado pelo Auth ou emitido diretamente por ele.
  const claims=token=>JSON.parse(Buffer.from(token.split('.')[1],'base64url').toString());
  async function proof(pin,uid){
    const input=createHmac('sha256',pepper).update(uid+':'+pin).digest();
    return (await derive(input,uid,32)).toString('hex');
  }
  try{
    if(health){
      const result=await db({op:'device',device:'health'});
      return result.mode==='email'?reply('online'):reply('unavailable',503);
    }
    const {op,pin}=req.body||{};
    if(!['device','status','create','reset','confirm','check'].includes(op))return reply('invalid',400);
    if(!['device','status'].includes(op)&&(typeof pin!=='string'||!/^\d{6}$/.test(pin)))return reply('invalid',400);
    if(op==='device'||op==='check'){
      const token=req.cookies?.[cookieName];
      if(!/^[a-f0-9]{64}$/.test(token||''))return reply('email');
      const device=digest(token);
      const known=await db({op:'device',device});
      if(known.mode!=='pin')return reply('email');
      if(op==='device')return reply('pin',200,{email:known.email});
      const nonce=random();
      const checked=await db({op,device,proof:await proof(pin,known.uid),nonce});
      if(checked.mode!=='issue')return reply(checked.mode);
      // Fluxo interno de uso único. Nenhum link, hash ou chave administrativa sai do servidor.
      const link=await call('/auth/v1/admin/generate_link',{type:'magiclink',email:checked.email});
      if(!link.hashed_token||link.id!==checked.uid)return reply('email');
      const session=await call('/auth/v1/verify',{type:'email',token_hash:link.hashed_token},anon);
      if(session.user?.id!==checked.uid)return reply('email');
      const result=await db({op:'finish',device,nonce,account:checked.uid,session_key:claims(session.access_token).session_id});
      if(result.mode!=='ready')return reply('email');
      return reply('ready',200,{session:{access_token:session.access_token,refresh_token:session.refresh_token}});
    }
    const auth=req.headers.authorization||'';
    if(!auth.startsWith('Bearer '))return reply('email');
    const user=await call('/auth/v1/user',undefined,anon,auth);
    const jwt=claims(auth.slice(7));
    if(!user.email_confirmed_at||!user.email||jwt.sub!==user.id||!jwt.session_id||
      !jwt.amr?.some(a=>a.method==='otp'))return reply('email');
    const token=random();
    const result=await db({op,account:user.id,session_key:jwt.session_id,device:digest(token),
      proof:op==='status'?null:await proof(pin,user.id)});
    if(result.mode==='ready'&&op!=='status'){
      res.setHeader('Set-Cookie',cookieName+'='+token+'; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=7776000');
    }
    return reply(result.mode,200,{email:result.email});
  }catch(error){
    return error.message==='unauthorized'?reply('email'):reply('unavailable',503);
  }
}
