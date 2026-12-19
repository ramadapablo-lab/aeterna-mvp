# Era dos Conflitos — etapa A2 (coleta e garimpo de escudos)
Base: laboratório A1 feda1996aff3bca0ad924f9728a71c0e581d6f69.
Estado: desenvolvimento isolado; migração 034 não aplicada ao Supabase real.

- Coleta global: 10, 30, 60, 180 min por 50, 120, 200, 500 Áureos. Velocidade 1,5×, inclusive em carroças já em viagem; duração acumulativa, sem acumular a velocidade do acelerador. Rotas com Caravana Extra preservam seu benefício próprio preexistente; acelerador global aplica 1,5× também a elas.
- Os IDs wind e breath continuam existindo e seus consumíveis tornam-se 10 e 30 min globais; não perde estoque. A compra com preço desatualizado continua rejeitada. A antiga seleção por rota foi retirada.
- Vencimento armazenado, datas de chegada ajustadas só na ativação/envio; nenhum trabalho de banco a cada segundo. Um indicador regressivo local na aba Rotas.
- Garimpo inicial provisório: uma oportunidade por expedição validada, reutilizando a inserção única no ledger de recompensas. 3% escudo de 6h, 1% de 12h, 0,2% de 24h, nunca 48h. Não sorteia novamente um evento já pago. Quando há prêmio, registra o item e o Arauto informa. Frequências a calibrar; a 10 expedições/dia, expectativa de 3,48h de proteção diária, não uma garantia.
- Armazém: custos de madeira provisórios: II 350, III 1.300, IV 3.000 (antes 80/220/600). Todos cabem no nível anterior (500/3.000/6.500). Mantém níveis, capacidades e estoques atuais; será reconciliado com a regra de proteção percentual militar.
- Verificação enxuta: dois testes novos (PGlite e JSDOM), dois testes A1 em regressão, todos aprovados. PGlite simula dependências do Supabase; não é homologação integral da produção.
- Pendências: recargas seguras com integração ao controle de versões e às cargas reais do save_world; discrepância entre a recarga de 10 min planejada e valor atual observado de 300.000 ms (5 min antes dos bônus); aceleradores de produção só após duração das operações ser definida, pois fabricação e evolução ainda são instantâneas. Não vender produtos sem efeito. Nenhum pagamento ou guerra habilitado.
