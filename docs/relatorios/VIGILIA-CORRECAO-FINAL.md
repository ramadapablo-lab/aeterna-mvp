# Vigília do Reino — correção final das alianças

**Candidata aprovada no ensaio isolado** na branch `mundo-vivo-pacote-3b`, [commit e76f327](https://github.com/ramadapablo-lab/aeterna-mvp/commit/e76f327a44cf63eb225730cb7553e9b75cdba33a). Escopo limitado à pendência do [relatório de implantação](IMPLANTACAO-3B.md).

## Correção

A migração ainda pendente `supabase/migrations/016_vigilia.sql` protege a própria função SQL `aeterna_internal.scan_alliances()`, inclusive quando chamada diretamente. O filtro exige uma linha da Vigília em estado operacional ou de preparação e obtém FOR SHARE antes da escrita. O FOR UPDATE da mudança administrativa espera a transação admitida terminar. Se a manutenção obtiver a trava primeiro, o PostgreSQL reavalia o estado ao liberar a espera. Em manutenção, a consulta não produz candidatos para inserir ou atualizar alertas.

A preparação mantém a fiscalização das alianças existentes, como o Sentinela gratuito. Permanecem as três fontes de membros, a deduplicação, o limite de quatro e a atualização do alerta aberto. A definição original foi consultada em modo de leitura. A migração confere a assinatura, a linguagem, o retorno, a volatilidade e a impressão digital do corpo antes de substituir somente o filtro. Preserva o identificador da função, proprietário, ACL, execução como invocador e caminho de busca. Nenhuma alteração de agenda ou dependência.

## Evidências

Os três registros oficiais estavam ativos a cada cinco minutos. Os comandos abaixo foram executados diretamente em laboratório nos três estados, com disparo automático desabilitado.

| Agendamento | Rotina | Resultado |
|---|---|---|
| aeterna-sentinela-alliances | aeterna_internal.scan_alliances() | Inserção e atualização bloqueadas em manutenção |
| aeterna-sentinela-gratuito | public.asc_scan() | Alertas preservados em manutenção |
| aeterna-world | aeterna_private.roll_world() | Calendário e crônicas preservados em manutenção |

O teste `python tests/vigilia-alliances.py` exige uma cópia descartável PostgreSQL 17 na 015, socket em /tmp/alliances.*, sem TCP, cron automático desligado e motor desativado. O laboratório recebeu a definição SQL consultada, o esquema mínimo de alianças, o índice de alertas abertos e os registros de agenda faltantes. Apenas dados sintéticos. O teste aplica a 016 nessa cópia e consome a fixture.

- Rollback da 016 devolveu a definição original e removeu a configuração criada na transação. Nova aplicação preservou os metadados de pg_proc exceto o corpo e manteve os três registros de agenda.
- Quatro membros não geraram alerta. Cinco geraram um alerta em operação normal e outra aliança foi reconhecida na preparação.
- Duas conexões e pg_blocking_pids confirmaram espera nos dois sentidos. O fechamento aguardou o commit de uma atualização para seis membros. Durante a manutenção, o sétimo membro e uma terceira aliança não alteraram os alertas.
- O rollback do fechamento liberou a atualização e a inserção pendentes. A reabertura manteve um alerta por aliança, sem duplicação. O motor permaneceu desativado.

## Limites e implantação futura

A verificação usou transações SQL locais e os comandos dos jobs, sem aguardar o relógio do cron hospedado ou autenticar pelo painel. A auditoria de 24 tabelas e 41 verificações foi informada pelo responsável e não foi repetida nesta correção.

A 016 deve estar pendente. Não reaplicar em ambientes já migrados. Se o corpo legado divergir, mesmo por formatação, ou existir agendamento sem função, a migração interrompe a transação para revisão. Instalações sem função e sem agendamento legado seguem o fluxo anterior. Na primeira instalação ainda é necessário suspender e drenar os três jobs antes da migração, pois a versão antiga não conhece a barreira. Nenhum impedimento adicional encontrado para esta correção.

Produção recebeu apenas consultas de catálogo. Sem migração oficial, merge, implantação ou ativação dos Autônomos.
