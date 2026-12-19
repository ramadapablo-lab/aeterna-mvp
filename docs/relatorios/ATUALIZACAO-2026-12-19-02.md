# 2026.19.12.02 — Recuperação da atualização de alianças

Autorizada por Pablo Ramada em 19/12/2026. A sessão anterior parou antes de registrar código no GitHub ou migração; a versão 01 estava em produção e Vigília em manutenção. A versão 01 foi reaberta durante a reconstrução.

## Mudanças
- Reino > Aliança e Social: grupo nomeado com até quatro integrantes, associação única por crônica/Era, fundador convida, aceite explícito, cancelamento, recusa, remoção, saída, dissolução e edição de nome pelo fundador.
- A migração preserva os dois vínculos recíprocos de teste existentes, convertendo-os em uma aliança com nome provisório editável pelo fundador. A crônica criada primeiro passa a ser o fundador (Bravos). Se o conjunto de vínculos divergir do cenário simples de zero ou dois vínculos recíprocos, a migração interrompe sem alterar dados.
- Os vínculos de combate existentes são mantidos reciprocamente para todos os integrantes; as rotinas de saque, espionagem, bônus e defesa não foram redesenhadas. A aliança fica indisponível dos dias 61 em diante e na infância.
- Chat textual privado, até 300 caracteres, retenção física das últimas 100 mensagens por aliança, três segundos de intervalo entre mensagens do mesmo remetente, RLS por membro autenticado com PIN. Sem mídia/anexos. Realtime recebe INSERT com filtro por aliança somente na aba aberta e visível; reutiliza a atualização periódica existente, sem cron ou serviço adicional.
- Vigília protocolo 6 para forçar atualização de clientes antigos. Migração 032 aditiva, sem exclusão de crônicas, inventário ou dados econômicos. RPC bilateral antiga rejeita operações de clientes desatualizados.

## Evidências verificadas antes da publicação
- Migração + smoke SQL executados dentro de uma única transação revertida no Supabase. Validam conversão dos vínculos, nome no Reino, criação/dissolução/convite/aceite, proteção bilateral, chat e RLS (membro versus convidado), restrição de convite ao fundador, rejeição de mensagem acima de 300 caracteres, anti-spam, retenção de 100 mensagens e saída. Transação revertida; nenhum conteúdo de teste persistido.
- Teste Node com DOM e SDK simulados: carregamento, assinatura específica, envio e renderização segura de texto, recebimento e fechamento do canal. Aprovado.
- Sintaxe JavaScript conferida. Testes de integração do repositório ajustados para a nova RPC/protocolo; a suíte completa anterior não foi executada novamente, conforme escopo rápido e economia de recursos. Teste de Realtime usa SDK simulado, não substitui validação de duas sessões reais em navegador.
- Sem novo pacote npm, instância Supabase, função hospedada, agendamento ou plano pago.
