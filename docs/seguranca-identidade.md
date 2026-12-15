# Identidade e segurança — 4.1

O código AET é identificador público, nunca credencial. A propriedade deverá ser vinculada ao UUID de uma conta autenticada via Supabase Auth. Preferir login por email com código de uso único, sujeito à configuração e teste de entrega.

## Migração
- Novas crônicas: criar somente com sessão autenticada e proprietário derivado de auth.uid() no servidor.
- Crônicas antigas: não permitir reivindicação automática apenas pelo código AET ou pelo estado local, ambos insuficientes como prova. Validar titularidade por procedimento administrativo; casos sem prova ficam pendentes.
- Separar perfil público (nome, criatura, ranking) de estado privado. Políticas de leitura e escrita por proprietário, sem exposição do JSON privado.
- Ações econômicas e combate: validar no servidor, com idempotência e versão de estado; não confiar em totais enviados pelo cliente.
- Manter credenciais privilegiadas exclusivamente no servidor.

## Portões de publicação
Testar em banco isolado: login, recuperação, acesso cruzado negado, concorrência, recompensas duplicadas, migração de crônicas, pagamentos e administração. Só depois remover permissões legadas em produção, com backup e plano de reversão. Não publicar branch sem aprovação.

## Estado
Proposta técnica; autenticação e políticas novas ainda não ativadas. O banco compartilhado mantém permissões legadas. A fila e controle de versão no cliente não são controles de autorização.
