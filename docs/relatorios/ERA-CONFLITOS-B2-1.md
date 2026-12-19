# Era dos Conflitos — B2.1: resolução militar
- Migração 040, flag militar desligada por padrão. Nenhuma alteração na produção.
- Resolução transacional após 30 s, pontos congelados, reforços 15%, honra e contrapesos do motor 037.
- Saque apenas em vitória do invasor no habitat. Exposição limitada ao estoque livre na declaração e na resolução; proteção automática do armazém, arredondada para cima; saque por tipo arredondado para baixo. Teto 90% honroso / 5% desonroso. Armazéns I–IV disponíveis; V–VI ainda pendentes.
- Repartição 70/30 com maior resto, empate principal primeiro e depois código; excedente de materiais vai para a fila de capacidade existente, sem perda.
- Bens naturais e decoração fabricável sem preço de Áureos são elegíveis. Decoração instalada, itens premium e demais categorias são protegidos. Se uma decoração de catálogo tiver receita e preço, permanece protegida até revisão de procedência, a fim de não saquear compras premium indistinguíveis.
- Marca de covardia 24h aos ofensores, escudo pós-ataque 15min ao defensor, independente do resultado; cancelamento não gera escudo.
- RPC autenticada exige versão de sessão em declarações e reforços. Relatórios detalhados limitados aos participantes. Worker global configurável a cada 5s, não ativado nesta fase; resolução também pode ocorrer ao consultar o estado militar. Agendamento pg_cron e integração final precisam de homologação real.
- Testes locais PGlite: preparação e resolução com múltiplos cenários, incluindo conservação dos recursos, proteção, idempotência, desonra, derrota, permissões e cancelamento.
- Próximo: B2.2 interface de ataque, reforço, cancelamento e relatório legível; sincronização de sessão e cronômetro. Duelos, recompensas/Glória/Insígnias e rankings seguem nas etapas posteriores. Auditoria de runas históricas permanece antes da publicação.
