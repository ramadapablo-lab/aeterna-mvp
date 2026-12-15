const SUPABASE_URL = "https://mwiqrcnuctndvcrhbwtf.supabase.co";
const SUPABASE_ANON_KEY = "sb_publishable_taCd280z1CSas0LZju7axw_8CmuzJOl";
const client=window.supabase.createClient(SUPABASE_URL,SUPABASE_ANON_KEY);
const $=id=>document.getElementById(id);
const callbackParams=new URLSearchParams(location.hash.slice(1));
const queryParams=new URLSearchParams(location.search);
const callbackError=callbackParams.get("error")||queryParams.get("error");
function showLogin(message){$("login").hidden=false;$("verify").hidden=false;$("status").textContent=message;}
function enterGame(){ $("login").hidden=true;$("verify").hidden=true;$("status").textContent="Acesso confirmado. Preparando sua jornada...";location.replace(new URL("./",location.href).href);}
async function status(){
  $("login").hidden=true;$("verify").hidden=true;
  $("status").textContent="Verificando seu acesso...";
  if(callbackError){showLogin("Este link não pôde ser utilizado. Solicite um novo acesso por e-mail.");return;}
  try{const {data,error}=await client.auth.getUser();if(data?.user&&!error){enterGame();return;}showLogin("Informe seu e-mail para acessar Aeterna.");}
  catch(err){showLogin("Não foi possível verificar seu acesso. Tente novamente.");}
}
$("login").onsubmit=async e=>{e.preventDefault();const btn=e.currentTarget.querySelector("button");btn.disabled=true;$("status").textContent="Enviando acesso. Aguarde...";try{const {error}=await client.auth.signInWithOtp({email:$("email").value.trim(),options:{shouldCreateUser:true,emailRedirectTo:location.origin+"/acesso.html"}});$("status").textContent=error?"Não foi possível enviar o acesso: "+error.message:"E-mail enviado com sucesso! Confira sua caixa de entrada e clique no link recebido. Se não encontrar a mensagem, verifique as pastas Spam e Lixo Eletrônico.";}catch(err){$("status").textContent="Falha de conexão. Tente novamente.";}finally{btn.disabled=false;}};
$("verify").onsubmit=async e=>{e.preventDefault();$("status").textContent="Verificando código...";try{const {error}=await client.auth.verifyOtp({email:$("email").value.trim(),token:$("token").value.trim(),type:"email"});if(error)$("status").textContent=error.message;else enterGame();}catch(err){$("status").textContent="Falha de conexão.";}};
status();