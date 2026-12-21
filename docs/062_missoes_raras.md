# Missões Raras — especificação e implementação

As seis missões narrativas existentes mantêm IDs, títulos, calendário e histórico.
A nova etapa interativa substitui a resposta escrita como único requisito; o Arauto
explica a prova antes de qualquer contagem. O relógio da prova começa por ação explícita.
Não há bônus pago, repetição oficial nem perda de relíquias já obtidas.

| ID | Dia de vida | Idade | Prova | Tempo |
|---|---:|---:|---|---:|
| r1 | 10 | 19 | Lâmina e Calma: identificar a runa-alvo entre 12 similares em anel rotativo, sete acertos; acelera a cada acerto, erro −3 s | 30 s |
| r2 | 18 | 27 | Memória Ancestral: memorizar 5 e 7 símbolos (4 e 5 s de exibição), reproduzir ordem em conjunto de 12, erro −3 s e avança | 60 s |
| r3 | 28 | 37 | Selo Fragmentado: reconstruir selo com 9 fragmentos corretos entre 24, incluindo rotações e distratores | 60 s |
| r4 | 40 | 49 | Labirinto do Destino: escolher trajeto em labirinto com armadilhas, portais, chaves e limite de movimentos | 75 s |
| r5 | 48 | 57 | Confronto Estratégico: guardião por turnos, energia, ataque, defesa, contra-ataque e poder especial; interpretar sinais do rival | 90 s |
| r6 | 56 | 65 | Julgamento da Existência: dedução e associação de seis entidades, relíquias e territórios, com solução única | 120 s |

R1: 0–3 acertos falha; 4–5 conclusão; 6 excelência; 7 triunfo.
R2: 0–6 falha; 7–9 conclusão; 10–11 excelência; 12 triunfo.
R3: 6/8/9 acertos; R4: saída em até 22 movimentos, excelência até 15, triunfo até 10 sem armadilha; R5: vitória com pelo menos 1/5/10 pontos de vida; R6: 8/10/12 associações. Esses limiares podem ser ajustados após observação de partidas reais.
Manter tempo razoável, clareza do objetivo, alternativas visualmente distinguíveis
e dificuldade crescente sem tornar a última impossível.

## Integração técnica implementada

- Hoje `public.save_world` confere o calendário de `completedRare`, mas não prova
  vitória num desafio. `wealth.chronicle_rewards` paga automaticamente 10/15/20/25/30/35
  Áureos ao detectar o novo ID. Não aceitar resultado declarado pelo cliente.
- Criar armazenamento privado de tentativas por crônica, era e missão, com
  chave única, estado terminal e prazo servidor; RPC autenticada, PIN e bloqueio
  militar conforme as demais atividades. Servidor sorteia e valida ações,
  penalidades e sequência, sem expor solução privada; reconexão não reinicia prazo.
- Atualizar o guarda de `save_world` e os contratos de recompensa de forma
  coordenada. A recompensa é idempotente por missão e o servidor deriva o
  resultado; preservar títulos, relíquias, progresso antigo e não pagar duplicado.
- Disponibilidade oficial: 24 horas no aniversário correspondente. Tratar
  explicitamente elegibilidade legada para quem já passou da idade na ativação,
  sem apagar completadas nem invalidar a gravação normal de uma conta antiga.
- Separar convocação/explicação, início, prova, conclusão e consequência narrativa.
  Os controles precisam funcionar com toque e teclado. Não exigir arrastar
  quando seleção por toque também resolve o desafio.
- Testar cada limite temporal e faixa de pontuação, perda de conexão, atualização
  concorrente, transição de dia, nova crônica/transcendência, replay, manipulação
  de pontuação, título/recompensa e o comportamento de contas antigas.
- Migração com chave desligada por padrão. Ativação coordenada após implantação do frontend. As contas que já passaram de uma convocação têm uma janela transitória de 24 horas após a ativação (até o fim da Juventude), sem repetir conquistas.
- Recompensas por conclusão/excelência/triunfo: 60%/80%/100% do valor antigo, sem mudança do teto; falha não concede recompensa. A decisão narrativa é armazenada no servidor e exibida no cartão, sem alterar atributos ou economia.
- O servidor impede pontuação declarada, repetições, ações fora do relógio e concessão sem prova; isto não constitui proteção absoluta contra automação de navegador.
- Testes: testes JavaScript existentes e novos, e suite SQL transacional (seis caminhos vitoriosos, expiração, turno obsoleto, resultado terminal, visibilidade de memória, recompensa e guarda de conclusão). Nenhum dado real de jogador é alterado nesses testes.
- Rollback operacional: desativar a abertura com update aeterna_private.rare_release set activated_at=null where singleton; reverter frontend à versão anterior somente de forma coordenada. Não apagar tentativas nem recompensas já concedidas.

A migração 063 separa a implementação elevada em schema dedicado não exposto; a RPC pública usa SECURITY INVOKER. A única função privada acessível aos autenticados é a entrada já protegida por identidade, PIN e regras de atividade.
