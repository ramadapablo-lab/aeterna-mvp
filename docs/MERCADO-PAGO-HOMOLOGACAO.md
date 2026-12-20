# Mercado Pago — homologação controlada

Checkout Pro (preferências) reaproveitado. O crédito ocorre no saldo de wealth.homes, exclusivamente após consulta autenticada à API do provedor e validação de assinatura, referência, estado, moeda e valor. Pedidos e recibos privados; crédito em transação única.

Ativação: variáveis de produção MP_AUREOS_ENABLED=true e MP_AUREOS_TEST_OWNER=<UUID da primeira conta de homologação> e, opcionalmente, MP_AUREOS_TEST_OWNER_SECOND=<UUID da segunda conta de homologação> e MP_AUREOS_TEST_OWNER_THIRD=<UUID da terceira conta de homologação>. Nenhuma chave nova do provedor; nunca copiar chaves reais para preview. Sem a flag e pelo menos uma conta autorizada válida, compras novas são negadas; webhooks continuam conciliando pagamentos existentes. Teste real pelo responsável (não automatizar cobrança); confirmar pagamento e saldo antes de retirar restrição em revisão posterior.

Pacotes existentes até R$100; pacote de R$200 não ofertado. Compras legadas não são reaplicadas. Em caso de divergência, pagamento adicional, contestação ou mudança de Era, o pedido fica em review e deve ser conciliado manualmente com o painel Mercado Pago. Não efetuar débito automático de saldo sem política aprovada. Conferir periodicamente pedidos pendentes/review e os recibos por meio do administrador do banco; não expor dados brutos a jogadores. O recibo pode ser reenviado pelo provedor em caso de erro transitório. Para pausar novas cobranças, desativar MP_AUREOS_ENABLED e republicar, mantendo webhook e migração.

## Conciliação de contingência

O webhook assinado continua sendo o fluxo primário. No retorno/login e na Loja, o jogador autenticado pode disparar a consulta de seus próprios pedidos pendentes; há limite de três por chamada e intervalo mínimo de um minuto por pedido. A busca Mercado Pago é seguida de uma consulta individual autenticada e da mesma RPC transacional. O cron diário autenticado por CRON_SECRET recupera até 25 pendências (não depende do navegador aberto). Confirmar no painel Mercado Pago: Webhooks em modo produtivo, URL https://aeterna-mvp.vercel.app/api/mp/webhook, evento Pagamentos e segredo correspondente ao já cadastrado. Credenciais e IDs não entram em logs. Créditos confirmados são notificados uma única vez no jogo com a animação de Áureos; pagamentos em revisão não são conciliados automaticamente.

## Oferta pública

MP_AUREOS_PUBLIC=true, em conjunto com MP_AUREOS_ENABLED=true, permite iniciar pedidos a qualquer conta autenticada com crônica ativa. Definir MP_AUREOS_ENABLED=false e republicar suspende novas cobranças sem interromper a confirmação de pedidos existentes. Seis pacotes: 250/R$5, 500/R$10, 1050/R$20, 1575/R$30, 2750/R$50, 5750/R$100. As compras de homologação permanecem registradas.
