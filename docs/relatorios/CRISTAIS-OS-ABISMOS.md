# Os Cristais Perdidos · Os Abismos

[Reino publicado e reaberto](https://aeterna-mvp.vercel.app/) em 17 de dezembro de 2026. Branch `cristais-abismos`, produção `da662cc6ed3ddcdf69a8f71dccf25a19c604fd58`, Vercel `dpl_CmXHdW4APh4gKfuZ6hoEcDmww1Mv` em READY.

## Mecânica

Os números substituem as setas e contam cristais restantes entre as oito vizinhas, inclusive diagonais. Toda descoberta atualiza as pistas abertas. Fendas substituem imitações. Duas quedas encerram a partida. Se a primeira escolha contiver uma fenda, ela passa para uma casa reserva livre. Um zero exclui cristais vizinhos, mas não exclui abismos.

A primeira escavação revela dicas adicionais gratuitas. Cada cristal tem uma pista adjacente cujas vizinhas sem cristal estão abertas. Se o número da pista coincide com a quantidade de vizinhas fechadas, todas são cristais. Isso garante um caminho por dedução em até uma escavação inicial mais uma por cristal. As casas de pista e a reserva não recebem abismos na geração. Tanto o treino quanto o servidor seguem essa construção.

| Nível | Lado | Cristais | Abismos | Escavações | Segundos | Passos |
|---|---:|---:|---:|---:|---:|---:|
| Aprendiz |7|4|3|20|60|5|
| Intermediário |8|5|5|22|55|8|
| Avançado |9|6|8|24|50|12|
| Ancestral |10|7|12|26|45|16|
| Lendário |12|8|18|28|40|20|

Cronômetro após Iniciar escavação. Como jogar abre inicialmente e pode ser reaberto. A preferência é local por crônica e navegador. Vitória aguarda 5 minutos e derrota 150 segundos. Treino sem prêmio ou recarga. Nenhuma alteração de mecânica nos outros jogos.

## Testes direcionados

- Duas verificações Node aprovadas com o filtro Abismos em tests/legados.test.mjs. Foram 500 tabuleiros de treino, primeira jogada em todas as posições, resolução por pistas, diagonais, bordas e quedas.
- ABISMOS=1 python tests/legados.py em laboratório com conta fictícia, GoTrue, PostgREST e Chromium. Telas 360 × 740 e 1366 × 820, tutorial inicial e reabertura, cronômetro, treino sem gravação, derrota premiável sem crédito e recarga de derrota. Nos cinco níveis, validação das pistas geradas pelo banco, rejeição de duas quedas, repetição de casa, posição inválida e reenvio de conclusão. Uma vitória por nível somou exatamente 61 Passos no laboratório. Nenhum erro de página observado.
- Não houve partidas com contas reais. Os testes comprovam dedução lógica, sem medir a dificuldade humana. Como na versão anterior, o navegador recebe o tabuleiro e a automação continua possível. O servidor valida a sequência de jogadas e os créditos.

## Implantação e reversão

Vigília em preparação às 16h06min16s UTC, revisão 11. Sem partidas cronometradas ativas no corte. Manutenção na revisão 12 com drenagem e salvaguarda privada abismos_pre_019_reversao_privada. Sem novo backup integral manual nem restauração isolada, conforme autorização. A cópia histórica de 1.790 Passos não cobre o progresso atual. A salvaguarda interna em aeterna_private.rollback_019 tem RLS e acesso direto revogado aos papéis da aplicação. Não protege contra perda da instância.

A migração transacional supabase/migrations/019_abismos.sql alterou os ramos de Cristais de legacy_board e legacy_win. Protocolo 4 para impedir mistura de regras antigas e novas. Conferidos privilégios, sequência válida e segunda queda em tabuleiros sintéticos dos cinco níveis. Comparação interna confirmou crônicas, Legados, Pulsos, calendário, Autônomos e ajustes preservados. HTTP 200 com conteúdo idêntico ao commit para atividades.js, legados.js, legados.css e vigilia.js. Reabertura às 16h07min53s UTC, revisão 14. Consulta posterior confirmou live, Era 1, quatro personagens, 2.330 Passos, 20 Autônomos e quatro agendas ativas.

Para reversão, preparar a Vigília, drenar partidas e entrar em manutenção. Preservar progresso posterior, restaurar as duas definições SQL armazenadas em defs, conferir permissões, voltar ao protocolo 3 e promover a implantação anterior dpl_EtBrBCD4xvpeV1asMQ2thWz16Rn4 em conjunto. Conferir saldos e compatibilidade antes de reabrir. Não substituir crônicas atuais pelo backup histórico. Reversão pós-publicação não executada.
