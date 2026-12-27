# Autônomos — candidato de laboratório, não publicar

Base: main e1e87d94bb0efd3895aa6ecff8866f3b95b14ead (Armazém/Habitat).
A consulta de produção retornou 20 Autônomos ativos e 20 Habitats correspondentes, não 60. A proposta insere IDs 21–40, exatamente dois personagens por povo, com relógio individual e sem modificar recursos/itens dos existentes. Não executada no Supabase.

## Implementação experimental
- Reserva de intervalos de 15 minutos (união das rotas simultâneas e campo). Máximo conservador de 32 por dia no reset vigente. Uma rota de poucos minutos pode consumir um intervalo inteiro. Rotas existentes antes da instalação exigem transição segura.
- Ataques/saques no motor comum, reconhecimento com identidade interna determinística sem conta de autenticação, sem alianças para bots.
- Política de seleção de alvo com poder visível, preferência por rivais/vingança e leve preferência por humanos; estratégia provisória com intervalo de 12 horas por atacante e 24 horas por alvo. Validar balanceamento com o dono antes de adotar; não altera limites humanos.
- Relógio individual usando origem anterior para os 20 existentes; novos começam na infância. Etéreo representado no perfil/idade aos 64 dias; ainda não há homologação completa da Transcendência.
- Nenhum reconhecimento retroativo, nem modificação do patrimônio anterior.

## Teste
`node --test lab/autonomous-rules.test.mjs` usa o replay das migrações 001–066 em PGlite descartável. Testa população, conservação dos registros, infância, limite, sobreposição, reset diário, combate bot-bot, saque bot-humano pelo resolvedor, reconhecimento humano-bot, idempotência, proteção de infância, ausência de aliança ofensiva e Etéreo no perfil.

## Impedimentos de publicação
- As duas pastas de backup de banco verificadas no Drive não contêm arquivos. Necessário backup integral atual e restauração verificada, não apenas cópia de tabelas.
- Revisar diferença de população e decidir se o total esperado é 40 ou se existem outras populações a localizar.
- Falta homologar seleção/vingança automática em partidas prolongadas, duelos consentidos, títulos civis, sigilo de identidade (API legada usa códigos AUT e campo agent), Etéreo/Transcendência completos, igualdade das atividades civis e escalonamento da cota global de cron. Testar bordas das rotas e transição no primeiro dia. Revisar bloqueios e segurança das chamadas expostas.
- O Supabase marcou alerta crítico na view pública aeterna_public_profiles, e avisos de funções SECURITY DEFINER; não modificar permissões sem análise do contrato de acesso.
- Não mover a proposta para supabase/migrations, não executar na produção e não promover a branch até completar esses requisitos.
