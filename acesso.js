const SUPABASE_URL = "https://mwiqrcnuctndvcrhbwtf.supabase.co";
const SUPABASE_ANON_KEY = "sb_publishable_taCd280z1CSas0LZju7axw_8CmuzJOl";
const client=window.supabase.createClient(SUPABASE_URL,SUPABASE_ANON_KEY);
const $=id=>document.getElementById(id);
async function status(){const {data,error}=await client.auth.getUser();if(data?.user&&!error)$("status").textContent="Identidade autenticada. Vinculação da crônica pendente.";}
$("login").onsubmit=async e=>{e.preventDefault();const btn=e.currentTarget.querySelector("button");btn.disabled=true;$("status").textContent="Enviando acesso. Aguarde...";try{const {error}=await client.auth.signInWithOtp({email:$("email").value.trim(),options:{emailRedirectTo:location.origin+"/acesso.html"}});$("status").textContent=error?"Não foi possível enviar o acesso: "+error.message:"E-mail enviado! Confira sua caixa de entrada e siga as instruções recebidas.";}catch(err){$("status").textContent="Falha de conexão. Tente novamente.";}finally{btn.disabled=false;}};
$("verify").onsubmit=async e=>{e.preventDefault();$("status").textContent="Verificando código...";try{const {error}=await client.auth.verifyOtp({email:$("email").value.trim(),token:$("token").value.trim(),type:"email"});if(error)$("status").textContent=error.message;else await status();}catch(err){$("status").textContent="Falha de conexão.";}};
status();