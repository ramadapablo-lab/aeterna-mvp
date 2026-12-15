# Acesso junto com As Duas Faces da Existência

Versão da branch duas-faces. Implantação em duas migrações para manter os salvamentos durante a troca.

## Fluxo

A primeira entrada exige confirmação do e-mail pelo Supabase. A mesma conta cria um PIN de seis algarismos, inclusive com zeros iniciais. A conta continua identificada pelo UUID original. A migração não atualiza crônicas.

O navegador guarda um identificador aleatório por 90 dias em cookie HTTPS, HttpOnly e SameSite Strict. No servidor fica o resumo do identificador. A sessão Supabase é mantida na aba, inclusive ao recarregar. Ao sair, o navegador continua reconhecido. Em equipamento compartilhado, limpar os dados do site ao terminar. Para trocar de conta, escolher “Usar outra conta”.

A entrada em um dispositivo reconhecido verifica o PIN no servidor antes de solicitar uma sessão Supabase. O servidor consome o link de uso único internamente, valida o usuário e vincula a sessão a uma autorização de uso único. O PIN é processado com HMAC, segredo de servidor, UUID e scrypt. Não registrar corpos de requisição, tokens ou cookies em logs.

Cinco erros consecutivos bloqueiam tentativas por 15 minutos em todos os aparelhos da conta. Em um aparelho novo, confirmar e-mail e informar o PIN. Para recuperar, confirmar novamente o e-mail e selecionar “Esqueci meu PIN” na tela da conta confirmada. A confirmação permite a troca por até dez minutos. Salvar o novo PIN revoga o reconhecimento dos aparelhos e os acessos anteriores ao jogo. Salvamentos pendentes em outras abas precisam ser concluídos antes da troca.

## Procedimento de implantação

1. Usar um projeto de homologação isolado e a mesma origem HTTPS para acesso e jogo. Conferir se os endereços Supabase de acesso.js e index.html correspondem ao projeto de homologação. Não usar dados de jogadores nos testes.
2. Configurar no servidor da Vercel SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY e PIN_PEPPER. Usar segredo aleatório de pelo menos 32 bytes para PIN_PEPPER, preservado entre versões. A rotação exige recuperação por e-mail. Nenhum segredo deve ir para o navegador. Manter GOD_MODE_PASSWORD.
3. Validar o redirecionamento /acesso.html no Auth, os e-mails reais, as claims amr com método otp e session_id, geração e verificação de magiclink, limites de envio e de verificação e funcionamento do cookie no domínio definitivo. O link de e-mail deve abrir no navegador a reconhecer.
4. Revisar 004_pin.sql em homologação com a função save_chronicle(jsonb,timestamptz) existente. A primeira migração adiciona o armazenamento, as permissões e as RPCs de autenticação, preservando o salvamento anterior. Testar também remoção de sessões do Auth, troca de PIN, suporte e administração. Verificar que a aplicação não expõe o esquema privado via Data API.
5. Após publicar a aplicação e verificar GET /api/pin?health=1, aplicar 005_pin_gate.sql. A segunda migração protege as leituras e encapsula a função original de salvamento no esquema privado. Sessões já existentes sem PIN têm até duas horas para sincronizar em abas antigas. O cadastro do PIN encerra a exceção de imediato. A página nova sempre exige pin_ready. Em caso de reversão, restaurar a função de salvamento anterior e as políticas prévias junto com o deploy anterior. Manter os registros de PIN privados.

## Verificação local

- npm test cobre as narrativas, a regressão do jogo e a API de PIN com PostgreSQL local e Auth simulado.
- python tests/pin-browser.py cobre o primeiro acesso, erro de PIN, retorno, recuperação e navegador novo.
- python tests/browser.py cobre o jogo com sessão previamente autorizada.

Os testes de navegador usam Chromium e Playwright, com serviços externos simulados.
