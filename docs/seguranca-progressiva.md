# Segurança progressiva — lançamento Ascensão

Decisão de 15/12/2026: priorizar lançamento controlado com segurança progressiva, preservando mecânicas existentes.

## Bloqueadores de lançamento
- Autenticação e isolamento de proprietário testados.
- Salvamento autenticado por API, validação de limites, concorrência e recuperação de falhas. Não reabrir escrita irrestrita.
- Pagamentos confirmados pelo provedor, vinculados ao proprietário e aplicados atomicamente uma única vez; desabilitar compras se não validados.
- Batalhas que afetam terceiros validadas pelo servidor; manter suspensas se não validadas.
- Testes de persistência, acesso indevido, duplicidade e uso móvel.

## Segurança progressiva
Validar limites de Steps, inventário e evolução; registrar anomalias no Sentinela para revisão humana. Validação de snapshots não prova legitimidade de todas as ações. Não banir automaticamente por anomalia. Usar horário do servidor em operações críticas. Migrar mecânicas gradualmente para autoridade do servidor.

## Fora do escopo
Ressonância Elemental: reavaliar após 50 crônicas cadastradas. Player musical local: possibilidade futura.

Manter produção em manutenção até validação e autorização de lançamento. Preservar AET-MPMS.
