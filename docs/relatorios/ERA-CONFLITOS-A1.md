# Era dos Conflitos — etapa A1 (Mercado e escudos)
Base: main 79636881959e42c7b38b4ddaede7ee73628b0951, versão 2026.19.12.02.
Estado: desenvolvimento isolado. Não aplicar migração na produção antes de homologar a etapa A completa.

- Migração 033: quatro escudos 6/12/24/48h por 150/250/400/650 Áureos, acumulação do vencimento no servidor, débito de itens em transação e proteção contra preço desatualizado. Piso de 50 Áureos no catálogo; venda entre jogadores, guerra e checkout não são habilitados.
- Interface: Mercado sem preços reais; Loja separada com os seis pacotes aprovados somente para consulta. Estoque permite ativar vários escudos. Horário de vencimento calculado no servidor.
- Teste de SQL com PGlite e dependências simuladas do ambiente real: compra, seis pacotes, piso de preço, consumo de escudos, 18h +24h, rejeição de estado/valor desatualizado, isolamento da conta. Teste JSDOM de Mercado/Loja/Estoque. Regressão anterior de seleção de lotes de materiais também passou. Não é homologação integral contra o banco Supabase.
- Falta: efeito global de coleta; fila e duração real de produção (a fabricação/evolução atual é instantânea); recargas; obtenção gratuita de escudos; revisar consumíveis legados e preços dos demais itens; custo progressivo do armazém; bloqueio de ativação de escudos durante a guerra quando o núcleo militar existir. Nenhum pagamento habilitado.
