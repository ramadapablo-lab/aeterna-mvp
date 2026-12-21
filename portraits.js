// Catálogo oficial das 10 criaturas inéditas de Aeterna (80 retratos: 10 povos × 2 versões × 4 fases)
const AETERNA_CREATURES = [
  { id: "alvor", name: "Alvor", title: "Raposa-Prisma Celestial", color: "Prata Opalino" },
  { id: "nyxel", name: "Nyxel", title: "Coruja-Grifo Cósmica", color: "Índigo Estelar" },
  { id: "ametis", name: "Ametis", title: "Dragão de Cristal", color: "Púrpura Ametista" },
  { id: "solis", name: "Solis", title: "Leão-Grifo Solar", color: "Amarelo-Ouro" },
  { id: "zefiro", name: "Zéfiro", title: "Viajante das Nuvens", color: "Azul-Celeste" },
  { id: "florael", name: "Florael", title: "Cervo da Floresta Celeste", color: "Verde-Esmeralda" },
  { id: "coralim", name: "Coralim", title: "Salamandra das Chamas Serenas", color: "Laranja-Coral" },
  { id: "rosalia", name: "Rosália", title: "Espírito das Auroras", color: "Rosa-Magenta" },
  { id: "aquaris", name: "Aquaris", title: "Guardião das Marés Claras", color: "Turquesa" },
  { id: "rubion", name: "Rubion", title: "Guardião de Rubi Lapidado", color: "Vermelho-Rubi" }
];

const VALID_CREATURE_IDS = new Set(AETERNA_CREATURES.map((c) => c.id));

/**
 * Converte a fase atual do jogo no prefixo exato da imagem:
 * - Infância -> "inf"
 * - Juventude -> "juv"
 * - Maioridade -> "mai"
 * - Limiar / Arrebatamento / Eterno -> "arr"
 */
function getPhasePrefixCode(phaseTier) {
  if (phaseTier <= 1) return "inf";
  if (phaseTier === 2) return "juv";
  if (phaseTier === 3) return "mai";
  return "arr";
}

/**
 * Retorna o caminho da imagem da criatura conforme o ser escolhido e a fase etária.
 */
function getCreaturePortraitPath({ creatureId, phaseTier = 1, baseDir = ".", portraitVariant = null }) {
  const cleanId = String(creatureId || "alvor")
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .trim();

  const finalId = VALID_CREATURE_IDS.has(cleanId) ? cleanId : "alvor";
  const cleanDir = String(baseDir || ".").replace(/\/+$/, "");

  const variant = portraitVariant === "m" || portraitVariant === "f" ? portraitVariant : finalId === "rosalia" ? "f" : "m";
  const tier = Math.min(4, Math.max(1, Math.floor(Number(phaseTier) || 1)));
  return `${cleanDir}/assets/avatares/${finalId}_${variant}_nivel_0${tier}.webp?v=${finalId==="alvor"&&variant==="f"&&tier===2?12:11}`;
}

window.AETERNA_CREATURES = AETERNA_CREATURES;
window.getCreaturePortraitPath = getCreaturePortraitPath;

