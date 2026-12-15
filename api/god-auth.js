export default async function handler(req, res) {
  if (req.method !== "POST") {
    return res.status(405).json({ ok: false, error: "Método não permitido." });
  }

  try {
    const authorization = req.headers?.authorization;
    if (!authorization?.startsWith("Bearer ") || !process.env.SUPABASE_URL || !process.env.SUPABASE_ANON_KEY) {
      return res.status(401).json({ok:false});
    }
    const identity = await fetch(new URL("/auth/v1/user", process.env.SUPABASE_URL), {
      headers: {authorization, apikey:process.env.SUPABASE_ANON_KEY}, redirect:"error"
    });
    if (!identity.ok || (await identity.json()).app_metadata?.aeterna_admin !== true) {
      return res.status(403).json({ok:false});
    }
    const access=await fetch(new URL("/rest/v1/rpc/pin_ready",process.env.SUPABASE_URL),{
      method:"POST",headers:{authorization,apikey:process.env.SUPABASE_ANON_KEY,"Content-Type":"application/json"},
      body:"{}",redirect:"error"
    });
    if(!access.ok || await access.json()!==true)return res.status(403).json({ok:false});
    const body = typeof req.body === "string" ? JSON.parse(req.body || "{}") : (req.body || {});
    const password = String(body.password || "").trim();
    const expectedPassword = String(process.env.GOD_MODE_PASSWORD || "").trim();

    if (!expectedPassword) {
      return res.status(500).json({
        ok: false,
        error: "Variável GOD_MODE_PASSWORD não configurada na Vercel."
      });
    }

    if (!password || password !== expectedPassword) {
      return res.status(401).json({
        ok: false,
        error: "Senha inválida."
      });
    }

    return res.status(200).json({
      ok: true,
      authenticated: true
    });
  } catch (err) {
    return res.status(400).json({
      ok: false,
      error: "Requisição inválida."
    });
  }
}
