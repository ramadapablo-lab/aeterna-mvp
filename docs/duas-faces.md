# As Duas Faces da Existência

“Em Aeterna, as suas escolhas revelam quem você é.”

## Auditoria e entrega

A revisão começou em `45fe3a9` na branch `duas-faces`. A identificação das atividades segue os nomes usados por `part21.js`. A Caçada aos Espectros usa `espectro` e o Chamado dos Ancestrais usa `ancestral`. A tabela inicial da solicitação havia contado três Caçadas e cinco encontros de Chamado e Oráculo.

| Atividade | Registros iniciais | Adicionados | Total |
|---|---:|---:|---:|
| Expedições | 42 | 58 | 100 |
| Diárias escritas | 60 | 0 | 60 |
| Fendas | 7 | 33 | 40 |
| Caçadas | 2 | 28 | 30 |
| Chamado | 3 | 12 | 15 |
| Oráculo | 3 | 12 | 15 |
| Provações | 3 | 37 | 40 |
| Total | 120 | 180 | 300 |

A contagem considera 240 cenas com três escolhas e 60 propostas de escrita. Exclui variantes anteriores à expansão e reencontros. A auditoria encontrou 78 alternativas da expansão sem traço. Foram preenchidas e outras associações foram revistas. O resultado de uma escolha continua separado do traço. Os textos livres não recebem classificação automática.

## Alterações e decisões de design

- `part22-narratives.js` preserva os dados antigos, reserva as variantes repetitivas para compatibilidade e sorteia cenas da expansão com filtro de fase e estilo. O histórico de ciclos anteriores dá preferência às estreias. Há 40 cenas exclusivas e 200 universais entre as de escolha. Sete das 240 são raras. Limite adotado de uma rara por dia de jogo. Com opções comuns disponíveis, o sorteio inclui as raras no conjunto em 6% das tentativas. Uma rara elegível pode fechar o ciclo.
- `part1-expeditions.js` mantém as perguntas diárias em conjuntos de cinco por estilo e maturidade. Mantém o índice anterior no primeiro acesso e avança por dia de participação, inclusive após ausências. Preserva os identificadores de conclusão, as rodadas em andamento e os valores de recompensa.
- `part23-memory.js` reaproveita os dados de memória existentes. Doze histórias de retorno usam personagens, acontecimentos e escolhas próprias. Algumas respondem a atos específicos, como excluir Orla da sociedade. Outras usam a ação recordada e o traço. A reserva considera os lotes em preparação e as sessões ativas. Uma resposta consome a pendência uma única vez. Os reencontros ocupam rodadas normais, sem pontuação extra.
- `part21.js` e `part2-rapture.js` apresentam os resultados das escolhas e usam a reserva em lote. O Diário preserva a frase, as chaves, as barras e a ordenação anteriores.
- `index.html` foi auditado. Permanecem os mesmos limites de fase e o mesmo fluxo de salvamento de `p22` e `p23`. Sem alterações em autenticação, dados reais, esquema, artes ou regras econômicas.

## Verificação

1. `npm test` com Node 24 executou 12 testes, todos aprovados. `tests/duas-faces.test.mjs` cobre sintaxe, contagens, IDs, similaridade de texto, estilos, fases, ações mágicas, ciclos, raridade, Diário, reservas simultâneas, abandono no dia 62 e dados legados. O caso de uma traição entre 50 decisões apresentou 2%. Em `tests/release.test.mjs` o teste de acesso passou a reconhecer a confirmação automática existente e a aguardar a inicialização do jogo. As verificações de persistência usam PostgreSQL local via PGlite.
2. `python tests/browser.py` com Playwright e Chromium em /usr/bin/chromium passou em 390 × 844 com toque emulado e 1366 × 844. Foram exercitados criação local, escrita sem classificação e sem recompensa dupla, rotação das diárias, retomada de expedição após recarga, cargas, Passos, Diário, quatro atividades finais e uma decisão da prova com repetição bloqueada. Sem erros de console ou de página nos dois percursos finais. A primeira execução bloqueou a fonte remota. O teste final fornece a folha de estilos simulada e também simula Supabase.
3. `git diff --check` passou. Houve revisão editorial dos temas e de pares com vocabulário semelhante. A comparação textual não garante que todos os jogadores percebam cada situação como distinta. A validação usou dados fictícios e telas emuladas. Não houve teste com contas reais, dispositivos físicos ou uma existência completa em tempo real.

## Commits de implementação e testes

- `ba4a67d` Expedições.
- `091302b` Fendas, Caçadas, Chamado e Oráculo.
- `cef96c7` Provas.
- `0ab5fac` Traços, maturidade e antirrepetição.
- `e542da7` Reencontros e consequências.
- `a93aecb` Reservas, compatibilidade e prioridade de estreias.
- `48d320f` Testes automatizados e de navegador.

A entrega permanece em revisão na branch de desenvolvimento. Nenhum merge com main ou publicação em produção foi executado.
