# Era dos Conflitos — A3.2 (produção e garimpo de recargas)
Base: laboratório A3.1 784bb34bd36543d1f1ea57cccca9ee2bc631ae83.
Estado: desenvolvimento isolado, migração 036 não aplicada ao Supabase real.

- Tempos base provisórios: fabricação 5 minutos por nível de raridade (até 30 min; decoração sem nível 5 min); habitat II/III/IV 60/120/240 min; armazém II/III/IV 30/60/120 min; defesa I–IV 10/20/30/40 min. A mesma tabela alimenta servidor e interface.
- Materiais exigidos descontados no início; produto ou estrutura somente disponível no fim. Um trabalho por item ou estrutura de cada vez, trabalhos distintos em paralelo. Desmontagem e instalação continuam instantâneas. Sem novos limites de atividades, sem mudar poder ou receitas.
- Acelerador de Produção de 10/30/60/180 min por 50/120/200/500 Áureos, 1,5× de velocidade em todas as produções ativas e iniciadas durante o efeito. Acumula duração, não intensidade. Coleta permanece independente. O jogador pode ver a duração base, cronômetro global e trabalhos pendentes na Forja e no Meu Habitat.
- Fila privada com RLS e sem acesso direto pelo cliente. RPC verifica PIN, titularidade, revisão; utiliza o mesmo lock e processamento de rotas/Corvo/cron. Trabalhos vencidos entregues uma única vez, inclusive offline, sem polling por segundo. Autônomos usam mesmas receitas e durações e não recebem acelerador; equipam/armam somente após conclusão.
- Garimpo complementar: uma chance única por expedição validada, mantendo as faixas já existentes para escudos. Probabilidades provisórias de recarga 1/2/5: 3% / 0,5% / 0,1%, expectativa máxima de 0,45 carga por dez expedições. Sem prêmio duplicado no ledger. Ajustar com a economia real.
- Verificação enxuta: sete testes (dois novos, cinco regressões) aprovados em PGlite/JSDOM. Não equivale à homologação integral com autenticação, dados e cron reais.
- Nenhuma mudança no ambiente publicado, nenhuma guerra ou pagamento ativado.
