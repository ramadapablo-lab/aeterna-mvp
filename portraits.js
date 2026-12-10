// Lista oficial dos 20 retratos da Infância já gerados (formato 1:1)
export const INFANCIA_PORTRAITS = new Set([
  // Arcanista
  "inf_arcanista_f_branca.jpg",
  "inf_arcanista_f_negra.jpg",
  "inf_arcanista_f_parda.jpg",
  "inf_arcanista_m_branca.jpg",
  "inf_arcanista_m_indigena.jpg",

  // Bastião
  "inf_bastiao_f_branca.jpg",
  "inf_bastiao_m_asiatica.jpg",
  "inf_bastiao_m_indigena.jpg",
  "inf_bastiao_m_negra.jpg",
  "inf_bastiao_m_parda.jpg",

  // Sentinela
  "inf_sentinela_f_asiatica.jpg",
  "inf_sentinela_f_negra.jpg",
  "inf_sentinela_f_parda.jpg",
  "inf_sentinela_m_branca.jpg",
  "inf_sentinela_m_negra.jpg",

  // Sombra
  "inf_sombra_f_asiatica.jpg",
  "inf_sombra_f_branca.jpg",
  "inf_sombra_f_indigena.jpg",
  "inf_sombra_m_branca.jpg",
  "inf_sombra_m_negra.jpg",
]);

/**
 * Monta o caminho do retrato na fase da Infância.
 * Se a combinação exata ainda não existir no conjunto atual,
 * busca o retrato mais próximo do mesmo estilo/sexo ou o padrão do estilo.
 */
export function getInfanciaPortraitPath({
  estilo,
  sexo,
  pele,
  baseDir = "assets/portraits",
}) {
  const e = String(estilo || "bastiao").toLowerCase().trim();
  const s = String(sexo || "m").toLowerCase().trim();
  const p = String(pele || "branca").toLowerCase().trim();

  const exato = `inf_${e}_${s}_${p}.jpg`;
  if (INFANCIA_PORTRAITS.has(exato)) {
    return `${baseDir}/${exato}`;
  }

  // Fallback 1: mesmo estilo e mesmo sexo
  for (const nome of INFANCIA_PORTRAITS) {
    if (nome.startsWith(`inf_${e}_${s}_`)) {
      return `${baseDir}/${nome}`;
    }
  }

  // Fallback 2: mesmo estilo (qualquer sexo disponível no lote)
  for (const nome of INFANCIA_PORTRAITS) {
    if (nome.startsWith(`inf_${e}_`)) {
      return `${baseDir}/${nome}`;
    }
  }

  // Fallback final seguro
  return `${baseDir}/inf_bastiao_m_negra.jpg`;
}
