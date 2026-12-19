# Era dos Conflitos — A3.1 (recargas)
Base: laboratório A2 7b4f547276ad76c678e098c373562af5a350aa28.
Estado: desenvolvimento isolado, migração 035 não aplicada ao Supabase real.

- Mercado oficial: 1 carga por 50 Áureos, 2 por 90, 5 por 200. Recargas permanecem no estoque até ativação. Compra não ativa automaticamente.
- Recarga natural de 10 minutos (era 5), preservando bônus de runas existentes (piso 7m30s) e primeira data de recarga já agendada. Cinco cargas máximas. Não se consome item se não couber integralmente, incluindo regeneração natural já vencida; limite de dez expedições diárias existente preservado, sem novo limite de uso de consumíveis.
- RPC autenticada com PIN, propriedade, versão de crônica e revisão do habitat conferidas pelo servidor. Decremento de estoque e atualização da crônica na mesma transação. Cliente sincroniza primeiro, impede gravações concorrentes locais durante a recarga e recebe a nova versão do servidor.
- Mercado entre jogadores permanece desabilitado. Nenhuma mudança de guerra, pagamentos ou produção real.
- Pendência A3.2: fábrica, armazém, fortificações e habitat atualmente evoluem instantaneamente. Definir durações e finalizar fila persistente antes de comercializar acelerador de produção. Recargas obtidas por atividades ainda aguardam calibração de fontes.
- Verificação focada em PGlite: compra, preço, uso parcial, estoque, versão antiga, propriedade, limite diário e recarga natural. Não equivale à homologação da aplicação real com autenticador e cron do Supabase.
