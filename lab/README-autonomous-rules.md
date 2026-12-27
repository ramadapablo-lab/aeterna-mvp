# Autônomos — candidato de laboratório, não publicar

Base: main e1e87d94bb0efd3895aa6ecff8866f3b95b14ead (Armazém/Habitat).
A consulta de produção retornou 20 Autônomos ativos e 20 Habitats correspondentes, não 60. A proposta insere IDs 21–40, dois por povo, com relógio individual e sem modificar recursos/itens dos existentes. Ainda não executada no Supabase.

## Implementação experimental
- União de intervalos exatos de campo e carroças simultâneas, máximo de 28.800 segundos por dia (reset existente às 10h UTC), sem transferência de saldo. Removida a janela fixa de descanso; permanecem descansos voluntários e aleatórios. Trava não bloqueante por agente; validação no envio real da carroça. Para os antigos, o primeiro ciclo incompleto fica bloqueado até o reset porque o tempo anterior não é reconstruível; rotas já iniciadas são preservadas e o trecho que invade o próximo dia é reservado.
- Ataques e saques no motor comum, reconhecimento com identidade interna determinística sem conta de autenticação, sem alianças para bots. Nenhum reconhecimento retroativo.
- Busca de alvos usando poder público, preferência por vingança baseada em encontros próprios, leve preferência por humanos; intervalo de 12 h por atacante e 24 h por alvo como política experimental, não limite humano. Varredura estratégica no máximo a cada 15 min, até 3 candidatos, os avaliados há mais tempo primeiro. Resolução militar continua no cron existente de 5 s. Duelo individual com aceite do alvo pelo procedimento comum; não há duelos coletivos de bots.
- Idade individual, recém-nascidos na infância, Etéreo aos 64 dias com arquivo privado idempotente, sem DIVO. Sem reinicializar patrimônio.
- Bônus Abissal na coleta e Sabedoria na forja calculados pela mesma função e dados reais de runas. Títulos com os mesmos critérios; somente provas efetivamente registradas, sem presentear rarezas, e registros de forja de Autônomos passam a contar. Não perde títulos adquiridos. Preserva todas as runas conquistadas no inventário; limita a duas somente o equipamento. 
- Cota civil e lote do cron dobrados proporcionalmente ao dobro da população (4→8, 384→768 no máximo), sem novo cron. Limites correspondentes no formulário administrativo devem estar na mesma versão.

## Testes
`node --test tests/*.mjs lab/autonomous-rules.test.mjs` usa todas as migrações 001–066 em PGlite descartável, mais os testes do cliente. Cobertura adicional: população, patrimônio, infância, segundos de coleta, sobreposição, reset, envio real, saque bot-humano pelo resolvedor, bot-bot, reconhecimento humano-bot, idempotência, vingança, duelo consentido, limite do agendador, proteção, runas, requisito etário dos títulos e Etéreo arquivado. Simulação acelerada de 72 horas (288 intervalos civis) com 40 personagens, validação da cota, deduplicação de ticks, zero falhas e conservação das runas; não equivale a teste de carga real concorrente do pg_cron em produção. Teste antigo da Forja recebeu apenas fixture realista de sessão (sem alteração de lógica da UI).

## Impedimentos de publicação
- Backup automatizado localizado na pasta correta do Google Drive: dez arquivos GPG, último em 27/12/2026 às 00h57 (America/Fortaleza), verificado por GitHub Actions no repositório privado aeterna-backups. O Supabase Free não oferece backups nativos. Restauração lógica em banco vazio sem rede em execução controlada, run 52091514361. Ainda não equivale à aprovação de restauração completa com ACLs, roles globais, configuração e Storage externo.
- A população publicada é 20, portanto +20 resulta em 40; não se inserem 60 de uma vez para corrigir divergência de memória.
- Falta homologação prolongada com carga de cron, paridade das provas raras e outras atividades civis, eventual Transcendência de Autônomos e sigilo técnico completo (API legada contém códigos AUT/campo agent). Não publicar até essas decisões e testes. Os títulos dependentes de provas raras não recebem pontuação fictícia.
- O Supabase marcou alerta crítico na view pública aeterna_public_profiles; verificação mostrou projeção de dados de personagem e acesso a autenticados, sem SELECT para anon; não modificar permissões sem revisar contrato do cliente. Outros avisos de funções SECURITY DEFINER exigem análise individual.
- Não mover a proposta para supabase/migrations, não executar na produção e não promover a branch até completar os requisitos acima.
