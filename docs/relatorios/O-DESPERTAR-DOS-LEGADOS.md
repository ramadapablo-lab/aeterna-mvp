# O Despertar dos Legados

Candidata na branch `despertar-dos-legados`, implementação `f3df398`, base `a3de010`. Testada localmente. Sem merge, migração oficial ou publicação de produção.

## Entrega

A barra de atividades permite localizar expedição, coleta, Pulso, três Legados e missões. Dourado indica disponibilidade, inclusive parcial com saldo. Azul indica continuidade. Recargas e bloqueios exibem tempo ou requisito. O botão Iniciar Pulso volta a acender no relógio existente. O mapa conserva os cenários. Os jogos usam ambientação por povo, avisos do Arauto e relógio verde, amarelo nos últimos 15 s e vermelho nos últimos 5 s, com suporte a movimento reduzido.

Todos os povos podem jogar desde a infância. Partidas premiadas até o dia 59. Treinamento local ilimitado sem crédito ou espera. Os Autônomos não jogam.

| Aprendiz → Lendário | Aprendiz | Intermediário | Avançado | Ancestral | Lendário |
|---|---:|---:|---:|---:|---:|
| Passos |5|8|12|16|20|
| Pulso em minutos |5|7|9|11|13|
| Precisão do Firmamento, acertos / segundos / ms por alvo / erros |25/45/1500/5|30/40/1300/4|35/35/1100/3|40/30/900/3|45/25/700/2|
| Os Cristais Perdidos, lado / cristais / escavações |7/4/20|8/5/22|9/6/24|10/7/26|12/8/28|
| A Grande Corrente, lado / destinos |5/1|6/2|7/2|8/3|9/3|
| Tempo de Cristais e Corrente em segundos |60|55|50|45|40|

Recargas independentes de 3, 5 e 5 minutos. Derrota ou expiração em 150 s. Coleta mantida em 150 s. Expedição de dez para cinco minutos com Vitalidade até o piso de 150 s. Preservadas cinco cargas e dez expedições diárias. Supremo fica reservado para o futuro.

## Economia

Meta de 19.500 para 30.000. Intervalo de nível de 800 para 1.231 e Andarilho de 3.000 para 4.615, por arredondamento proporcional. A migração registra o piso do nível anterior sem debitar Passos. Fases e títulos adquiridos permanecem. Continuam necessários 280 expedições concluídas, 40 vitórias em saques, quatro raras, um título e três provas.

Cada jogo admite dez vitórias pagas por dia. A soma tem teto de 200, ou 11.800 na jornada. Se o prêmio ultrapassar o saldo, o jogador precisa escolher um nível que caiba. A virada segue as 7h de Brasília.

### Projeções reproduzíveis

Em tests/economia.mjs, perfis com 50%, 90%, 100% e 100% de presença e respectivamente 3, 6, 8 e 10 expedições por dia ativo. Os valores são expectativas do modelo, sem telemetria humana.

| Perfil | Base sem Pulso e Legados | Pulso | Legados | Total |
|---|---:|---:|---:|---:|
| Casual |4174|60|150|4384|
| Regular |15583|212|2544|18339|
| Dedicado |26325|472|4248|31045|
| Integral, incluindo saques em grupo |50057|1416|11800|63273|

Em tests/legados.test.mjs, oito expedições padrão com Sabedoria +2, três coletas, escrita diária, bônus infantil, ecos esperados, seis raras, dois Pulsos diários, três saques solo por dia elegível (65% de vitórias, ganho médio 120 e perda 45), três provas e 200 extras por dia final dão 26.611. Seis vitórias avançadas diárias elevam a projeção a 30.859. São duas rodadas dos três jogos, até 4min30s de jogo efetivo se vencer de primeira. As esperas podem coincidir com os 15 minutos mínimos para regenerar três cargas sem Vitalidade. Isso exclui o tempo das demais ações e derrotas.

Com sete expedições, ganho médio 100 e dez vitórias avançadas, o total é 30.517. Com oito expedições, 55% de vitórias nos saques, ganho 100 e dez vitórias avançadas, cai para 29.236. Bônus eventuais de relações, aniversários, baús e pioneirismo não entram como receita garantida. O cenário ativo não exige esgotar os Legados, mas a margem é curta e depende dos saques e da frequência. Não há evidência de que o esforço seja leve para todo jogador regular.

## Verificações e custos

- 18 testes Node aprovados nas suítes economia, legados, vigilia e duas-faces. Incluem 500 tabuleiros de cristais e 500 de conexões, pistas, solucionabilidade, tempos e regressões.
- PostgreSQL isolado com cron desligado. Ensaio transacional da 017 com ROLLBACK confirmou ausência da tabela nova, seguido de aplicação com COMMIT em laboratório.
- tests/legados.py com GoTrue, PostgREST, sessão de teste com PIN preparado no laboratório e Chromium. Expedição com quatro cargas restantes e próxima em aproximadamente 300 s. Pulso escurecido em recarga e pronto automaticamente. Cinco intervalos validados por RPC. Três treinos lendários em 360 × 740 e 1366 × 820, sem estouro vertical dos tabuleiros ou erros de página.
- Precisão premiada em Aprendiz no navegador. Cristais e Corrente validados nos cinco níveis via RPC. Duas finalizações concorrentes deram um único crédito. Repetição, pontuação declarada falsa, prazo vencido, cliente antigo, limite por jogo, teto conjunto e reset exercitados.
- O servidor valida o histórico de ações, prazo, propriedade, PIN, versão, Vigília e limites. Uma tabela privada com RLS mantém até três linhas por conta, separadas da linha do Pulso exposta ao cliente. Início e conclusão usam RPC, sem consultas por toque ou nova sondagem periódica. O relógio inclui estados e pisos de níveis, cujo volume cresce com as crônicas antigas. Sem novos serviços, cron ou dependências de produção. Consumo real de produção não medido.
- Tabuleiros acessíveis ao navegador permitem automação. Os testes não medem dificuldade humana nem aparelhos físicos. Recarregar uma partida dos Legados perde a interação local e preserva o prazo e a espera no servidor. Conversão de temporizadores antigos e preservação dos níveis de contas reais exigem conferência no corte.

## Arquivos

- Interface e regras em index.html, atlas.js, atividades.js, legados.css, legados.js, mundo-vivo.js, part1-expeditions.js, part21.js, autonomos.js (exibição) e vigilia.js.
- Banco em supabase/migrations/017_legados.sql.
- Testes em tests/economia.mjs, tests/legados.py, tests/legados.test.mjs e tests/vigilia.test.mjs.

## Implantação preparada

Usar a Vigília para preparação, encerramento das partidas e manutenção. Fazer backup novo, verificar restauração isolada e guardar definições das funções, temporizadores e versão anterior. Comparar saldos, níveis e calendário antes e depois. Aplicar 017 uma vez sobre 016 sob manutenção e publicar o cliente de protocolo 2 em conjunto. Validar com conta de teste e atualizar sessões antigas antes da reabertura.

Antes do COMMIT, abortar por ROLLBACK em caso de divergência. Depois do COMMIT, manter a barreira, recuperar funções, protocolo e prazos capturados no corte e reverter o cliente em conjunto. Conservar a tabela privada. Se já houver atividade nova, reconciliar os créditos e versões de salvamento antes de reabrir. Não sobrescrever progresso recente com backup antigo. A reversão pós-publicação não foi ensaiada.

## Implantação controlada · 17 de dezembro de 2026

**Pausa antes da manutenção.** Às 14h15 UTC a Vigília estava em live, revisão 2, protocolo 1, Era 1. A Vercel indicou READY em produção para `dpl_BVW2xjLVAyMxZosmaMbNVnKgXJVy`, commit `a3de010` da main, ancestral da candidata `fd911e7`. A tabela dos Legados ainda não existia. As assinaturas consultadas e os trechos de recarga, vencimento, qualificação e Sentinela esperados pela 017 estavam presentes. Essa conferência é preliminar.

Quatro crônicas de jogadores, 2.030 Passos no total, três coletas concluídas aguardando recolhimento, zero expedições e zero Pulsos em curso nas consultas. Nenhum recolhimento ou crédito executado. Quatro agendas ativas, incluindo Autônomos a cada 15 minutos e três rotinas a cada cinco minutos.

O Session Pooler não respondeu ao pg_isready do executor. Sem credencial PostgreSQL local nem operação de pg_dump pelo conector SQL. O procedimento anterior depende dos scripts no computador do proprietário. A soma de Passos já difere do backup de 1.790. Aguardar disponibilidade local antes de fechar o Reino. Após drenagem, produzir novo backup cifrado e verificar recuperação isolada com agendamentos inativos. Nenhuma alteração em produção, migração, integração à main ou publicação definitiva nesta etapa. Verificações pós-publicação pendentes.
