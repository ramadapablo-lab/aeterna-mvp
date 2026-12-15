const CATALOG = {
  shield_1d: {
    title: "Crônicas de Aeterna — Escudo de 1 Dia",
    price: 2.90
  },
  shield_3d: {
    title: "Crônicas de Aeterna — Escudo de 3 Dias",
    price: 5.90
  },
  potion_45d: {
    title: "Crônicas de Aeterna — Poção de Crescimento (+45 dias)",
    price: 5.90
  },
  rapture_reset: {
    title: "Crônicas de Aeterna — Remarcar Horário (Arrebatamento)",
    price: 5.90
  }
};

export default function handler(req, res) {
  return res.status(410).json({error:"Compras desativadas."});
}

async function archivedCheckout(req, res) {
  if (req.method !== "POST") {
    return res.status(405).json({ error: "Método não permitido" });
  }

  const mpToken = process.env.MP_ACCESS_TOKEN;
  if (!mpToken) {
    return res.status(500).json({ error: "MP_ACCESS_TOKEN não configurado na Vercel." });
  }

  try {
    const body = req.body || {};
    const chronicleCode = String(body.chronicleCode || body.chronicle_code || "").trim();
    const itemId = String(body.itemId || body.item_id || "").trim();
    const item = CATALOG[itemId];

    if (!chronicleCode) {
      return res.status(400).json({ error: "Código da crônica ausente. Recarregue sua crônica antes de comprar." });
    }
    if (!item) {
      return res.status(400).json({ error: `Item inválido (${itemId || "vazio"}).` });
    }

    const host = req.headers["x-forwarded-host"] || req.headers.host;
    const proto = req.headers["x-forwarded-proto"] || "https";
    const baseUrl = `${proto}://${host}`;

    const preferencePayload = {
      items: [
        {
          id: itemId,
          title: item.title,
          quantity: 1,
          currency_id: "BRL",
          unit_price: item.price
        }
      ],
      external_reference: `${chronicleCode}|${itemId}`,
      notification_url: `${baseUrl}/api/mp/webhook`,
      back_urls: {
        success: `${baseUrl}/?mp_status=approved&item=${itemId}`,
        pending: `${baseUrl}/?mp_status=pending&item=${itemId}`,
        failure: `${baseUrl}/?mp_status=failure&item=${itemId}`
      },
      auto_return: "approved"
    };

    const mpResp = await fetch("https://api.mercadopago.com/checkout/preferences", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${mpToken}`
      },
      body: JSON.stringify(preferencePayload)
    });

    const mpData = await mpResp.json();
    if (!mpResp.ok) {
      return res.status(502).json({ error: "Erro ao criar checkout no Mercado Pago", details: mpData });
    }

    return res.status(200).json({
      init_point: mpData.init_point,
      sandbox_init_point: mpData.sandbox_init_point
    });
  } catch (err) {
    return res.status(500).json({ error: err.message || "Erro interno" });
  }
}
