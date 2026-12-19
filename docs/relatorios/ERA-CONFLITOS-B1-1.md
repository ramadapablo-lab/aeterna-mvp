# Era dos Conflitos — B1.1 (motor de combate em pontos)
Base: laboratório A3.2 b3c5b8429d87f7c09ee9860086c067e648ac0288.
Estado: desenvolvimento isolado. Migração 037 não aplicada ao Supabase real. Guerra e pagamentos continuam desativados.

## Decisões de calibração (provisórias)
- Não havia atributos militares separados e persistidos. Força, Velocidade e Armadura naturais são piso de (500 + 20 por dia de jornada) / 6, limitado ao dia 60. Arcanista usa Magia no lugar de Força; só ele tem Magia. Sem somar o poder do ranking nem títulos de honra ao cálculo de combate.
- Ataque = 3×Força/Magia + 2×Velocidade + Armadura + pontos de estilo, equipamento, runas e herança. Defesa = Força/Magia + 2×Velocidade + 3×Armadura + pontos de estilo, equipamento, runas e herança.
- Bastião ganha 60 + 2 por dia em defesa; Sombra e Arcanista ganham a mesma quantidade em ataque; Sentinela tem adicional territorial aprovado de 40/100/200/400. Defesa natural do habitat: 100/250/500/1.000.
- Equipamento instalado: 10 pontos por unidade do valor de ataque/defesa; velocidade aumenta atributo em 5 pontos por unidade; foco soma ataque do Arcanista ou defesa dos demais. A velocidade já entra no cálculo-base; não soma de novo. Contrapeso: 5 pontos por unidade do valor existente, apenas o maior equipado por estilo, reduz os pontos pessoais daquele estilo, limitado à sua contribuição (sem afetar estruturas). Em grupos cada contrapeso também segue 15% para reforço ou 100% no duelo de aliança.
- Runas Fúria/Guardião somam respectivamente ataque/defesa; Divindade soma ambos; demais runas conservam suas funções atuais. Valores de raridade existentes 25/50/100/200/400/800, no máximo duas IDs equipadas distintas. Não se confia em campos de atributos ou poder geral enviados pelo cliente.
- Defesas territoriais I–IV dão 25/50/100/200 pontos por estrutura armada, sem duplicidade; Câmara Oculta continua reservada à proteção patrimonial. Objetos decorativos existentes não recebem defesa arbitrariamente; nova coluna permite calibrar objetos defensivos fabricáveis posteriormente. Não há bônus de combate exclusivo de itens comprados.
- Poder comparável da honra = piso da média entre ataque e defesa pessoais antes de contrapesos; exclui habitat. Cada reforço contribui piso dos 15% de seus próprios pontos e poder (não dos principais), até três; duelo de aliança usa 100%. Honra exige defensor ≥55% do poder atacante e não permite 3/4×1; duelos não aplicam honra. Empate favorece defesa em ataque/invasão e termina empatado em duelo.
- Memória de cálculo contém versão B1-1, pontos por categoria, redução por contrapesos, poder comparável, participantes e decisão de honra. Configuração única guarda parâmetros de preparação, saque, proteção, ranking e herança ainda não conectados ao ciclo de combate. Não foram acrescentados níveis de armazém nem regras de transferência.
- UI inicial do Domínio Militar: perfil privado, ataque/defesa/território/poder comparável, atributos, decomposição, estilos, reforços e honra. Sem ações de guerra reais; uma consulta de leitura ao abrir ou atualizar, sem polling. Não revela pontos alheios. Manual completo, equipamento/Corvo, simulador e rankings serão integrados depois.

## Bloqueadores antes de liberar guerra
- O save_chronicle antigo aceita metadados de runas gerados no cliente; a origem e a evolução do inventário ainda precisam de validação autoritativa antes de usar os snapshots em combate real. O motor limita duplicidades/raridades, mas não prova a origem das runas históricas. Não publicar PvP com essa lacuna.
- Próxima etapa B1.2: proteção do estado, reserva única de participantes, congelamento de pontos, preparação e cancelamento no servidor, com validação da infância, escudos e fases. Saque, transferência, reforços reais, proteção pós-ataque, duelos, pontuação e Transcendência não têm funcionamento novo ainda.
- Herança tem campos na fórmula, separados dos equipamentos e runas; persistência será integrada na etapa de Transcendência.

## Verificação enxuta
Dois testes novos (PGlite/JSDOM): estilos, equipamento/runas, pontos de herança permanentes, empate, derrota, vitória, território, 15%, honra 55% e 3×1, duelo de aliança, contrapesos sem saldo negativo, duplicidade e privacidade do perfil. Não substituem homologação com banco real.
