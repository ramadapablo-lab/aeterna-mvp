# Um Mundo Vivo • Pacote 3
> Atualização posterior — as modalidades, os testes adicionais e a implantação com a migração 014 estão em [DESAFIOS.md](DESAFIOS.md).

Base de desenvolvimento `4387a42585275d6b573b72ca04a51e7cc451e7dc`. Sem alteração de produção.

## Alterações

- `8513e02` — `mundo-vivo.js`, `part1-expeditions.js`, `part21.js`, `tests/browser.py` e `supabase/migrations/012_cargas.sql`. Capacidade e início de 10 para 5, base de 7 para 10 minutos, Vitalidade até −3 minutos, limite diário de 10. Cada sessão v3 mantém o menor valor entre o saldo e cinco, com o prazo em curso se abaixo do teto. O próximo ciclo usa a regra nova. V2 limita o prazo antigo a um ciclo novo. Sem recompor consumo diário ou descartar expedição. A migração substitui save_world e asc_scan, com margem de 24 Passos diários para o Pulso.
- `8568cdc` — `atlas.js`, `atlas.css`, `index.html` e `supabase/migrations/013_pulso.sql`. Em Missões, abrir Mapa de Aeterna · Arauto. Percurso esquemático com cenários existentes. Vale, Floresta, Ruínas, Terras, Desfiladeiro e Abismo abrem nos dias 1, 6, 12, 21, 35 e 45. Estes marcos intermediários são decisões de equilíbrio. No Arrebatamento o Pulso encerra. Amaravati é contemplativa no dia 62 após os cinco critérios e três provas.
- As seis regiões usam variações de um quebra-cabeça de sequência circular com avanço ou recuo. Peças corretas 2/3/4/5/7 entre 6/10/15/21/30 opções, tempos 90/75/60/45/30 segundos. Vitórias necessárias 3/5/5/7. A dificuldade é compartilhada entre regiões por existência e Era. Uma tentativa global por vez. Vitória rende dois Passos e espera de duas horas. Erro ou expiração exige um minuto. Fechar mantém o desafio e o prazo, sem guardar seleções parciais.
- A função pulse verifica PIN, proprietário, Era, região, nível, token, prazo, resposta e versão da crônica. Bloqueia a linha durante a operação. A tabela privada pulses tem RLS e acesso direto revogado. O Arauto resume a última atividade, disponibilidade, títulos e até cinco eventos recentes ao abrir. Sem notificações externas.
- `944105a` — `tests/cluster.sql`, `tests/concurrency.py`, `tests/economia.mjs`, `tests/release.test.mjs`, `tests/world-browser.py` e `tests/world.test.mjs`. Sem mudança nos enredos, na origem do calendário ou nos arquivos de autenticação.

## Resultados em ambiente isolado

- npm test passou em 17 de 17, incluindo PGlite, PIN, segurança, Reino, 300 narrativas e calendário.
- Chromium em 390 e 1366 pixels com serviços simulados passou em browser.py e pin-browser.py.
- PostgreSQL local com pg_cron, contas fictícias e Auth simulado. cluster.sql, concurrency.py e world-browser.py passaram. Em 21 pares de respostas simultâneas, 21 créditos somaram 42 Passos. Rejeições de nível, região, tentativa expirada e resposta incorreta. Virada sem login e recuperação de Eras atrasadas.
- Chromium ligado ao PostgreSQL por adaptador local retomou a tentativa após recarregar, completou com Date.now alterado, manteve dois Passos após salvar, sem duplicar aviso. Teste de conversão v3 em andamento, bloqueio após cinco, cinco vencimentos simulados na base descartável, dez conclusões e bloqueio da 11ª. Três provações nos dias 60–62.

## Simulação por Era

Cenários de tests/economia.mjs com os mesmos saques, expedições e demais atividades do Pacote 2. Assume tempo para recarregar, com 1, 2, 4 ou 12 vitórias por dia ativo. Uma única sessão curta pode reduzir o total de expedições. Sem Vitalidade, gastar dez cargas desde o saldo cheio exige ao menos 50 minutos de recarga. O último cenário é um teto teórico.

|Perfil|Passos anteriores|Vitórias|Bônus|Total|
|---|---:|---:|---:|---:|
|Casual|4.174|30|60|4.234|
|Regular|15.583|106|212|15.795|
|Dedicado|26.325|236|472|26.797|
|Integral|50.057|708|1.416|51.473|

## Custo e limites

Vercel serve cerca de 11 KB novos de JS e CSS sem compressão e reutiliza cerca de 1,6 MiB de imagens WebP no primeiro acesso sem cache. Sem funções Vercel novas. Supabase mantém uma linha por participante por Era. Uma abertura, início e entrega usam três RPCs. O teste com recarga e reabertura mediu cinco chamadas, nenhuma extra em 2,1 segundos de contagem. Há sincronização na expiração ou virada com o mapa aberto. O relógio global existente continua independente. Mil jogadores com duas sessões simples por dia gerariam cerca de seis mil RPCs adicionais diárias, excluindo erros e reaberturas. Sem medição de carga real nem garantia de franquia.

Os desafios são determinísticos e automatizáveis. A validação evita crédito repetido pelo Pulso. O salvamento geral legado ainda recebe Passos do cliente sob fiscalização do Sentinela. A proteção do Pulso não equivale a validar toda a economia no servidor. Faltam homologação no Supabase hospedado, latência móvel real e avaliação humana dos 30 segundos. Preview com configuração de produção não deve ser usado para jogar ou testar esta branch.

## Implantação e reversão após autorização

1. Validar em projeto isolado com as migrações até 011, aplicar 012 e 013 em ordem e repetir os fluxos incluindo Auth real de teste. Conferir permissões, plano e logs.
2. Fazer e verificar backup restaurável, registrar versão Vercel, origem da Era e contagens. Usar janela curta sem gravações, pois o novo save_world rejeita clientes v3. Aplicar 012 e 013, publicar a versão correspondente, exigir atualização das abas e testar com conta dedicada antes de liberar.
3. Para reverter, suspender gravações e capturar o estado mais recente. Revogar execução de public.pulse(jsonb) de authenticated, preservando a tabela. Restaurar somente as definições de save_world da 008 e asc_scan da 010 com CREATE OR REPLACE. Em transação revisada e ensaiada, ajustar apenas part1Version de 4 para 3 nas crônicas ativas convertidas, mantendo saldos, prazos pendentes, Passos, inventários e históricos. Para saldo cinco com prazo zero, iniciar prazo de recarga de sete minutos com o desconto equipado. Invalidar versões de gravação antigas atualizando last_seen das linhas convertidas após avaliar o efeito nos escudos. Restaurar o frontend de 4387a42, recarregar sessões e verificar contagens, Era, acesso e persistência. Não reaplicar migrações antigas inteiras nem sobrescrever progresso posterior com o backup. Reversão operacional ainda não ensaiada.
