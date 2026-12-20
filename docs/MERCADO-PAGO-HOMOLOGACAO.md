# Mercado Pago — homologação controlada

Checkout Pro (preferências) reaproveitado. O crédito ocorre no saldo de wealth.homes, exclusivamente após consulta autenticada à API do provedor e validação de assinatura, referência, estado, moeda e valor. Pedidos e recibos privados; crédito em transação única.

Ativação: variáveis de produção MP_AUREOS_ENABLED=true e MP_AUREOS_TEST_OWNER=<UUID da conta de homologação>. Nenhuma chave nova do provedor; nunca copiar chaves reais para preview. Sem as duas variáveis válidas, compras novas são negadas; webhooks continuam conciliando pagamentos existentes. Teste real pelo responsável (não automatizar cobrança); confirmar pagamento e saldo antes de retirar restrição em revisão posterior.

Pacotes existentes até R$100; pacote de R$200 não ofertado. Compras legadas não são reaplicadas. Em caso de divergência, pagamento adicional, contestação ou mudança de Era, o pedido fica em review e deve ser conciliado manualmente com o painel Mercado Pago. Não efetuar débito automático de saldo sem política aprovada. Conferir periodicamente pedidos pendentes/review e os recibos por meio do administrador do banco; não expor dados brutos a jogadores. O recibo pode ser reenviado pelo provedor em caso de erro transitório. Para pausar novas cobranças, desativar MP_AUREOS_ENABLED e republicar, mantendo webhook e migração.
