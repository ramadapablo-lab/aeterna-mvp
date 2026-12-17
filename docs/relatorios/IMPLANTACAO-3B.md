# Aeterna · Verificação de implantação 3B.1 e 3B.2

**Interrompida antes de mudanças na produção.** Leituras de 16 de dezembro de 2026 entre 23h55 e 23h57 UTC segundo o servidor. Os dados podem mudar com o jogo aberto. Este registro é uma referência de auditoria e não serve para restauração.

## Retorno e estado inicial

- Relatórios PACOTE-3B1 e PACOTE-3B2 consultados. GitHub main c5d01424782d624acb94426a21d72e4243ac9802, ancestral do candidato mundo-vivo-pacote-3b 42b248206ff3511813baae41bb5b0be036a1bd2e.
- Vercel aeterna-mvp em READY, main confirmada, implantação dpl_jZnZSN2k9BxtqGWdC2uxdNtjYKAh. Esse é o ponto de retorno do frontend.
- Supabase Free saudável, PostgreSQL 17, 13.604.531 bytes. Último registro 20261216215255, pacote 012–014. Ausentes autonomous_agents e vigil. Nenhuma migração executada.
- Era 1 dia 4, origem em 13 de dezembro de 2026 às 00h UTC. Oito contas, quatro crônicas com proprietário e quatro códigos distintos. 1.790 Passos, oito runas, um título e quatro itens de baú. Sem divergência de Passos na comparação da coluna e do JSON. SHA-256 da concatenação das linhas completas em JSONB ordenadas por código, incluindo inventários e progressos, e975180e904d02e98c33b00166fbbb9ed428f1a2462e6d864ccba7b84617250d.
- Nenhuma presença nos 15 minutos anteriores e nenhuma sessão atualizada nos 30 minutos anteriores. Isso não exclui abas abertas. Três coletas vencidas com estado ativo. Sem expedição, Pulso dentro do prazo ou sessão de provação detectados. Nenhuma recompensa creditada ou descartada.
- Oito tabelas públicas com RLS. Seis políticas em chronicles e seis em reino_logs. No esquema privado, 11 tabelas sem RLS, sem USAGE para anon e authenticated. Sete RPCs públicas voláteis acessíveis a authenticated e nenhuma para anon. A escrita pública direta identificada está em reino_logs, INSERT por coluna em actor_code, actor_name, target_code, target_name, action_type, steps_delta e message e UPDATE de target_name. Reexportar ACLs e membros de papéis sob a janela antes de qualquer revogação.

## Ensaio e impedimentos

- Três jobs ativos a cada cinco minutos com última execução bem-sucedida. Além de aeterna-world e aeterna-sentinela-gratuito, há aeterna-sentinela-alliances, que executa aeterna_internal.scan_alliances com escrita. A 016 não cobre essa função. O esquema aeterna_internal inclui quatro tabelas históricas adicionais. Incluir esse esquema no backup e controlar separadamente o job legado durante a manutenção.
- Em cópia sintética 014 sem TCP e sem disparos automáticos, foi incluído o agendamento legado apenas como metadado. A barreira aguardou 1,61 s por uma transação concorrente, pausou os três jobs, revogou as sete RPCs e a escrita em logs. world_clock, save_world e inserção em logs foram recusadas para authenticated. pin_ready continuou permitido. Após reversão, três jobs habilitados e SHA-256 do esquema normalizado idêntico antes e depois, 8f55faa8f8913403000a77936af1df9bfa3afe8453e91aeaca46dfa127685a3a. Não houve ensaio da lógica privada de alianças nem das permissões exatas da produção.
- O Arauto do cliente publicado reconhece apenas marcos predefinidos e missões raras. Comunicados livres são lidos pela Caixa de Avisos. Nenhum anúncio enviado nem janela aberta.
- O endpoint PostgreSQL direto não respondeu em duas verificações. Não havia conexão autenticada para pg_dump. O conector permite consultas SQL, sem operação de exportação integral ou acesso às configurações gerenciadas de Auth. A cobertura de recuperação da produção não foi comprovada. Nenhum backup definitivo ou hash de backup foi gerado. O backup anterior e o ensaio sintético não cobrem o estado atual.
## Efeito da execução em produção

A equipe realizou apenas consultas de leitura e verificações de conectividade. O Reino permaneceu aberto. Não houve alteração de personagens, calendário, permissões, funções, políticas ou agendamentos em produção. A barreira e sua reversão foram exercitadas exclusivamente no laboratório. Nenhum rollback foi necessário em produção.

As migrações `015_autonomos.sql` e `016_vigilia.sql` permaneceram pendentes. Não houve integração à `main`, publicação em produção na Vercel, ativação dos 20 Autônomos ou da Vigília, nem contratação de serviços. As verificações posteriores à publicação não foram executadas.

## Pendências para uma futura janela autorizada

1. Disponibilizar conexão autenticada direta ou via Session Pooler e reunir as configurações de recuperação do Supabase. Manter credenciais, chaves e backups fora do GitHub.
2. Repetir a auditoria e ensaiar a barreira com as permissões efetivas, inclusive herdadas, e a rotina real de alianças em cópia isolada.
3. Confirmar o canal de aviso, orientar os jogadores a recolher as coletas, confirmar o salvamento e sair. Verificar novamente as atividades pendentes.
4. Validar o bloqueio de clientes antigos e a suspensão dos três agendamentos. Aguardar as transações em andamento e registrar o estado protegido.
5. Gerar backup cifrado, SHA-256 e manifesto de recuperação. Restaurar em destino isolado com agendamentos inativos e comparar dados, estruturas, autenticação, permissões, políticas, gatilhos, sequências e calendário. Os hashes deste relatório identificam as crônicas e o esquema de teste, não um backup de produção.
6. Manter a implantação suspensa até nova instrução e comprovação das condições de segurança. Consultar os relatórios [3B.1](PACOTE-3B1.md) e [3B.2](PACOTE-3B2.md) para os procedimentos de implantação e reversão.

Este documento consolida a última execução. Sua publicação não incluiu nova consulta à produção.

---

## Nova janela de implantação · 17 de dezembro de 2026, UTC

**Preparação iniciada. Reino aberto.** Registro adicional da execução seguinte ao [ajuste da Vigília](VIGILIA-CORRECAO-FINAL.md). O histórico acima descreve a janela anterior. A validação local de 24 tabelas e 41 verificações referenciais foi informada pelo proprietário. O estado após a suspensão das gravações ainda exige um novo backup.

### Verificações e comunicação

- Candidata [4587c92](https://github.com/ramadapablo-lab/aeterna-mvp/commit/4587c92b03b53fb051ed8a41c4b7d14c4e518617), branch mundo-vivo-pacote-3b. A main permanece em c5d0142. A Vercel confirmou o ponto de retorno dpl_jZnZSN2k9BxtqGWdC2uxdNtjYKAh em READY com o mesmo SHA.
- Às 05h09 UTC o último registro de migração era 20261216215255, correspondente à 014. As tabelas dos Autônomos e da Vigília estavam ausentes. A assinatura MD5 do corpo de scan_alliances coincidiu com a prevista pela 016 corrigida. Os três agendamentos legados estavam ativos a cada cinco minutos. As sete RPCs e as permissões por coluna de reino_logs foram conferidas. Nenhum papel adicional herdado por anon ou authenticated foi identificado. Não havia outra transação de cliente no instante da consulta.
- SHA-256 da 015: `d1749b252541935b3086ad5777b116177b306fa234e6c288a07249eba24990dc`. SHA-256 da 016: `97dab3308917dcd545eb4e33fc7ee5839f19d09071cda93eb9d67a81124142d9`.
- Às 05h09min31s UTC foi enviado um comunicado global de preparação pela Caixa de Avisos, com orientação para concluir atividades, recolher recompensas, confirmar a sincronização, sair e fechar abas. Em caso de erro, manter a página aberta e avisar a administração. Uma única ocorrência confirmada, com zero Passos. A consulta confirma publicação, sem comprovar leitura. Foi a única escrita de produção desta execução.
- Às 05h09min44s UTC havia oito contas, quatro crônicas, 1.790 Passos, oito runas, um título e quatro itens de baú. Era 1, dia 4, origem mantida. O resumo SHA-256 das crônicas coincidiu com o histórico acima. Nenhuma divergência nos saldos. Sem expedições, Pulso ativo ou provações detectadas. Três coletas com prazo encerrado permaneciam por recolher. Nenhum direito foi liquidado, cancelado ou transferido. A ausência de presença nos 15 minutos anteriores não comprova o fechamento das sessões.

### Ponto de parada antes da barreira

O Session Pooler na porta 5432 não respondeu a partir do executor, inclusive na verificação fora do sandbox. O pg_dump 17.12 está disponível, sem credencial de banco configurada no executor. O conector SQL viabilizou as verificações e a comunicação. Não disponibiliza a operação de backup integral já validada pelo proprietário. Para evitar indisponibilidade sem prazo de recuperação, a suspensão de escritas aguarda a disponibilidade do operador local. O jogo continua aberto para recolhimento. Nenhuma permissão ou agenda foi alterada.

Na retomada, confirmar as coletas e a disponibilidade imediata do ambiente local. Reconsultar operações e privilégios, comunicar o início da pausa e estabelecer a barreira com drenagem das transações e suspensão dos três jobs. Só então gerar o backup cifrado atualizado, conferir SHA-256 e validar a restauração isolada com agendamentos inativos. Registrar o resultado sem publicar arquivos ou credenciais. Se a verificação falhar, interromper e desfazer a barreira com os privilégios e agendas registrados.

Ainda não foram gerados backup ou manifesto desta janela. A etapa de autorização final permanece pendente. Nenhuma migração, integração à main, publicação em produção ou ativação foi realizada. Após autorização e validação da reabertura, os limites previstos são 1/24, 2/192 e 4/384 (lote/cota). Cada aumento depende de estabilidade observada.

## Barreira estabelecida · 17 de dezembro de 2026, UTC

O proprietário confirmou disponibilidade para o backup local. A Caixa de Avisos recebeu o comunicado de pausa às 05h15min18s, sem alteração de Passos. A barreira foi aplicada em transação às 05h15min38s e verificada em conexão posterior às 05h15min46s.

- Três agendamentos suspensos, preservando comandos e intervalos de cinco minutos. Nenhuma execução pendente ou outra transação de cliente observada após a drenagem. O bloqueio exclusivo das tabelas de jogo foi transitório. A proteção persistente resulta das permissões e dos jobs suspensos.
- Nenhuma RPC pública volátil ou escrita direta nas tabelas do jogo disponível para anon ou authenticated. Consultas pin_ready e admin_players preservadas. Durante o backup, a validação de novos acessos por PIN via serviço também fica suspensa para proteger os registros de dispositivos e sessões. O acesso administrativo SQL permanece disponível. O Auth gerenciado e os papéis privilegiados não estão globalmente congelados.
- Era 1, dia 4. Mesmo resumo SHA-256 das quatro crônicas antes e depois da barreira. Permanecem 1.790 Passos, oito runas, um título e quatro itens de baú. Nenhuma expedição, provação ou Pulso ativo detectado. Três coletas vencidas foram preservadas com recolhimento pendente, sem crédito ou cancelamento.
- O dump desta janela refletirá as restrições temporárias. Para reversão ou reabertura autorizada, conferir os privilégios originais de EXECUTE de authenticated em game_heartbeat, world_clock, save_world, pulse, realm_partner, realm_raid e share_traits, e de service_role em pin_access(text,text,uuid,uuid,text,text). Restaurar apenas INSERT nas sete colunas de reino_logs registradas anteriormente e UPDATE em target_name para authenticated. Restabelecer os três jobs somente no momento apropriado e manter desativados em cópias de restauração.
- Banco liberado para backup local cifrado e validação isolada pelo proprietário. Aguardam-se hash, manifesto e resultado da restauração. Nenhuma migração aplicada. Sem merge, publicação em produção ou ativação dos Autônomos.
