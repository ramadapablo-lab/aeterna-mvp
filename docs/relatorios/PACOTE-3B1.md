# Um Mundo Vivo • Pacote 3B.1 — O Reino Desperta

**Situação** — implementação e testes locais na branch [mundo-vivo-pacote-3b](https://github.com/ramadapablo-lab/aeterna-mvp/tree/mundo-vivo-pacote-3b). Produção permanece na base `c5d0142`. Motor inicialmente desativado. A implantação depende de autorização e das condições operacionais abaixo.

[Relatório](https://github.com/ramadapablo-lab/aeterna-mvp/blob/mundo-vivo-pacote-3b/docs/relatorios/PACOTE-3B1.md) · [Revisão testada b4afa5a](https://github.com/ramadapablo-lab/aeterna-mvp/commit/b4afa5aa93530dd78436d6151dc4506521f7e11f) · Banco `7bfffbe` · Interface `9ff8f3b`.

## Resultado

Vinte identidades persistentes, duas por persona e cinco por estilo, integram a classificação atual do Reino. As cartas usam os retratos da fase, distinguem Autônomos de pessoas conectadas e mostram personalidade, idade, nível, Passos, poder, runas equipadas, defesas vencidas e três atividades recentes. A posição considera o próprio jogador. Identidades arquivadas ficam fora dessa ordenação. Nocthar é um Nyxel Arcanista com epíteto narrativo e preferência por Sabedoria e Vitalidade. Começa sem runas, títulos ou Passos, nas mesmas condições dos demais.

Na simulação completa, os saldos variaram de 7.646 a 13.284 Passos. Vaelis realizou 545 expedições, Ignathor 590 e Leonar 489. São resultados de laboratório, sem contribuição de saques nessa medição. O ritmo depende do peso das decisões, horários de descanso, disponibilidade e sorte.

## Arquivos e arquitetura

- `supabase/migrations/015_autonomos.sql` é a única migração nova. A análise de 001, 008 a 014 mostrou que reutilizar diretamente chronicles afetaria propriedade, autenticação, histórico e consagração. As tabelas privadas têm RLS e permissões revogadas para público, anônimos e autenticados.
- `autonomous_agents` mantém identidade AUT-, preferências, cinco pesos comportamentais, estado, limites, equipamento e próxima decisão. `active` permite reduzir a população futuramente. `autonomous_settings` guarda ativação, manutenção, limites, contadores e último erro SQL sem dados pessoais.
- `autonomous_actions` registra a ação por agente e janela de 15 minutos. As runas conquistadas ficam no diário. O estado usado em cada rodada guarda as duas melhores para as preferências fixas. `autonomous_archive` conserva um registro por identidade e Era com estado e diário. O gatilho de era_end faz o arquivamento e reinício dentro da transação do calendário. A memória operacional é limpa a cada virada. O acervo histórico permanece e cresce por Era.
- `autonomos.js`, `index.html`, `mundo-ui.js`, `mundo-vivo.css` e `atlas.js` reutilizam Reino, Arauto, retratos e Modo Deus. A RPC kingdom_profiles substitui world_profiles na consulta da aba Reino, sem outro temporizador. A projeção não entra em salvamentos, convites, lista de contas ou presença humana. O Arauto recebe até dois destaques automáticos recentes entre os eventos do Reino, com janela de 24 horas. Ravena não envia comunicados.
- `tests/agents.py`, `tests/agents.sql`, `tests/agent-defense.sql` e `tests/agents.test.mjs` verificam a implementação. `tests/browser.py` e `tests/release.test.mjs` reconhecem o novo nome da consulta de perfis. Relatórios anteriores preservados.

## Motor, combate e segurança

O job aeterna-agents chama agent_tick a cada 15 minutos. Desativado ou em manutenção, retorna após ler a configuração. O motor trava a execução concorrente e verifica o ciclo, o calendário e a última janela. Seleciona os primeiros vencimentos com desempate por identidade, até quatro candidatos. Um descanso pode consumir uma oportunidade de processamento sem gerar recompensa. Não há recuperação em massa de intervalos perdidos. Erros individuais desfazem a ação, registram o código e adiam a próxima tentativa. Para falhas externas ao processamento individual, consultar também o histórico do pg_cron.

O Modo Deus exige autorização administrativa e PIN no servidor. Permite ativar, pausar, consultar e ajustar de 1 a 4 ações por ciclo e de 1 a 384 por dia. A trava de manutenção cobre somente o motor. O encerramento de Era continua sob responsabilidade do calendário global.

- Coleta em duas etapas. São até quatro sessões diárias com mínimo de 150 segundos, oito Passos no retorno e nenhuma recompensa ao iniciar. O retorno pode demorar mais pelo agendamento.
- Uma missão escrita por dia com 60 respostas pré-escritas por estilo e fase, verificadas pelo validador de texto do jogo. Vale 50 Passos na Infância e 25 depois. Não há geração por IA.
- Até dez expedições por dia, cinco cargas e recarga de dez minutos com Vitalidade até três minutos. De três a seis escolhas cegas, pontuadas depois da decisão. O índice privado reflete os 100 enredos de expedição, fases, estilos, raridade e qualidades. Um teste compara o índice ao banco narrativo. As regras de pontuação, eco, sorteio de runas, raridade e poder foram portadas ao servidor. Não se reproduz o Diário humano completo nem a memória narrativa pessoal. O índice deve acompanhar futuras mudanças do catálogo.
- O resolvedor do saque mantém as regras da 009 e aceita AUT- somente como defensor. O chamador público obtém o dono de auth.uid() e exige PIN. O resolvedor privado não está disponível ao navegador. A proteção infantil, os dias 6–59, saldo mínimo, escudo de 30 minutos, limites, alianças e integridade da transferência seguem as regras humanas. O Autônomo não inicia ataques, não forma equipes e não se torna Divo. Dias 60–62 não têm ações recompensadas. Não há reencarnação ou participação no Arrebatamento.

## Testes e medições

Usou-se uma cópia local descartável de PostgreSQL 17 já migrada até a 014, com pg_cron instalado, sem escuta TCP e com disparo automático desligado. Aplicou-se apenas a 015. O motor foi chamado diretamente para avançar o tempo. Não foram criados usuários nem simulados JWT, PIN ou sessões humanas nesta etapa.

1. `node --test tests/agents.test.mjs tests/duas-faces.test.mjs tests/economia.mjs` passou em 13 de 13. Inclui a regressão das 300 narrativas, catálogo, economia e classificação.
2. `python -u tests/agents.py` exige socket local em /tmp/b1.*, banco postgres e crônica de teste preexistente. Reservar uma cópia descartável com motor e agendador desligados, sem dados reais. O roteiro altera relógio e estado de teste e reinicializa os agentes da cópia. Nunca executar em banco compartilhado.
3. Vinte cadastros após repetir a semente. Uma disputa de duas conexões resultou em quatro ações e zero na concorrente. Repetição na mesma janela sem novo crédito. Passaram pausa, desativação, limites, falha parcial injetada, retomada, tempo mínimo de coleta, regeneração e inventário. Acesso sem autorização recusado.
4. Vinte disputas pelo resolvedor privado em transação descartada com uma crônica de teste preexistente. Dez vitórias defensivas e dez derrotas. Saldos conservados. Ataque automático, ataque fora dos dias permitidos, equipe inválida e nova tentativa durante o escudo foram bloqueados.
5. Chromium em larguras de 390 e 1.366 pixels validou o componente do Reino, as páginas de 15 e 5 perfis, identificação, classificação e retratos de Juventude. Não houve sessão autenticada no navegador.
6. Era acelerada em 11,38 segundos no laboratório, 5.952 janelas, 17.816 ações, 1.582 runas e zero falhas do motor. Foram 7.654 expedições, 1.168 missões e 4.497 pares de início e conclusão de coleta. Foram validados os 20 arquivos de fim de Era, a retomada no dia 1, os saldos, a ausência de ações no Arrebatamento, a exclusão dos finalistas humanos e a igualdade das crônicas antes e depois do teste.

| População no laboratório | Janelas em um dia | Ações | Tempo SQL acumulado | Dados das ações | JSON dos perfis |
|---|---:|---:|---:|---:|---:|
| 20 | 96 | 309 | 203,9 ms | 61.264 bytes | 10.288 bytes |
| 50 | 96 | 317 | 154,8 ms | 44.949 bytes | 23.466 bytes |

A amostra de 50 foi temporária e descartada. O tempo e os bytes dependem da mistura de ações, do cache e do tamanho dos registros. Não se conclui que 50 sejam mais rápidos. Mantido o teto, há 384 ações por dia para ambas as populações, no máximo 19,2 ou 7,68 ações diárias por identidade em média. Cada acionamento pode fazer várias leituras e escritas. As 96 janelas não equivalem a 96 operações internas.

No PostgreSQL local as relações de ações e agentes ocuparam 4.210.688 e 14.303.232 bytes incluindo índices e versões de linha do teste acelerado. O arquivo da Era ocupou 909.312 bytes. Extrapolando essa amostra, cerca de 5,4 MB decimais de arquivo por ano para 20. Para 50, reservar como estimativa conservadora até 13,4 MB anuais pela proporção de identidades, com o mesmo teto de ações. Medir novamente sob carga real. WAL, histórico do cron, tráfego HTTP e manutenção física não estão incluídos.

O novo módulo tem 3.669 bytes, 1.864 em gzip local. Sem novas funções Vercel, bibliotecas, API externa ou serviço pago. Enquanto a aba Reino estiver aberta, a carga adicional aproximada em 300 consultas por hora é 3,1 MB para 20 ou 7,0 MB para 50 antes de compressão, sem contar cabeçalhos. Não se aferiu franquia hospedada.

## Problemas encontrados e limites

O primeiro ensaio deslocou a última janela para o futuro em relação à virada real. Corrigiu-se a origem apenas na cópia de teste. A rotina agora também verifica o intervalo de espera pelo cron de encerramento. Para diminuir regravações de estado, substituiu-se a lista de histórias visitadas por 100 bits e manteve-se o inventário histórico no diário. As preferências fixas permitem comparar cada nova runa com as duas equipadas.

Ficam fora desta entrega ataques autônomos, vingança, desafios do Pulso, novas economias, habitats, loja, reencarnação, redução adaptativa automática e manutenção global. A suíte anterior que cria usuários, reaplica migrações ou simula credenciais foi excluída conforme as restrições. A conexão administrativa positiva via PostgREST, o disparo real do cron, o cliente autenticado de ponta a ponta e a carga hospedada ainda precisam de homologação.

## Implantação futura e reversão

1. Antes da produção, resolver reconciliação de salvamentos pendentes, protocolo de manutenção geral, versões e bloqueio de clientes antigos. Confirmar backup seguro, restauração integral ensaiada e ponto de retorno do frontend. Preservar origem, calendário, funções atuais, permissões e checksums de crônicas.
2. Em homologação autorizada já na 014, aplicar apenas a 015 e confirmar motor desligado, permissões, rota administrativa com credencial legítima, presença, saque e job único. Testar a publicação com frontend vinculado à base isolada. Não usar preview conectado à produção como laboratório.
3. Somente após autorização, abrir a janela, aplicar a 015 uma vez, publicar o frontend compatível, conferir perfis e histórico. Ativar pelo Modo Deus em limites reduzidos e acompanhar falhas e consumo. Aumentar até os tetos definidos apenas após verificação.
4. Para interromper, desativar o motor e marcar manutenção. Em reversão completa, suspender gravações, guardar os dados recentes, desagendar somente aeterna-agents e voltar ao frontend anterior. Restaurar apenas as definições e permissões anteriores de realm_raid e recent_realm_events, revogar as RPCs novas e desassociar o gatilho autonomous_close em transação revisada. Preservar tabelas privadas, arquivos e conflitos já resolvidos. Conferir Era, progressos, proteção e acesso antes de reabrir. Não reaplicar migrações antigas nem sobrescrever progressos com um backup defasado.
