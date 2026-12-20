# Era dos Conflitos — C: homologação final estrutural
**Data:** 19/12/2026. **Ambiente:** laboratório, sem escrita no Supabase/Vercel de produção.

- Consulta de metadados somente leitura: o Supabase de produção está saudável, migração 032 aplicada, quatro crônicas ativas, 24 habitats, uma aliança, Mercado interno ativo e guerra legada desativada.
- Reconstrução isolada em PGlite a partir das definições reais do schema (51 tabelas, 77 funções, constraints, índices, triggers e configurações do jogo), sem dados de contas. Auth e pg_cron simulados; não se trata de cópia integral/restauração de dados reais, ensaio de concorrência ou teste de infraestrutura Vercel.
- Aplicadas as migrações 033–047 em sequência sobre essa estrutura. Todas passaram. Dois personagens sintéticos validaram ampliação de armazém V, ativação militar, declaração, reserva, resolução, exibição de selo, Diário e poder de honra. Corrigida ambiguidade da função de ativação militar detectada nesse ensaio.
- Suíte existente: 25/25 verificações aprovadas (inclusive mercado, proteção, ataques, reforços, duelos, reconhecimento, Transcendência, Autônomos e Códice). O arquivo 014 ausente da cópia parcial foi recuperado do repositório, sem alteração de seu conteúdo. Nenhuma bateria adicional maciça.
- Migração 047 completa seis níveis de armazém, mantendo as capacidades anteriores (500/3.000/6.500/12.000) e ampliando V/VI para 24.000/48.000, custo calibrado inicial 8.000/16.000 madeira, construção 4/8 horas, sem acrescentar carroças. Proteção aprovada 10/20/35/50/65/80%.
- Metadados de selo e covardia nos chats e rankings, geração congelada nos resultados e Crônicas, selo no perfil próprio, Diário com contagens factuais da conduta, poder de honra no mapa/Reino e indicação pública de escudo sem tempo restante no mapa. Sem bônus comportamental nem nova moeda.
- Protocolo do cliente passa a 7; banco continua em 6 enquanto não for publicada a nova versão. A ativação militar não ocorre automaticamente. A Sentinela gera alertas de revisão, sem punição automática; correção de fraudes confirmadas ainda exige intervenção administrativa. Não habilitar a Égide e o Selo da Ruína legados sem uma regra aprovada para o novo motor, nem criar pagamento real nesta publicação.
- As artes antropomórficas definitivas serão incorporadas quando fornecidas pelo responsável; os nomes dos povos e IDs continuam compatíveis.

## Sequência de publicação (somente após autorização)
1. Verificar novamente a versão/flags, saúde do banco e regras de acesso. Confirmar recuperação/backup utilizável de acordo com a política do responsável. A reconstrução estrutural não substitui backup de dados.
2. Colocar Vigília em preparação, avisar jogadores, depois manutenção. Aguardar atividades em curso e preservar sessões/rascunhos.
3. Aplicar 033–047 no Supabase em ordem, com registro individual de cada resultado; manter `wealth.rules.war=false` e `military_enabled=false`. Não reexecutar migração já registrada.
4. Publicar cliente homologado pelo ramo principal na Vercel. Confirmar build e carregar versão 7; em manutenção, elevar o intervalo de protocolo do servidor para 7. Não modificar o estado de usuários para permitir clientes antigos.
5. Retornar Vigília a live, confirmar relógio, autenticação, saldo, catálogo oficial em Áureos, escudos, armazém, Códice e pontos militares com combate ainda desligado. Mercado entre jogadores e dinheiro real permanecem desligados.
6. Com Mercado interno comprovadamente funcional, executar uma única ativação controlada: `select wealth.military_configure(true);` e confirmar worker de cinco segundos, flag militar, primeira declaração/resultado e ausência de erros. Manter motor legado desabilitado.
7. Se houver falha antes da ativação, manter guerra desligada e retornar manutenção; após ativação, não apagar confrontos nem patrimônio. Finalizar preparações antes de desativação e aplicar correção dirigida. Acompanhar alertas e ajustar balanceamento pela prática.
