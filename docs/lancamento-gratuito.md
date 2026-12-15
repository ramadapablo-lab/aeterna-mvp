# Ascensão gratuita · tarefa 2

Manter manutenção até validação e aprovação explícita. Base `edicao-ascensao` em `bf03d79`. Sem publicação ou alteração de dados reais.

## Evidência local

Com Node 24, executar `npm ci` e `npm test`. Os testes usam Supabase Auth simulado, DOM do jogo e PostgreSQL local via PGlite com papéis e políticas permissivas anteriores simulados. As duas primeiras migrações são executadas do início ao fim.

- Checkout retorna HTTP 410. Webhook reconhece a notificação sem chamar o provedor, entregar itens ou escrever no histórico. Os handlers antigos ficam sem rota de execução. O cliente financeiro anterior pode ser recuperado do commit base.
- Cadastro e verificação OTP, criação, bônus de pioneiro, proteção nos dias 1 e 10, transição no dia 11, skin gratuita, restauração, salvamento, falha de rede no logout e conflito entre duas sessões.
- Escrita direta, leitura cruzada, sobrescrita por outra conta, comunicado administrativo forjado, inventário pago, aliança, vitórias e versões antigas recusados.
- Tentativas sem papel administrativo recusadas. Alerta com horário, motivo, código e evidência para cada uma das seis categorias. A repetição do scanner não duplica os alertas nem bloqueia a conta.
- Verificação adicional em Chromium com janela de 390 × 844 e serviços simulados. Criação, skin, recarga, proteção e abertura de alerta em /admin sem erros de página.

## Antes da publicação

- [ ] Fazer backup do esquema, permissões, funções e jobs. Validar em banco descartável com a mesma estrutura. Conferir unicidade de owner_id e chronicle_code, last_seen timestamptz preenchido, createdAt em milissegundos, dados_json, projeção aeterna_public_profiles e permissões da sequência de reino_logs. Não alterar AET-MPMS, pagamentos de teste ou vínculos legados.
- [ ] Inventariar RPCs, triggers e funções externas de compra, resgate, PvP e alianças que não constam nesta branch. Revogar acesso a operações inseguras antes de abrir o jogo. Remover credenciais financeiras do runtime de lançamento. Conferir que o webhook não concede itens e que mp_payments permanece intacta.
- [ ] Comparar a estrutura real de aeterna_security_alerts, colunas obrigatórias, políticas, índices e rotina de alianças com 002. A definição do scanner existente não acompanha o repositório. A migração mantém o job existente e usa a mesma tabela. Ajustar o mapeamento se necessário e validar os dois scanners juntos.
- [ ] Aplicar 001 e 002 nessa ordem em homologação. Configurar SUPABASE_URL, SUPABASE_ANON_KEY e GOD_MODE_PASSWORD no servidor. Definir app_metadata.aeterna_admin booleano somente para a conta autorizada via administração do Auth. Renovar a sessão. O papel assinado governa o acesso no banco. A senha também é exigida para abrir o painel.
- [ ] Testar e-mail, redirecionamento para /acesso.html, duas contas, atualização concorrente, reconexão, troca de conta, logout, suporte e restauração em aparelho real. Conferir um snapshot legado anonimizado e os itens gratuitos.
- [ ] Habilitar pg_cron em homologação e aplicar 003. Conferir cron.job e cron.job_run_details para aeterna-sentinela-gratuito a cada cinco minutos. Gerar anomalia artificial, verificar chegada no painel autenticado, repetir e conferir deduplicação e acesso negado ao jogador. O painel consulta a cada minuto enquanto aberto.
- [ ] Revisar os resultados antes de solicitar autorização de publicação. Em caso de falha, manter manutenção, suspender o job novo e restaurar funções e permissões revisadas sem reabrir escrita direta nem reativar o comércio.

## Riscos residuais

O servidor verifica identidade, formato, campos protegidos e versão. A evolução ainda depende de snapshots. O Sentinela compara o saldo com a base das 7h de Brasília. Ganhos menores que os limites ou revertidos entre varreduras podem passar despercebidos. Alertas exigem revisão humana. Nenhum banimento é automático.

PvP e alianças ficam suspensos. A exigência de 40 saques para Amaravati foi preservada. Novos jogadores não conseguirão cumprir esse critério enquanto durar a suspensão.
