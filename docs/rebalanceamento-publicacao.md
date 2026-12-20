# Aeterna — versão 8: publicação do rebalanceamento

O pacote do laboratório integra migrações 049, 050 e 051 e cliente Vigília 8.
A versão de dados das atividades (`part1Version=7`) não muda: o formato da crônica é preservado.

## Resultados do laboratório

- Estrutura real pré-033 sem contas reais, seguida de migrações 033–051: aplicada em PGlite.
- Catálogo de equipamentos: IDs preservados, custos e benefícios atualizados.
- Sombra máximo de referência: 8.400 ataque. Sentinela máximo: 10.700 defesa territorial (+27,38%).
- Convergência consumiu quatro registros e emitiu um; repetição com revisão antiga rejeitada.
- Contrapeso fabricável e equipável; troca preserva o item anterior no inventário.
- Forja: pontos disponíveis junto ao catálogo, custo por recurso, filtros locais, confirmação, cronômetro já existente, layout responsivo.
- Duas crônicas sintéticas de Autônomos: uma sem estoque, outra com depósito inicial cheio de cristal. Ambas chegaram ao habitat IV, armazém VI, duas instalações IV armadas e quatro equipamentos comuns no ensaio acelerado de eventos. A janela de atividade de 8 horas/dia foi verificada separadamente; a simulação não é previsão de duração real.
- Testes de regressão existentes passaram na etapa anterior (25); seis verificações focadas passaram no acabamento.
- Os seis totens e os equipamentos sem arte própria usam símbolos temporários; não são novas imagens de inventário.

## Operação de publicação (não executada no laboratório)

1. Verificar o commit de produção e a versão da base; confirmar janela de manutenção e ponto de recuperação.
2. Ativar modo de preparação, impedir novas declarações militares, aguardar todas as batalhas em curso e manter o motor anterior para resolvê-las.
3. Colocar Vigília em manutenção. Confirmar zero batalhas em preparação. Manter trabalhos de produção existentes e inventário; não recalcular prazos antigos.
4. Aplicar as migrações 049, 050 e 051 nesta ordem, usando as ferramentas de migração do Supabase. Validar versão do motor B2-1 e funções RPC.
5. Integrar a branch de laboratório à main e confirmar a publicação da Vercel; não liberar cliente antigo para a nova economia.
6. Ajustar mínimo/máximo da Vigília para 8, reativar modo live e garantir motor militar ligado, mercado de jogadores e pagamentos reais ainda desligados.
7. Conferir a tela inicial, Forja, perfil militar e uma leitura de contexto. Não atacar nem gastar bens reais para fins de teste.

Se uma etapa falhar, manter manutenção, preservar dados e reverter as definições e catálogo por ponto de recuperação verificado; não liberar clientes incompatíveis. Não restaurar banco completo sobre atividade recente sem autorização.
