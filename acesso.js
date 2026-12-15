const SUPABASE_URL = "https://mwiqrcnuctndvcrhbwtf.supabase.co";
const SUPABASE_ANON_KEY = "sb_publishable_taCd280z1CSas0LZju7axw_8CmuzJOl";
const client=window.supabase.createClient(SUPABASE_URL,SUPABASE_ANON_KEY,{auth:{storage:sessionStorage}});
const $=id=>document.getElementById(id);
const statusText=text=>{$('status').textContent=text};
let mode='email', account='',busy=false;

function showEmail(text){
  mode='email';
  $('unlock').reset();
  $('unlock').hidden=true;
  $('login').hidden=false;
  $('verify').hidden=true;
  $('token').value='';
  statusText(text);
}
function showPin(next,email){
  mode=next;
  account=email;
  const create=next==='create'||next==='reset';
  $('login').hidden=$('verify').hidden=true;
  $('unlock').reset();
  $('unlock').hidden=false;
  $('account').textContent=email;
  $('title').textContent=create?(next==='create'?'Crie seu PIN':'Crie um novo PIN'):'Sua existência aguarda por você.';
  $('repeat').hidden=!create;
  $('forgot').hidden=create;
  $('confirmation').required=create;
  $('pin').autocomplete=create?'new-password':'current-password';
  $('enter').textContent=create?'Salvar PIN e entrar':'Entrar em Aeterna';
  statusText(next==='reset'?'Ao salvar, os outros dispositivos precisarão confirmar o e-mail novamente.':'');
}
async function api(op,pin){
  const headers={'Content-Type':'application/json'};
  if(!['device','check'].includes(op)){
    const {data:{session}}=await client.auth.getSession();
    if(!session)return {mode:'email'};
    headers.Authorization='Bearer '+session.access_token;
  }
  const response=await fetch('/api/pin',{method:'POST',headers,body:JSON.stringify({op,pin})});
  if(!response.ok)throw new Error();
  return response.json();
}
async function attempt(action){
  if(busy)return;
  busy=true;
  $('retry').hidden=true;
  document.querySelectorAll('button').forEach(b=>b.disabled=true);
  try{await action()}
  catch{
    statusText('Não foi possível concluir o acesso. Tente novamente.');
    $('retry').hidden=false;
  }finally{
    busy=false;
    document.querySelectorAll('button').forEach(b=>b.disabled=false);
  }
}
async function route(verified=false){
  const {data:{session}}=await client.auth.getSession();
  if(session){
    const info=await api('status');
    if(info.mode==='ready')return location.replace('./');
    if(['create','confirm'].includes(info.mode))return showPin(info.mode,info.email);
    if(verified)return showEmail('A confirmação expirou. Solicite outro e-mail.');
  }
  const device=await api('device');
  if(device.mode==='pin')return showPin('check',device.email);
  showEmail('Confirme seu e-mail para acessar a sua existência.');
}
async function send(email,recover=false){
  statusText('Enviando acesso…');
  const {error}=await client.auth.signInWithOtp({email,options:{
    shouldCreateUser:!recover,emailRedirectTo:location.origin+'/acesso.html'
  }});
  if(error)return statusText('Não foi possível enviar o e-mail. Aguarde e tente novamente.');
  $('email').value=email;
  $('verify').hidden=false;
  statusText('Abra o link ou informe o código enviado para seu e-mail.');
}
$('login').onsubmit=e=>{
  e.preventDefault();
  return attempt(()=>send($('email').value.trim()));
};
$('verify').onsubmit=e=>{
  e.preventDefault();
  return attempt(async()=>{
    const {error}=await client.auth.verifyOtp({email:$('email').value.trim(),token:$('token').value.trim(),type:'email'});
    $('token').value='';
    if(error)return statusText('Código inválido ou expirado.');
    await route(true);
  });
};
$('unlock').onsubmit=e=>{
  e.preventDefault();
  return attempt(async()=>{
    const pin=$('pin').value;
    if(!/^[0-9]{6}$/.test(pin))return statusText('Informe seis dígitos.');
    if($('confirmation').required&&$('confirmation').value!==pin)return statusText('Os PINs não coincidem.');
    $('unlock').reset();
    statusText('Verificando…');
    const result=await api(mode,pin);
    if(result.mode==='wrong')return statusText('PIN incorreto. Tente novamente.');
    if(result.mode==='blocked')return statusText('Cinco tentativas incorretas. Aguarde 15 minutos ou redefina seu PIN por e-mail.');
    if(result.mode!=='ready')return showEmail('Confirme seu e-mail novamente.');
    if(result.session){
      const {error}=await client.auth.setSession(result.session);
      if(error)throw error;
    }
    location.replace('./');
  });
};
$('forgot').onclick=()=>attempt(async()=>{
  if(mode==='confirm')return showPin('reset',account);
  showEmail('');
  await send(account,true);
});
$('switch').onclick=()=>{showEmail('Informe o e-mail da outra conta.');$('email').value=''};
$('retry').onclick=()=>attempt(()=>route());
const callbackError=[location.hash.slice(1),location.search].some(x=>new URLSearchParams(x).has('error'));
if(callbackError)showEmail('O link expirou. Solicite um novo acesso.');
else attempt(()=>route());
