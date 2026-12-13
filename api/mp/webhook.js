const SUPABASE_URL = process.env.SUPABASE_URL || "https://mwiqrcnuctndvcrhbwtf.supabase.co";
const SUPABASE_SERVICE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_KEY;

const CHEST_ITEMS_META = {
  shield_1d: {
    type: "shield_1d",
    name: "Escudo de 1 Dia (Loja Oficial)",
    effectDesc: "Protege seus Passos contra saques por 24 horas ao aplicar.",
    hours: 24
  },
  shield_3d: {
    type: "shield_3d",
    name: "Escudo de 3 Dias (Loja Oficial)",
    effectDesc: "Protege seus Passos contra saques por 72 horas ao aplicar.",
    hours: 72
  },
  potion_45d: {
    type: "potion_45d",
    name: "Poção de Crescimento (+45 dias no jogo)",
    effectDesc: "Avança +3 dias de jornada (+45 dias no jogo). Libera do Dia 5 ao 55."
  },
  rapture_reset: {
    type: "rapture_reset",
    name: "Zerar Cronômetro / Remarcar Missão",
    effectDesc: "Destrava o horário da prova no Arrebatamento (1x por dia)."
  }
};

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
  let parsed = null;
  try {
    parsed = text ? JSON.parse(text) : null;
  } catch (_) {
    parsed = text;
  }
  return { ok: res.ok, status: res.status, data: parsed };
}

export default async function handler(req, res) {
  if (req.method === "GET") {
    return res.status(200).json({ status: "Webhook Mercado Pago Aeterna ativo (Modo Baú)" });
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
    const payResp = await fetch(`https://api.mercadopago.com/v1/payments/${encodeURIComponent(String(paymentId))}`, {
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
    const meta = CHEST_ITEMS_META[itemId];
    if (!chronicleCode || !meta) {
      return res.status(200).json({ ignored: true, reason: "external_reference ou item inválido" });
    }

    // 2. Evita processar o mesmo pagamento duas vezes
    const existing = await sbFetch(`mp_payments?payment_id=eq.${encodeURIComponent(String(payment.id))}`);
    if (existing.ok && Array.isArray(existing.data) && existing.data.length > 0) {
      return res.status(200).json({ already_applied: true });
    }

    // 3. Busca a crônica no Supabase
    const chrResp = await sbFetch(`chronicles?chronicle_code=eq.${encodeURIComponent(chronicleCode)}`);
    const chronicle = chrResp.ok && Array.isArray(chrResp.data) ? chrResp.data[0] : null;
    if (!chronicle) {
      return res.status(404).json({ error: "Crônica não encontrada" });
    }

    const snap = chronicle.dados_json || chronicle.state_json || {};
    const currentChest = Array.isArray(snap.chestItems) ? [...snap.chestItems] : [];

    // 4. Adiciona o item comprado ao Baú com os campos exatos que o index.html exibe
    const uniqueEntryId = `mp_${payment.id}`;
    if (!currentChest.some((it) => it && it.id === uniqueEntryId)) {
      currentChest.push({
        id: uniqueEntryId,
        type: meta.type,
        name: meta.name,
        title: meta.name,
        effectDesc: meta.effectDesc,
        desc: meta.effectDesc,
        origin: "Loja Oficial (Mercado Pago)",
        source: "Loja Oficial (Mercado Pago)",
        hours: meta.hours || 0,
        purchasedAt: new Date().toISOString()
      });
    }

    const updatedSnap = {
      ...snap,
      chestItems: currentChest
    };

    // 5. Atualiza a crônica no Supabase e grava o recibo do pagamento
    const patchResp = await sbFetch(`chronicles?chronicle_code=eq.${encodeURIComponent(chronicleCode)}`, {
      method: "PATCH",
      body: JSON.stringify({
        dados_json: updatedSnap
      })
    });

    if (!patchResp.ok) {
      return res.status(500).json({ error: "Falha ao atualizar Baú no Supabase", details: patchResp.data });
    }

    await sbFetch("mp_payments", {
      method: "POST",
      headers: { Prefer: "resolution=merge-duplicates" },
      body: JSON.stringify({
        payment_id: String(payment.id),
        chronicle_code: chronicleCode,
        item_id: itemId,
        amount: Number(payment.transaction_amount || 0),
        status: payment.status
      })
    });

    return res.status(200).json({ ok: true, delivered_to_chest: itemId, chronicleCode });
  } catch (err) {
    return res.status(500).json({ error: err.message || "Erro no webhook" });
  }
}
