# Regra aprovada — Relógio individual da existência

O mundo mantém seu calendário próprio. A idade pertence a cada crônica.
Todo novo personagem humano controlado por jogador nasce aos 10 anos (dia de vida 1), em Infância, independentemente da Era ou do dia em que nasceu.
A cada 24 horas completas de vida, acrescenta-se 1 ano. Cada Transcendência reinicia o relógio da nova existência, preservando os benefícios patrimoniais já aprovados.
A proteção infantil, aparência, progressão, bônus de idade, acesso a alianças e PvP, atividades e Arrebatamento são avaliados pela idade individual no servidor. A defesa infantil deve impedir inclusive um adulto que tente atacar. Os jogadores existentes não perdem a idade que já tinham.

| Dias de vida | Idade | Fase |
|---|---|---|
| 1–5 | 10–14 | Infância |
| 6–20 | 15–29 | Juventude |
| 21–44 | 30–53 | Maioridade |
| 45–60 | 54–69 | Limiar |
| 61–63 | 70–72 | Arrebatamento |
| 64 | 73 | Encerramento individual após os 3 dias |

O calendário global continua avançando e pode mudar de Era sem encerrar prematuramente a vida de nenhum personagem. O reset diário de atividades continua independente da idade: não reiniciar cargas só porque ocorreu o aniversário.

## Implementação
A arquitetura atual usa o dia global em regras de combate, carteira, finalistas, proteção, convites, atividades e herança. Além disso, o rollover global arquiva todas as crônicas ativas. Trocar apenas a imagem ou o navegador deixaria esses sistemas inseguros e incoerentes.

Protótipo isolado: tabela privada, data de nascimento definida pelo servidor, cálculo de idade congelado no instante consultado, preservação de idade anterior. Não publicar sozinho. Antes da implantação:
1. Integrar o nascimento e a idade nos RPCs de relógio, criação, salvamento, expedições, raras, runas, títulos, coleta, pulso e provações, mantendo reset diário independente.
2. Verificar idade de atacante e defensor nos comandos de guerra, duelos, convites, Corvo, território e perfil; usar idade de cada participante nos pontos e nas imagens. Autônomos continuam sujeitos às próprias regras, sem Arrebatamento.
3. Separar a virada da Era do encerramento pessoal; preservar referências de habitat, produção, alianças, ranking e patrimônio. Encerramento individual idempotente, registro de finalista e herança mesmo quando a nova existência começa na Era vigente. Não resetar rankings sem decisão específica.
4. Homologar duas crônicas com idades distintas, cruzamento de Era, proteção infantil em ambos os lados do combate, aniversários com sessão aberta, saída de aliança aos 70, Arrebatamento e Transcendência, sem perda de bens.

Nenhuma mudança em produção. Base visual 9 preservada separadamente.

## Etapa de progressão integrada no laboratório
O protótipo `relogio-progressao.sql` conecta a idade do próprio jogador ao relógio, salvamento, expedições/runas (validação já contida no save), recompensas, recarga, Pulso e minijogos. O cliente recebe a próxima virada de idade, separada do reset civil, e mostra a Era global independentemente do dia de vida. Teste real do RPC de criação passou: Era no dia 17 e crônica recém-nascida aos 10 anos, variante feminina persistida, alteração fraudulenta da idade rejeitada, crônica antiga preservada.
Ainda não liberar: regras de aliança e combate dos dois lados, fases públicas, encerramento individual e rollover mundial, herança e eventuais rotinas de verificação/arrebatamento. A regra global antiga ainda existe nesses trechos até a etapa seguinte.

## Etapa militar e social integrada no laboratório
O protótipo `relogio-militar.sql` calcula a idade do atacante e do alvo separadamente; bloqueia ataques e reforços na infância e fora da jornada, restringe duelos conforme a fase e conserva a exceção de duelo solo durante o Arrebatamento. Convites às alianças, chat, Corvo, retratos e pontuação militar também usam a idade individual. O perfil público substitui a idade pelo marco da fase (sem revelar aniversário). Os Autônomos mantêm uma idade operacional própria, limitada ao dia 60. Testes na estrutura de banco reproduzida: ataques e duelos nos dois sentidos, Corvo contra criança, impedimento de ingresso/convite na infância, fases e retratos distintos na mesma Era. Os testes de UI e avatares também passaram.
Próxima etapa indispensável: encerrar a vida individual, retirar da aliança aos 70, manter patrimônio e histórico, adaptar Transcendência e impedir que a mudança de Era encerre as demais crônicas. Ainda não homologado em produção; a integração dessas etapas precisa ser testada antes de publicar.

## Etapa de encerramento individual e Transcendência
O protótipo `relogio-encerramento.sql` torna a chave de reino estável e registra a verdadeira virada global da Era separadamente. O cron existente e o relógio do servidor iniciam a saída individual da aliança após 60 aniversários de 24h (70 anos) e finalizam a crônica após 63 (73 anos), inclusive offline; combates em andamento terminam antes da saída. A nova existência pode nascer no mesmo reino sem perda do identificador patrimonial, estoque, construções, carroças, escudos ou carteira. Preserva a regra de herança de 50% do ataque permanente e 60% da defesa permanente, e registra a geração. As chaves de recompensas usam um prefixo por existência e não apenas por Era. Insígnias, Glória e ranking militar mantêm a identidade da conta conforme a regra vigente. Transcendentes não podem alcançar Divo/Diva. Para a galeria histórica, cada finalista tem data individual de conclusão e a classificação de mérito é calculada entre os finalistas da sua Era de conclusão (sem modificar os rankings militares).
O cenário integrado em banco reproduzido passou: coexistência de idades, mudança global sem encerramento prematuro, sucessão da liderança offline, finalização idempotente, nova criação via RPC aos 10 anos com patrimônio, geração e histórico preservados, e segundo encerramento da mesma conta. Autônomos seguem calendário operacional, sem Arrebatamento nem reset global. A interface evita restaurar um rascunho de uma crônica encerrada e identifica a restrição dos transcendentes.
Próximo: consolidar os quatro protótipos em migração única, revisar os pontos ainda globais e homologar o pacote completo (incluindo acesso com RLS, sessões abertas/cron e compatibilidade com os dados reais). Nenhuma publicação foi realizada.
