# Aeterna · A Era das Riquezas

Candidata de desenvolvimento em `era-das-riquezas`, derivada da main `da662cc6ed3ddcdf69a8f71dccf25a19c604fd58`. Código até `3a3b33e01962e4efc093398ef930a8c4402f8d54`. A publicação é restrita à branch no GitHub. A configuração git.deploymentEnabled da Vercel exclui esta branch. Não foram solicitados deploy, merge, backup, migrações oficiais nem acesso a dados reais. Os testes usaram apenas bases descartáveis locais.

## Estado dos módulos

- **Alicerces.** Seis rotas manuais com distribuição livre, prazos e rendimentos da ordem. A primeira carroça consome uma vaga, sem combustível ou limite diário. Capacidades totais 500/1.500/4.000/10.000 e frotas 4/5/6/6. Excedente pendente separado por material, transferido quando surge espaço. Cinco categorias e dez materiais exclusivos. A chave exclusive_sources aceita por material uma rota existente e unidades por carroça do próprio povo, inicialmente vazia.
- **Territórios.** Inventário → Rotas de Coleta → Territórios. Mapa SVG global com Amaravati central, dez vistas territoriais geradas pelo mesmo componente e habitats visitáveis. Quatro níveis opcionais, 8/12/18/24 espaços. Colocação, troca, substituição e retirada. Armazém e defesas independentes. Cenas e ícones ainda provisórios.
- **Forja.** Seis cores de raridade, quatro espaços, 24 peças universais e 240 variantes de povo. Receitas em wealth.catalog. Ofensivo, movimento, defensivo e essência afetam componentes do cálculo de invasão. Nenhum novo poder mágico. Equipamentos ocupados ou reservados não podem ser vendidos ou desmontados. Recuperação provisória de 40% por material universal arredondada para baixo. Quatro contrapesos com quatro graus, dois espaços fixos, sem duplicação. Só a parcela de habilidade admite redução.
- **Corvos e Ruína.** Quatro defesas de quatro níveis, duas ativas. Três aves com viagem de dez segundos, recarga individual de vinte minutos após chegada e um voo por vez. Aviso limitado no servidor, atalho para consumíveis e som opcional. Relatório datado da chegada, resolvido por ordem de prazo antes da próxima alteração. O Manto oculta o relatório. A Câmara desconta a parte protegida. Invasão separada do duelo anterior, sem retirada de Passos. Considera dia global, aliados, proteções, anos, estilo, runas, equipamento e estruturas. Saque e destruição juntos limitados a 90% por material exposto. Transporte limitado pelo espaço livre. Proteção de duas horas em vitória. Não há prêmio não armazenável presumido. A configuração victory_rewards começa vazia.
- **Mercado.** Preço unitário em Áureos inteiros, carteira com duas casas decimais. Imposto de 5% somente sobre a venda, 48 horas, 5/10/15/20 anúncios. Itens continuam no estoque com reserva lógica. A invasão reduz a reserva quando o estoque livre não cobre a perda. Validação de titularidade, Era, revisão, saldo, capacidade e quantidade. Uma trava transacional para a economia e bloqueio da oferta serializam compras. Não há geração de Áureos. Autônomos podem defender e anunciar estoque próprio obtido por viagens reais, sem iniciar conflitos ou escrever mensagens.
- **Loja.** Catálogo com os dois escudos, Manto, Selo, Égide, dois aceleradores, decoração e aspecto cosmético. O Selo concede duas ativações. Armá-lo encerra a Égide do atacante. Reutilização contra o alvo após 24 h. Égide de 12 h ou seis ataques, sem impedir saque normal. Um acelerador por envio. Não há cobrança financeira nem venda de progresso.
- **Voz.** Canal global, 250 caracteres, intervalo de cinco segundos, últimas 50 mensagens, sete dias, bloqueio de links e filtro lexical, denúncia, silenciamento local à conta, ocultação e suspensão administrativa. Sem mídia ou IA. Durante a Infância, o acesso ao chat fica bloqueado. A publicação Realtime, quando existente, transmite sinais sujeitos a RLS. O conteúdo passa pela RPC. Sem novas consultas periódicas pelo navegador.
- **Natureza dos Dez.** Importador exige 40 grupos de 50 com quatro escolhas distintas e traços existentes. O catálogo vazio mantém as narrativas anteriores. O sorteio futuro preserva memórias e eventos raros e usa o registro de escolhas e Diário existente. As 2.000 narrativas ainda não foram fornecidas.
- **Ajustes.** Recarga base de expedição de dez minutos, com Vitalidade até três minutos de redução, sem reiniciar o prazo corrente. A caixa permite excluir uma mensagem ou todas com confirmação, sem apagar avisos para outros destinatários. Cristais mantém quatro níveis, lados 6/7/8/8, cristais e abismos 4/5/6/7, vidas 3/4/5/6, 60 s, prêmios 5/8/12/16 e escavações 20/22/24/26. Lendário saiu somente desse jogo. Sem reescrita de conquistas.

## Arquivos e decisões

- `020_ajustes.sql` atualiza as funções da 019, caixa e faixa do protocolo 5. `021_riquezas.sql` cria o esquema privado wealth, regras, catálogo, estoques, viagens, fabricação e comércio. `022_reino.sql` contém espionagem, combate, mensagens e sinais. `023_riquezas_api.sql` reúne acesso via public.riches, world_clock, Vigília e processamento offline. Todos em supabase/migrations. A ordem pressupõe a versão 019 sem modificações locais nas funções substituídas por texto.
- Os estados são vinculados à Era e à crônica. Cada operação exige PIN e Vigília. Requisições mutáveis incluem a revisão do jogador. RLS, esquema privado e ACLs limitam acesso direto. Não são enviados os estoques de visitantes. Os retornos do mercado e dos mapas são completos para a escala inicial de cem usuários.
- As viagens vencem pelo relógio do servidor. A resolução ocorre na próxima operação ou pelo mesmo agendamento aeterna-world de cinco minutos. Sem nova agenda. Se o comando existente diferir do esperado, a associação é ignorada e deve ser conferida antes da liberação. O depósito físico offline pode ocorrer até o próximo ciclo. Falhas da rotina auxiliar emitem aviso sem invalidar a virada da Era.
- Interface em index.html, riquezas.js, riquezas.css, riqueza-assets.js, natureza.js, mundo-vivo.js, vigilia.js, atividades.js, legados.js, part1-expeditions.js, part21.js e part22-narratives.js. vercel.json restringe os previews e .vercelignore exclui ferramentas locais.

## Entrega de arte e textos

A [pasta indicada](https://drive.google.com/drive/folders/187tcUDhxC6FM7Z59fRG9N7t72xZ5hTNX) retornou zero arquivos na consulta. Nenhum compartilhamento foi alterado. O cliente não consulta o Drive. Usar uma pasta local sincronizada e executar `python scripts/importar-riquezas.py PASTA` com ImageMagick convert instalado na máquina de preparação. Aceita PNG, JPG, JPEG e WebP, corrige orientação, limita a 1920 × 1920, remove metadados e gera WebP qualidade 83. Nomes repetidos são ignorados e ausências listadas.

Sob `assets/riquezas/`, carregar sob demanda conforme riqueza-assets.js.

| Categoria | Nomes |
|---|---|
| Habitats | habitats/{povo}/{povo}_nivel_01.webp até _04.webp |
| Mapas | mapas/global.webp e mapas/{povo}.webp |
| Materiais | recursos/{wood,rock,iron,crystal,dust,shard}.webp e recursos/rare_{povo}.webp |
| Equipamentos | equipamentos/{attack,defense,speed,focus}_{1…6}.webp e variantes com _{povo} antes da extensão |
| Contrapesos | equipamentos/{silence,eye,fracture,veil}{1…4}.webp |
| Estruturas | defesas/{1…4}_0{1…4}.webp e armazens/nivel_0{1…4}.webp |
| Objetos | decoracoes/{arch,garden,fountain}.webp, aspectos/aspect.webp e reliquias/relic.webp |
| Consumíveis | consumiveis/{small,large,aegis,seal,cloak,wind,breath}.webp |

Povos em ordem de catálogo — alvor, nyxel, ametis, solis, zefiro, florael, coralim, rosalia, aquaris, rubion. O importador automático por nome cobre os 40 habitats. Os demais WebP vão diretamente aos caminhos da tabela.

Para o texto aprovado, executar `python scripts/importar-riquezas.py --narrativas arquivo.json`. O arquivo é uma lista com people, phase (1 a 4), prompt e choices. Cada escolha contém label, text, quality (0, 1 ou 2) e trait com a chave interna de part23-memory.js. Identificadores são gerados na ordem do grupo. Manter a ordem estável após aprovação. A validação estrutural não substitui a revisão do Códice.

## Evidências em laboratório

- PostgreSQL 17 local sem TCP e com crons desligados. Migrações verificadas sobre a base local. tests/riquezas.sql verificou capacidade, excedente, depósito único, acelerador, fabricação, reserva, desmontagem, saldo, imposto, limite de transporte, perda de estoque anunciado, Câmara, Selo, escudo, Manto durante viagem, chat e bloqueio em manutenção. Matriz fictícia usada só em transação revertida.
- tests/riquezas-concorrencia.py usou dois compradores e uma unidade. Uma única venda, uma unidade preservada e um Áureo de imposto em vinte. tests/riquezas-extra.sql verificou produção exclusiva configurada e anúncio por Autônomo sem emissão de moeda. tests/riquezas-caixa.sql confirmou isolamento de destinatários. tests/riquezas-alertas.sql comprovou denúncia, silenciamento, autorização de moderador e dois voos com um alerta após correção da janela atômica.
- Chromium, GoTrue e PostgREST locais via tests/legados.py com RIQUEZAS=1 verificaram dez minutos, quatro carroças iniciais e três após o envio, sete telas em 360 e 1280 pixels. ABISMOS=1 verificou os quatro prêmios, recargas e repetição. Três testes Node direcionados de níveis, pistas e dedução passaram. tests/riquezas-importacao.py verificou conversão, nomes duplicados, ausências e rejeição de textos incompletos.
- Não houve validação de entrega Realtime entre dispositivos, disparo efetivo do cron hospedado, teste de carga com cem pessoas, homologação artística ou importação das narrativas definitivas. Testes de navegador precederam os últimos ajustes de sinalização. O filtro lexical é básico e não garante detecção de toda evasão. A trava econômica global simplifica a integridade e pode limitar vazão. A revisão evita reenvios e autocompras, sem comprovar identidade entre contas distintas.

## Pendências e liberação

Todos os módulos novos ficam fechados por padrão em wealth.rules. Aprovar custos, raridades, efeitos, preços, emissão inicial e fontes de Áureos, recursos exclusivos, elegibilidade entre Eras, prêmios não materiais, atividade e precificação dos Autônomos, proteção de menores e moderação. As opções count_losses e cancel_seal são provisórias. Hoje contam derrotas defensivas e tentativas repelidas e a ativação inversa desarma o Selo sem gastar seu uso. Nenhuma moeda real está habilitada.

Não foi encontrada matriz de fraqueza de estilos na base da main. docs/escopo-lancamento.md registra retirada da ressonância elemental. A chave weakness está vazia. Sem matriz aprovada, equipar contrapesos e resolver invasões fica bloqueado. Validar a fórmula de atributos e habilidade antes de ativar war. A estrutura global, chat e mercado dependem de aprovação separada. O histórico e as regras de duelo anteriores permanecem independentes.

### Procedimento futuro, ainda não executado

1. Receber arte, narrativas e decisões. Validar importações, revisar diferenças da main e obter autorização expressa. Homologar em ambiente isolado com Realtime, publicação, permissões, relógio e agendas da versão de destino.
2. Usar a Vigília para preparação e drenagem. Manter o Reino em manutenção. Fazer backup atualizado e verificar recuperação antes de qualquer migração oficial. Guardar funções da versão anterior, permissões, faixa de protocolo, comando do cron, estado das carteiras e versão da Vercel.
3. Aplicar 020 a 023 em ordem, sob manutenção. Conferir o vínculo da agenda, RLS, publication e compatibilidade do protocolo 5. Publicar o cliente em conjunto, conferir saldos, autenticação, operações em andamento e calendário. Ativar apenas módulos aprovados e reabrir após as verificações.
4. Em erro, reverter a transação em curso e manter a barreira. Desativar os indicadores de wealth.rules, restabelecer comando original, funções e permissões preservadas, protocolo 4 e cliente anterior. Manter registros adicionais privados. Se houver novas operações, reconciliar saldos, prazos e pedidos antes de reabrir. Não restaurar uma cópia antiga sobre progresso novo.

Commits de desenvolvimento — cd2366d, d4b032f, b69a416, 8756f55, 4a94bd1, c2d24aa e 3a3b33e.
