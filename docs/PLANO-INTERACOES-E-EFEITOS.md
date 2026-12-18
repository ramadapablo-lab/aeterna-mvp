# Aeterna — plano de apresentação e interações
Status: pronto para aplicação na próxima atualização, sem implantação nesta etapa.

## Padrão visual e de movimento
Manter a identidade escura e dourada, as artes de habitats e estilo próprio do jogo. Movimento deve comunicar consequência, posição e estado; não modificar recompensas, regras, probabilidades, temporizadores ou poder. Priorizar os recursos já disponíveis no jogo.

| Área | Efeito e comportamento | Tempo / frequência |
|---|---|---|
| Navegação principal e abas | Continuidade: indicador da aba ativa e transição breve do conteúdo sem deslocar o layout. Lei de Fitts: alvos amplos, espaçados, foco visível. | 120–180 ms; sem repetir entrada complexa. |
| Botões principais de ação | Antecipação por compressão ao pressionar, exagero moderado e retorno elástico curto. Hover somente em dispositivos com ponteiro; foco e toque equivalentes. | Pressão imediata, retorno 160–220 ms; controles frequentes usam 80–120 ms sem elasticidade. |
| Resposta ao comando / conexão | Limiar de Doherty: sinal visual em até 100 ms quando possível, sem simular sucesso. Pendente discreto, prevenir envio duplo, sucesso apenas após confirmação do servidor, erro com recuperação. | Imediato; se rede lenta, manter indicação funcional, sem espera artificial. |
| Áureos e carteira | Retomar animação +valor ascendendo, dourado, com desaparecimento gradual; contagem suave da carteira confirmada, uma animação por crédito com agregação em caso de vários. Não animar saldo inicial, débitos, sincronizações repetidas nem duplicar créditos previstos. | 550–850 ms; recompensa pequena discreta, especial mais expressiva. |
| Expedições e decisões narrativas | Alternativas surgem em stagger curto na entrada da narrativa, sem atrasar interação; escolha marcada imediatamente; transição contínua para consequência e próxima decisão. Não destacar escolhas morais como certas ou erradas. | 30 ms entre itens, total curto; consulta repetida instantânea. |
| Missões diárias, raras e títulos | Ação secundária: progresso preenchido, ícone ou selo de conclusão suave. Von Restorff: uma recompensa rara ou título novo pode receber brilho momentâneo, nunca permanente. Sem celebrar evento já visto ao reabrir tela. | 180–250 ms; conquista rara 400–600 ms. |
| Pulso de Aeterna e minijogos | Resposta imediata aos toques e escolhas; contorno e microcompressão sem alterar hitbox, tempo de jogo ou posição dos alvos. Efeito discreto na vitória; não usar animações entre ações cronometradas. | 60–120 ms; vitória 300–450 ms. |
| Rotas de coleta / carroças | Continuidade entre disponível, em rota, retorno e coleta; progresso real sem polling adicional; retorno sinalizado com realce curto e indicação textual. Botões principais amplos. | Barras CSS com atualização existente; uma notificação por retorno. |
| Armazém, inventário e forja | Stagger somente em entrada inicial de grupos visíveis; item recebido ou fabricado indicado discretamente; quantidade muda de forma estável; foco e índice de rolagem preservados ao atualizar. Sem animar cada célula a cada sincronização. | 100–180 ms; sucesso 250–400 ms. |
| Habitat | Transição suave das decorações e mudanças confirmadas. Evolução de nível: revelação da arte que já existe e brilho restrito, sem bloqueio de navegação, sem exibir recompensa falsa. Sem parallax contínuo nem novas imagens. | 250 ms; evolução 650–900 ms uma única vez. |
| Mapa Global | Realce claro do jogador selecionado, expansão discreta do card público, manter posição/zoom ao navegar e fechar. Marcadores e alvos de toque espaçosos. | 140–200 ms. |
| Corvo | Antecipação ao enviar, sinal de retorno e abertura suave do card; fechar por botão explícito, voltar ou sair; registro por 24h e aviso conforme regras vigentes. Não revelar dados de espionagem antes do servidor autorizar. | 150–220 ms; um realce no retorno. |
| Mercado / carteira real | Navegação e confirmação claras, preço em Áureos e reais quando aplicável. Nenhum efeito de escassez artificial, urgência ou pressão por compra. Confirmar compras e exibir resultado real; não usar confete em gasto. | 100–180 ms, feedback imediato. |
| Arrebatamento e transcendência | Exagero e antecipação mais presentes apenas em conquistas relevantes, sequência breve e contínua de mudança de fase. Permitir ignorar animação; não bloquear ação nem modificar janela de disponibilidade. | 500–900 ms, uma vez por evento. |
| Alertas do Arauto | Entrada e saída suave, ação secundária para ícones e status, Von Restorff apenas em acontecimentos relevantes. Sem pulsos infinitos, avisos críticos persistem até ação adequada. | 150–220 ms, agrupar avisos repetidos. |

## Aplicação técnica
- CSS compartilhado com tokens de duração, easing e escala; transform/opacity preferenciais, sem animar dimensões ou provocar reflow. Exceção: progresso leve sem reprocessamento excessivo.
- Sem dependências externas, canvas de partículas, animações em loop, vídeos adicionais ou novas requisições para efeitos. Reaproveitar DOM, arte, ícones e eventos existentes. No máximo uma animação de saldo agrupada, remover elemento após terminar.
- Não adicionar tarefas permanentes ou polling; nenhuma alteração de regra/persistência para efeitos. Suspender efeitos quando aba indisponível e quando preferir movimento reduzido; manter status legível.
- Frequência: navegação e atividades repetitivas recebem tratamento mínimo; primeira abertura e recompensas inéditas recebem destaque contextual. Não medir frequência com analytics novo.
- Acessibilidade: foco visível, alvos preferencialmente 44×44 CSS px em toque, espaçamento suficiente, contraste e status por texto além de cor; respeitar teclado e prefers-reduced-motion. Não deslocar hitboxes nem impedir leitura.
- Validar apenas integração essencial: confirmação real das ações, créditos sem duplicação, tela móvel sem toque acidental, navegação/scroll preservados e modo reduzido. Nenhum backup ou teste redundante.
