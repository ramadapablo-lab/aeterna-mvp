# Um Mundo Vivo • Implantação do Pacote 3A

Em 16 de dezembro de 2026, a Administração liberou [Crônicas de Aeterna](https://aeterna-mvp.vercel.app/) às 21h53 UTC. O aviso para interromper atividades e sair das sessões foi publicado no jogo às 21h51 UTC. Nenhuma sessão registrou presença nos 90 segundos anteriores à verificação de entrada da migração. A presença não confirma que todas as abas foram fechadas.

## Versões e alteração

- Produção anterior em `4387a42585275d6b573b72ca04a51e7cc451e7dc`, Vercel `dpl_33AjShgXKebMZDnxPZYjBGcmpTd2`.
- Base do Pacote 3A em `a44ad452db08f5b042bc7993117b17cfe3860f1f`. Correção e integração por avanço direto da main até `c5d01424782d624acb94426a21d72e4243ac9802`. Vercel `dpl_jZnZSN2k9BxtqGWdC2uxdNtjYKAh`, estado READY.
- No carregamento de um rascunho v3 da mesma versão da crônica, a expedição iniciada apenas localmente consome uma carga após a redução de capacidade. Quando a nuvem tinha pelo menos cinco cargas, o jogador fica com quatro e inicia a recarga com o bônus equipado. Uma expedição já registrada não sofre nova cobrança.
- Supabase registrou a versão `20261216215255` em uma transação com 012_cargas, 013_pulso e 014_desafios, nessa ordem. A transação verificou presença e consistência das crônicas antes de executar. Não reaplicar os três arquivos.

## Verificações

O teste integrado Chromium e PostgreSQL com dados fictícios reproduziu dez cargas na nuvem e nove no rascunho. A expedição foi salva com quatro de cinco e retomada. O teste também verificou a conclusão, dez saídas diárias, bloqueio da 11ª e as três provações. Passaram os 17 testes Node, os testes de navegador em 390 e 1366 pixels e os ensaios das 30 combinações de minijogo e dificuldade com envios concorrentes. Os desafios cronometrados foram verificados em quatro resoluções.

Em produção, a página inicial, acesso, mundo-vivo.js, part1-expeditions.js, atlas.js, atlas.css e desafios.js responderam HTTP 200 com conteúdo idêntico ao do commit. O banco confirmou recarga de dez minutos, RLS da tabela de atividades, acesso autenticado ao Pulso, bloqueio para anônimos e gerador privado. O agendamento das Eras continuou ativo.

A comparação integral das linhas de crônicas antes e imediatamente depois da publicação foi idêntica, incluindo personagens, inventários, runas, títulos e progresso. A Era permaneceu no dia 4 da Era 1, com origem em 13/12/2026. Nenhuma conta real foi usada para simular uma partida ou efetuar login. As verificações funcionais de escrita foram realizadas em ambiente isolado.

## Recuperação e pendências

As duas cópias cifradas de dados e estrutura foram preservadas fora do Git. Foram verificadas as somas SHA-256, a decifragem e a leitura do conteúdo. A exceção autorizada dispensou a comprovação prévia da restauração integral em outra instância Supabase. O backup é anterior à janela e não deve sobrescrever progresso posterior. Em incidente, preservar primeiro o estado mais recente e coordenar a reversão das funções e do frontend conforme [Pacote 3](PACOTE-3.md) e [Desafios](DESAFIOS.md).

Ficam no planejamento do Pacote 3B o protocolo permanente de manutenção, o controle de versões, a reconciliação de sessões antigas e a validação integral de restauração. A atualização de abas antigas depende da reabertura orientada nos comunicados. Os Autônomos não foram implementados. Nenhum serviço pago foi contratado.
