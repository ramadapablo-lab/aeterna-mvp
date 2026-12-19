# Era dos Conflitos — B1.2 (runas e preparação)
Base do laboratório: ddb0f340cdaca36763d726051a8eb932051c071e.
Estado: isolado. Migrações 038/039 não aplicadas ao Supabase real. Guerra e pagamentos desligados. Não há RPC pública que declare uma batalha.

## Runas
- Sorteio de novas runas em expedições/coletas ocorre no servidor, com as frequências e raridades anteriores (15%/8%, bônus de Fortuna existente). Cada evento válido é registrado em ledger privado mesmo sem prêmio; replay não entrega de novo. O servidor devolve o inventário canônico para o navegador.
- Inventário histórico preservado (não há prova individual da origem das runas anteriores). Nenhum inventário enviado pelo cliente substitui o canônico; apenas seleção de até duas IDs existentes. Validação de sequência das decisões de expedição e contador/relógio de coleta. Ainda são narrativas com respostas escolhidas no cliente: validação completa das narrativas/recompensas históricas e auditoria de runas antigas devem anteceder abertura da guerra.
- Atualização do estado local para part1Version 7; save_world/recharge_activity exigem essa versão. A publicação futura precisa controlar a versão do cliente e reconciliar rascunhos antigos em manutenção, evitando consumo/ganhos locais sem confirmação.
- Os Autônomos já sorteiam suas próprias runas no backend e não foram reconstruídos.

## Preparação
- Tabelas privadas com RLS, reserva única de cada participante, cronômetro de 30 segundos com relógio de servidor, snapshots congelados pelo próprio servidor e foto de estoque/trips do defensor. O alvo não é exposto a nova declaração enquanto comprometido.
- Principal, defensor e reforços têm reserva até cancelamento ou resolução. Fim do relógio sozinho NÃO libera a reserva; a resolução B2 é obrigatória. Só iniciador cancela antes do prazo; nova declaração para mesmo alvo apenas 15 min depois. Cancelamento não concede recompensa nem proteção pós-ataque.
- Até três aliados por lado, com aceite durante preparação, elegibilidade congelada na declaração e pertencimento atual conferido. Aliados e ex-aliados protegidos por seis horas após sair/expulsão/dissolução. Ataques respeitam infância, Arrebatamento, escudo e Autônomos não iniciam ataques.
- Escudo ativo do principal ofensivo e de reforços ofensivos cancelado (estoque de escudos intacto); antiga proteção cancelada não reaparece no novo guard de ataque. Resta integrar a compatibilidade visual do escudo e a versão de crônica no botão público de declaração.
- Guardas nas RPCs de save_world, riqueza, recarga e aliança, e trigger para bloquear atualizações de dados da crônica durante reserva. Chat da aliança permitido. A interface de alerta reutiliza o Realtime de wealth_signal, alerta luminoso somente para defensor, alerta discreto para aliados. Cronômetro local não consulta banco por segundo. A recuperação de sessão e a bloqueio visual de todas as ações serão finalizados junto da RPC pública no B2.
- Sem transferência de recursos, pontuação, resolução automática ou escudo pós-ataque nesta etapa. Próxima etapa: B2, resolução atômica, saques e divisão 70/30, proteção de 15 minutos, autorização dos botões públicos, atualização de estado do cliente e integração dos reforços. A proteção de 55% e desonra são calculadas no motor B1.1 com membros finais; não restringem declaração.

## Verificação enxuta
Quatro testes PGlite/JSDOM aprovados: dois novos (runas e preparação) e dois de B1.1 em regressão. Teste de preparação cobre escudo, reserva simultânea, snapshot de carroças, reforço, chat, cancelamento, recusa após prazo, ex-aliados e isolamento. Ambiente de teste não representa homologação real com autenticação e cron em produção.
