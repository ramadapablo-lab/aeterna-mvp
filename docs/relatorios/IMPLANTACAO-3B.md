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
