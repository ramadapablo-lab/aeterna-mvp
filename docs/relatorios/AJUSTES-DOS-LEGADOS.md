# Ajustes dos Legados · 17 de dezembro de 2026

[Reino publicado](https://aeterna-mvp.vercel.app/) e reaberto. Branch `ajustes-dos-legados`, código `8b9b244bd2ea580bcafbcb45b1372934c143e9bd` integrado à main sobre `0ef30c4`. Vercel `dpl_EtBrBCD4xvpeV1asMQ2thWz16Rn4` em READY.

## Jogabilidade

- Cristais Perdidos ganhou números maiores e instruções com exemplo. Cada seta indica um passo horizontal ou vertical que reduz a distância Manhattan ao cristal verdadeiro restante mais próximo. Em empates vale a ordem de sorteio. Casas abertas, inclusive descobertas e imitações, recebem pistas recalculadas. Enquanto os destinos não mudam, a distância decresce estritamente, impedindo ciclos. Dimensões, escavações, cronômetros e prêmios mantidos.
- A Grande Corrente usa 12 estruturas por nível, com orientações embaralhadas. Na versão anterior o valor n² representava a última casa no protocolo de base 1. Não reproduzimos um estouro com o par antigo de cliente e servidor. Eliminamos a ambiguidade com destinos de 0 a n²−1 no treino e no JSON premiado. A fila SQL e os comandos de rotação continuam numerados desde 1. A 018 preserva a leitura de tabuleiros antigos e mantém a 017 intacta. A Vigília exige protocolo 3 para evitar a mistura de convenções.
- Uma solução é uma árvore mínima de ligações entre fonte e destinos. O enumerador em testes acrescenta cada destino até o primeiro encontro com a árvore e verifica se as rotações permitem as ligações. Todos os 60 modelos têm exatamente duas rotas completas nessa definição. Girar peças alheias à rota ou deixar ramificações extras pode produzir mais de duas configurações visuais vencedoras. O servidor verifica conectividade. Nenhuma orientação resolvida é destacada. Peças desconectadas em cinza, energia parcial em azul e conclusão em dourado.
- Tempos de 120, 105, 90, 75 e 60 segundos em ordem crescente de dificuldade. Mantidos tamanhos, recargas e recompensas. Precisão do Firmamento sem ajustes de mecânica.
- Pesquisa independente por nome completo ou parcial, sem distinção de acentos ou caixa, com limpeza e mensagem vazia. Reino, classificação atual e adversários compartilham a lista de perfis. Incluídos alianças, Poder, Etéreos, Divos, histórico de Eras e jogadores da administração. A busca usa os dados autorizados carregados, incluindo todas as páginas de perfis, antes do recorte visual. Mantém as posições da ordenação original. Sem consultas por tecla, novos serviços ou agendamentos.

## Evidências

Cinco testes Node direcionados aprovados em tests/legados.test.mjs e tests/pesquisa.test.mjs. Incluem os catálogos JS e SQL, 500 embaralhamentos de Corrente, 500 tabuleiros de Cristais, empates, remoção de alvos, prazos e busca. O enumerador fica em tests/circuitos.mjs, fora do site.

No laboratório com PostgreSQL, GoTrue e PostgREST locais, corrigida referência SQL ambígua antes da publicação. Em conta fictícia, conferidos os prazos das cinco dificuldades, ambas as rotas no validador por nível e créditos por RPC. Chromium em 360 × 740 e 1366 × 820 exibiu os tabuleiros lendários dos dois jogos sem extrapolar a tela. Busca em 33 nomes fictícios localizou a terceira página em Reino, Etéreos e Divos com posição original, ausência de resultados e limpeza. Não houve teste em aparelhos físicos nem exercício manual de cada tela administrativa.

Arquivos de aplicação em index.html, pesquisa.js, mundo-ui.js, part1-expeditions.js, legados.js, atividades.js, legados.css e vigilia.js. Banco em supabase/migrations/018_corrente.sql. Teste de integração atualizado em tests/legados.py. Executado o recorte relativo aos ajustes.

## Corte, proteção e reversão

Por autorização expressa, dispensados o novo backup integral manual e a nova restauração isolada. O backup histórico de 1.790 Passos é anterior aos 2.040 atuais. Não foi restaurado. A salvaguarda interna não cobre perda da instância.

Às 14h56min16s UTC a Vigília passou para preparação, revisão 7. Sem partidas ativas de Pulso ou Legados na verificação. A operação legados_pre_018_reversao_privada estabeleceu manutenção na revisão 8, drenou gravações e preservou em aeterna_private.rollback_018 as crônicas, Pulsos, Legados, mundo, agentes, configuração, Vigília e três definições SQL. RLS ativa e acesso direto revogado para os papéis de aplicação. A 018 foi aplicada em transação com comparação de integridade e testes de permissões e destinos nos cinco níveis. Revisão 9 em manutenção.

O conector Vercel confirmou HTTP 200 e conteúdo idêntico ao commit para a raiz, vigilia.js, pesquisa.js, legados.css, legados.js e atividades.js. Reabertura às 14h57min54s UTC após nova comparação interna. Consulta posterior confirmou live, revisão 10, protocolo 3, quatro personagens, 2.040 Passos, Era 1, 20 Autônomos e quatro agendas ativas. Sem partidas, créditos de teste ou acionamento manual de agentes em produção.

Para reverter, preparar a Vigília, aguardar partidas, entrar em manutenção e preservar o progresso posterior. Restaurar por CREATE OR REPLACE as definições de legacy_board, legacy_win e legacy_play de rollback_018, conferir permissões, retornar ao protocolo 2 e promover a implantação anterior `dpl_4BotFCcygJumo6Mu5Z4VixN1AvTK`. Revalidar e reabrir sem sobrescrever saldos nem restaurar crônicas antigas. Reversão pós-publicação não executada.
