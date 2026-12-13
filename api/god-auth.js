export default async function handler(req, res) {
  if (req.method !== "POST") {
    return res.status(405).json({ ok: false, error: "Método não permitido." });
  }

  try {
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
