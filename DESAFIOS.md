# Pacote 3 • Desafios regionais

Atualização da base homologada `fd1a46c`. Este documento substitui as instruções de minijogos e implantação do relatório inicial. O calendário, as cargas, as narrativas, o PIN e a economia continuam com as regras anteriores.

## Regras

| Região | Ação |
|---|---|
| Vale da Origem | Inferir dois incrementos alternados a partir de cinco termos e completar a sequência. |
| Floresta dos Ecos | Memorizar casas numeradas por 4, 5, 6, 7 ou 9 segundos e tocar nas posições em ordem. A exibição faz parte do prazo. |
| Ruínas de Kael'Thar | Usar uma chave embaralhada de seis símbolos para decifrar pares. |
| Terras de Vharon | Ligar letras por setas na ordem. Há desvios e apenas uma rota com o número indicado de etapas. |
| Desfiladeiro dos Espectros | Prever sucessivas rotações de um anel de oito pontos. Os distratores têm a mesma quantidade de luzes. |
| Abismo de Nyth | Espelhar as faixas horizontais do desenho e recompor a runa de cima para baixo. |

| Nível | Acertos ordenados | Alternativas | Prazo em segundos | Vitórias para avançar |
|---|---:|---:|---:|---:|
| Aprendiz | 2 | 6 | 90 | 3 |
| Explorador | 3 | 10 | 75 | 5 |
| Mestre | 4 | 15 | 60 | 5 |
| Ancestral | 5 | 21 | 45 | 7 |
| Lendário | 7 | 30 | 30 | — |

A progressão permanece compartilhada por existência e Era. Vitória rende dois Passos e duas horas de espera. Erro ou expiração exige um minuto. Voltar à partida mantém o tabuleiro e o prazo. As escolhas parciais permanecem locais e são descartadas ao reabrir. A janela da memória não reinicia.

## Segurança e operação

`supabase/migrations/014_desafios.sql` acrescenta board à tabela privada, cria o gerador privado e substitui a função pulse. A solução usa índices das peças embaralhadas. O servidor remove o gabarito da resposta das novas partidas e verifica a lista inteira, na ordem, sob bloqueio da linha. Na memória, a indicação temporária das casas precisa chegar ao navegador. Um programa pode gravar o estímulo ou resolver desafios públicos. A validação de prazo, token, progresso, região, versão, PIN e crédito único limita o abuso. Não há promessa de eliminar automação.

`desafios.js` apresenta os estímulos e `atlas.js` mantém o protocolo, a fila de gravação, o Arauto e a compatibilidade com tentativas da 013. `atlas.css` concentra o painel cronometrado. `index.html` carrega um script adicional. `.vercelignore` exclui testes e migrações do pacote web. Não há novas dependências nem chamadas a serviços pagos.

## Implantação futura

1. Repetir em homologação isolada com a mesma versão de PostgreSQL e Auth do projeto. Confirmar login real de teste, custo, papéis, pg_cron e relógio. Usar um frontend apontado exclusivamente à base de homologação. O preview com as credenciais públicas da produção é inadequado para jogar.
2. Após autorização, registrar a versão Vercel anterior, obter backup consistente e validar a restauração separada. Guardar a origem da Era, contagens e permissões. Suspender gravações durante a troca e exigir recarga das abas antigas.
3. A partir dos Pacotes 1 e 2, aplicar 012, 013 e 014 em ordem. Onde a 013 já foi aplicada, executar somente 014. Não repetir migrações anteriores. Conferir que usuários anônimos não executam pulse, que o gerador é privado e que a tabela permanece protegida por RLS.
4. Publicar o frontend correspondente à mesma revisão. Conferir carregamento de desafios.js, ausência de testes no site estático, login, retomada, calendário, recarga e integridade das crônicas. Reabrir gravações após validação. Monitorar erros de versão e latência das chamadas.
5. Para retornar à 013, interromper novos inícios e aguardar o maior prazo ativo de 90 segundos. Em transação, restaurar apenas a definição de public.pulse da 013 com CREATE OR REPLACE e manter os privilégios restritos. Conservar board e o gerador privado. Voltar ao frontend fd1a46c, recarregar sessões e verificar saldos e prazos. Antes de reativar a 014, garantir que tentativas da 013 estejam encerradas. Para retorno completo aos Pacotes 1 e 2, seguir também a reversão de save_world e asc_scan em PACOTE-3.md. Não substituir progressos recentes com um backup antigo. A reversão específica da 014 ainda precisa de ensaio no ambiente de destino.

## Evidências da revisão

- Implementação d02d717 e testes 0d0259b. npm test passou em 17 de 17. Chromium em tests/browser.py e tests/pin-browser.py passou em 390 e 1366 pixels. Auth e entrega de e-mail foram simulados.
- PostgreSQL 17 local descartável com pg_cron e usuários fictícios. Executar tests/cluster.sql, tests/concurrency.py, tests/world-browser.py e tests/regions.py nessa ordem. O último altera deliberadamente calendário e vitórias da fixture. Nunca executar sobre uma base compartilhada.
- A progressão passou pelos cinco níveis com 21 vitórias em pares concorrentes. Outros 30 pares cobriram as seis regiões nos cinco níveis. Cada par creditou apenas dois Passos. Foram testados acesso privado, tentativa repetida, erro, tempo vencido, ocultação da memória, recuperação e conclusão de sessão legada. Foram preservados os testes de expedições, PIN, 300 narrativas, virada de Era, consentimento e Arrebatamento.
- A geração e leitura em lote de 600 tabuleiros levou 49 ms na última execução local. Esta medida não inclui latência de internet nem representa teste de carga. O mapa e os desafios somaram 16.635 bytes de JS e CSS, 7.219 em gzip local. Não foi acrescentada consulta periódica. A leitura do relógio e a ocultação das casas ocorrem na interface.
- As 12 variantes Ancestral e Lendário não produziram rolagem no diálogo em 320 × 568, 390 × 845, 740 × 360 e 1366 × 768 no Chromium com estilos locais. Os seis Lendários passaram em seleção, desfazer e habilitação de confirmação. A medição não abrange fontes remotas, navegadores de aparelhos físicos nem avaliação humana de dificuldade.
- Ensaio local de reversão em transação restaurou a função da 013 e iniciou partida de seis alternativas. ROLLBACK recuperou a função da 014 com acesso anônimo bloqueado. A versão hospedada não foi modificada.
