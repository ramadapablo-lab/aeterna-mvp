const SUPABASE_URL = process.env.SUPABASE_URL || "https://mwiqrcnuctndvcrhbwtf.supabase.co";
const SUPABASE_SERVICE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_KEY;

async function sbFetch(path, options = {}) {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...options,
    headers: {
      apikey: SUPABASE_SERVICE_KEY,
      Authorization: `Bearer ${SUPABASE_SERVICE_KEY}`,
      "Content-Type": "application/json",
      Prefer: "return=representation",
      ...(options.headers || {})
    }
  });
  const text = await res.text();
  return { ok: res.ok, status: res.status, data: text ? JSON.parse(text) : null };
}

export default async function handler(req, res) {
  if (req.method === "GET") {
    return res.status(200).json({ status: "Webhook Mercado Pago Aeterna ativo" });
  }

  const mpToken = process.env.MP_ACCESS_TOKEN;
  if (!mpToken || !SUPABASE_SERVICE_KEY) {
    return res.status(500).json({ error: "Variáveis de ambiente ausentes na Vercel." });
  }

  try {
    const topic = req.query?.topic || req.query?.type || req.body?.type || req.body?.topic;
    const paymentId =
      req.query?.["data.id"] ||
      req.query?.id ||
      req.body?.data?.id ||
      (topic === "payment" ? req.body?.id : null);

    if (!paymentId || (topic && topic !== "payment")) {
      return res.status(200).json({ ignored: true });
    }

    // 1. Consulta o pagamento real direto na API do Mercado Pago
    const payResp = await fetch(`https://api.mercadopago.com/v1/payments/${paymentId}`, {
      headers: { Authorization: `Bearer ${mpToken}` }
    });
    if (!payResp.ok) {
      return res.status(200).json({ ignored: true, reason: "Pagamento não encontrado" });
    }

    const payment = await payResp.json();
    if (payment.status !== "approved") {
      return res.status(200).json({ status: payment.status });
    }

    const extRef = String(payment.external_reference || "");
    const [chronicleCode, itemId] = extRef.split("|");
    if (!chronicleCode || !itemId) {
      return res.status(200).json({ ignored: true, reason: "external_reference inválida" });
    }

    // 2. Evita processar o mesmo pagamento duas vezes
    const existing = await sbFetch(`mp_payments?payment_id=eq.${encodeURIComponent(String(payment.id))}`);
    if (existing.ok && Array.isArray(existing.data) && existing.data.length > 0 && existing.data[0].applied) {
      return res.status(200).json({ already_applied: true });
    }

    // 3. Busca a crônica no Supabase
    const chrResp = await sbFetch(`chronicles?chronicle_code=eq.${encodeURIComponent(chronicleCode)}`);
    const chronicle = chrResp.ok && Array.isArray(chrResp.data) ? chrResp.data[0] : null;
    if (!chronicle) {
      return res.status(404).json({ error: "Crônica não encontrada" });
    }

    const snap = chronicle.dados_json || chronicle.state_json || {};
    let realDay = Number(chronicle.real_day || snap.day || 1);
    let potionsTotal = Number(chronicle.potions_total || snap.potionsTotalUsed || 0);
    let potionsWeek = Number(snap.potionsThisWeek || 0);
    let shieldDays = Number(chronicle.shield_days || 0);
    let protectionUntil = Number(snap.protectionUntil || 0);
    let shieldType = snap.shieldType || null;
    let raptureTimeLocked = Boolean(snap.raptureTimeLocked);
    let raptureRemarquesToday = Number(snap.raptureRemarquesToday || 0);

    // 4. Aplica as regras exatas de cada item
    if (itemId === "shield_1d" && realDay <= 55) {
      shieldDays = 1;
      shieldType = "Escudo de 1 Dia";
      protectionUntil = Math.max(protectionUntil, Date.now()) + 24 * 3600 * 1000;
    } else if (itemId === "shield_3d" && realDay <= 55) {
      shieldDays = 3;
      shieldType = "Escudo de 3 Dias";
      protectionUntil = Math.max(protectionUntil, Date.now()) + 72 * 3600 * 1000;
    } else if (itemId === "potion_45d" && realDay >= 5 && realDay <= 55 && potionsWeek < 2) {
      realDay = Math.min(55, realDay + 3);
      potionsTotal += 1;
      potionsWeek += 1;
    } else if (itemId === "rapture_reset" && realDay > 55 && raptureRemarquesToday < 1) {
      raptureTimeLocked = false;
      raptureRemarquesToday += 1;
    }

    const updatedSnap = {
      ...snap,
      day: realDay,
      potionsTotalUsed: potionsTotal,
      potionsThisWeek: potionsWeek,
      protectionUntil,
      shieldType,
      raptureTimeLocked,
      raptureRemarquesToday
    };

    // 5. Atualiza a crônica no Supabase e grava o recibo do pagamento
    await sbFetch(`chronicles?chronicle_code=eq.${encodeURIComponent(chronicleCode)}`, {
      method: "PATCH",
      body: JSON.stringify({
        real_day: realDay,
        potions_total: potionsTotal,
        shield_days: shieldDays,
        state_json: updatedSnap,
        dados_json: updatedSnap
      })
    });

    await sbFetch("mp_payments", {
      method: "POST",
      headers: { Prefer: "resolution=merge-duplicates" },
      body: JSON.stringify({
        payment_id: String(payment.id),
        chronicle_code: chronicleCode,
        item_id: itemId,
        amount: Number(payment.transaction_amount || 0),
        status: payment.status,
        applied: true
      })
    });

    return res.status(200).json({ ok: true, applied: itemId, chronicleCode });
  } catch (err) {
    return res.status(500).json({ error: err.message || "Erro no webhook" });
  }
}
