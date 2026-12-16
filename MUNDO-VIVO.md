# Crônicas de Aeterna · Um Mundo Vivo

Versão de revisão em `mundo-vivo`. A base é `3eab9c0` de `duas-faces`. Ela contém os 21 commits posteriores à `main` auditada em `68a4c38`. Sem merge ou alterações no banco de produção.

## O que muda

| Regra | Versão publicada | Mundo Vivo |
|---|---|---|
| Ciclo | Contador global de 63 dias e progresso individual | 62 dias globais, sem dia de espera |
| Infância | 1–10 | 1–5 |
| Juventude | 11–25 | 6–20 |
| Maioridade | 26–40 | 21–44 |
| Limiar | 41–55 | 45–59 |
| Arrebatamento | 56–62 | 60–62 |
| Missões raras | 15, 22, 31, 38, 46, 53 | 10, 18, 28, 40, 48, 56 |
| Cargas iniciais e máximas | 3 | 10 |
| Recarga | 15 min | 7 min, até 4 min com Vitalidade |
| Expedições por dia e por Era completa | 7 e 385 | 10 e 590 |
| Passos por expedição antes de bônus | 12, 18, 24 | 9, 14, 19 |
| Base somada das provações | 1.540 em sete | 1.540 em três, com 470, 500 e 570 |
| Saques | Suspensos, texto indicava 6 h de escudo | 3 solo e 4 em equipe por dia, 30 min após uma resolução válida |

O relógio mantém a origem de 13/12/2026 às 00h UTC. A primeira troca é em 14/12 às 10h UTC, 7h de Brasília. O banco calcula a Era a partir da origem. O cliente interpola o tempo do servidor com relógio monotônico e sincroniza ao retomar a aba. Datas de nascimento, inventários e pontuações existentes não são reescritos na migração. O cadastro tardio entra no dia vigente. As quatro existências encontradas estavam nos dias individuais 1–2, na versão 2, sem expedições abertas. Mantive a proteção original delas até completarem dez dias pelo calendário de criação. Durante a extensão, não podem atacar. A conversão adiciona as sete vagas novas uma vez, mantém o consumo e não reinicia uma missão.

A cada cinco minutos o agendador verifica se há ciclos por fechar, também na virada das 7h. As operações de jogo conferem atrasos. A transação bloqueia a linha de controle, registra os ciclos inclusive vazios, classifica por Passos e grava uma cópia completa por dono e Era. Só então desvincula a linha encerrada do índice único de crônica ativa. A propriedade original permanece em `aeterna_private.finalists`. Não há criação automática nem transporte automático de bens para uma nova existência. O Baú mostra a classificação histórica. A consulta pública do jogo usa uma seleção restrita dos campos históricos.

Amaravati requer 19.500 Passos, 280 expedições concluídas, 40 saques vencidos, quatro missões raras distintas, um título e as três provações. Encontros raros do Diário não entram nessa soma. As missões permanecem disponíveis desde o dia de abertura até o fim do dia 59. O Julgamento da Existência prioriza o traço dominante sem pontuar sua moralidade. A Última Provação inclui uma decisão por estilo. O Selo de Amaravati fecha a jornada diante de Ravena. Cada prova mantém as 12 etapas temporizadas, os juramentos e as faixas de rendimento. A prova sem resposta não dá crédito.

A Crônica dos Conflitos usa os registros efetivamente disputados. Exibe os últimos 20, saldo, totais e tempo de proteção. A consulta é limitada aos participantes. A equipe exige convite mútuo e um aliado ativo nos últimos cinco minutos. Cada participante escolhe até três parceiros. A ação usa a cota e o saldo de quem inicia. A regra de defesa transfere até 45 Passos no solo ou 30 em equipe. O aliado defendido recebe uma hora adicional de cobertura. A antiga descrição de Sintonia de cinco Passos por dia não tinha implementação na versão com alianças suspensas e não entra no cálculo.

Decisões de equilíbrio para substituir a suspensão anterior — vitória base de 65% no solo, mais 2 pontos percentuais por unidade de Fúria, ou 70% em equipe. Guardião reduz a perda em equipe em cinco Passos por unidade, respeitando o piso de 80. São necessários 80 Passos disponíveis no alvo. O prêmio de 80–160 é limitado ao saldo. Para reduzir a troca artificial de vitórias, há uma disputa por par ao dia, nos dois sentidos. O banco usa identificador único, trava os dois participantes em ordem estável e rejeita um alvo protegido. O registro novo não substitui um escudo maior. Contas distintas da mesma pessoa não podem ser identificadas com certeza.

O resumo do Diário é local, sem API externa, com os 16 traços efetivamente adquiridos e a distribuição original. O compartilhamento é privado por padrão e revogável. Só contagens numéricas das chaves permitidas são consultáveis após consentimento. A frase oficial acompanha o resumo. Os novos efeitos usam CSS, respeitam movimento reduzido, pausam em segundo plano e não concedem recursos.

## Projeções com dados fictícios

| Perfil | Expedições antes → depois | Passos antes | Novos sem conflitos | Vitórias estimadas | Novos com conflitos |
|---|---:|---:|---:|---:|---:|
| Casual | 84 → 90 | 3.621 | 3.319 | 9 | 4.174 |
| Regular | 300 → 318 | 12.944 | 11.068 | 47 | 15.583 |
| Dedicado | 385 → 472 | 17.777 | 16.290 | 105 | 26.325 |
| Integral | 385 → 590 | 23.474 | 23.852 | 256 | 50.057 |

Cálculo reproduzível com `node --test tests/economia.mjs`. Respectivamente, os cenários usam presença de 50%, 90%, 100% e 100%, com 3, 6, 8 e 10 expedições por dia ativo, limitadas pela versão. Incluem 1, 2, 3 e 4 coletas de oito Passos, escrita em 50%, 90%, 100% e 100% dos dias ativos, 2, 4, 6 e 6 raras, Sabedoria de 0 a 3 e valor esperado de até dois ecos de oito Passos por dia. Usam rendimento padrão, exceto o integral, com teto. Consideram uma prova no casual e todas nos demais, mais 30, 110, 200 ou 440 Passos de atividades por dia final participado.

Os cenários usam 0,5, 1,5, 3 e 3 saques solo por dia elegível de presença. O integral também usa quatro em equipe. O modelo usa 120 por vitória e deduz as contrapartidas das derrotas. Exclui perdas por ataques recebidos, Fúria, Guardião e bônus opcionais de família, juramento, aniversário e pioneiro. Os valores com conflitos são otimistas e dependem de oponentes elegíveis com saldo suficiente. Não são previsões de todos os jogadores simultaneamente. Os saques redistribuem recursos. Com apenas quatro personagens, sete adversários diários são inviáveis. O cenário integral é um limite de participação com população maior. O jogador regular alcança a meta de expedições, mas ainda precisa de 3.917 Passos no cenário simulado.

## Arquivos e testes

- `index.html`, `mundo-vivo.js`, `mundo-ui.js`, `mundo-vivo.css` — calendário, navegação, controles de conflitos, efeitos e histórico.
- `part1-expeditions.js`, `part2-rapture.js`, `part21.js`, `part22-narratives.js`, `part23-memory.js` — equilíbrio, fases, orientação, provações e personalidade. Os 300 enredos e opções foram preservados.
- `supabase/migrations/008_mundo.sql`, `009_conflitos.sql`, `010_equilibrio.sql` e `011_cron.sql` — arquivo, gravação versionada, conflitos, privacidade, Sentinela, eventos e agendamento.
- `tests/duas-faces.test.mjs`, `release.test.mjs`, `world.test.mjs`, `economia.mjs` e `browser.py` — cobertura nova ou ajustada. As suítes anteriores de PIN e Reino também foram executadas.

Foram aprovados os 16 testes de `npm test`, `python tests/browser.py` e `python tests/pin-browser.py` em Chromium com 390 e 1.366 px. O teste de interface cobre retomada de expedição v2, temporizadores, Vitalidade, limites, troca de fases, raras, personalidade, animações e console. Não houve medição de FPS em aparelhos físicos. Autenticação e entrega de e-mail usam sessões e respostas fictícias.

Em PostgreSQL 17 local descartável com pg_cron, execute na ordem `psql -Xqf tests/cluster.sql`, `python tests/concurrency.py` e `python tests/world-browser.py`. Os testes pressupõem um cluster vazio com a extensão instalada em postgres e socket privado em /tmp. Nunca execute esses arquivos no Supabase do jogo. As 11 migrações foram exercitadas desde o esquema de teste. Duas conexões simultâneas disputaram um alvo e somente uma resolveu o conflito. O teste acelerou o job para dois segundos e confirmou recuperação sem login, classificações preservadas e nenhuma criação automática. O Chromium acessou as funções SQL com uma sessão fictícia liberada por PIN. Os testes de provação aceleram o fim dos temporizadores no banco descartável.

## Implantação após autorização

1. Criar cópia segura do banco e testar a restauração. Validar a data da Era, os jogadores ativos e as migrações 001–007 no destino. Se houver progresso diferente do auditado, reavaliar a conversão antes da mudança.
2. Usar homologação isolada com PostgreSQL, Auth e pg_cron. Configurar os endereços e chaves públicas de homologação em `acesso.js` e `index.html` e as variáveis privadas equivalentes nas funções da Vercel. O código da branch conserva a configuração original. Uma prévia automática conectada ao projeto real não é um ambiente de testes.
3. Reservar uma janela curta sem novas gravações. Aplicar apenas 008, 009, 010 e 011 em ordem. A 008 revoga a gravação antiga para clientes autenticados. Conferir `cron.job`, permissões, RLS, PIN e o retorno de `world_clock()`. O pg_cron já estava instalado no projeto consultado.
4. Publicar a interface da mesma revisão na Vercel somente após aprovação, solicitar recarga das abas antigas e conferir registros, alertas e histórico do job. Não é necessário merge na main.

## Reversão

Suspender escritas e o job com `select cron.unschedule('aeterna-world')`. Preservar uma cópia do estado novo. Antes de qualquer gravação nova ou fechamento de Era, restaurar as definições anteriores de `asc_scan`, `realm_phase`, `record_realm_event` e `recent_realm_events` a partir de 002 e 007 com CREATE OR REPLACE. Revogar a execução das RPCs novas para authenticated, reabilitar a gravação antiga com `grant execute on function public.save_chronicle(jsonb,timestamptz) to authenticated` e voltar ao deploy de `3eab9c0`. Manter as tabelas adicionais privadas.

Depois de gravações ou viradas, uma simples troca de frontend pode causar regressão. Manter o banco protegido, restaurar a cópia em instância separada e reconciliar versões, conflitos e propriedade a partir do arquivo por Era antes de reabrir. Nunca sobrescrever a base ativa com um backup antigo ou reatribuir proprietários em massa. A reversão em produção não foi executada.

## Revisões

- `068344d` integra calendário, arquivo, provações e validações de progresso.
- `dc41dc5` conecta saques, escudos, personalidade, interface e efeitos.
- `39ec5ab` adiciona integração, concorrência, navegador e economia.
- `72d3282` confirma a cota completa na base isolada, o bloqueio da 11ª tentativa e um único efeito visual após 20 recompensas consecutivas.
