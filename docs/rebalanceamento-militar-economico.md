# Rebalanceamento militar e econômico — especificação aprovada
Estado: preparação em branch isolada; não implantado. Implementação autorizada.
## Combate
Determinístico. Idade natural nos marcos 1/10/15/20/30/40/50/60: 100/250/400/500/600/550/450/350. Interpolação a validar. Sem crescimento de estilo por idade. Sombra +20% ataque pessoal; Arcanista +15% ataque e +5% defesa pessoal; Bastião +20% defesa pessoal; Sentinela +40% defesa natural territorial. Escolha inicial com cards, troca nas primeiras 24h, contador e confirmação. Herança não multiplicada indevidamente.
Matriz full equivalente: Bastião supera Sombra em duelo; Sombra supera Bastião em ataque territorial e Sentinela em duelo; Sentinela supera Sombra territorialmente por pelo menos 25%. Sem vitória automática por classe. Calibrar e testar antes de publicar. Alianças livres, apoios 15%.
## Equipamentos e runas
Ordem Comum/Incomum/Raro/Épico/Lendário/Ancestral. Pontos equipamento 50/100/200/400/800/1600; validar efeitos de velocidade e concentração. Custos madeira/ferro/pó: 150/100/20,350/250/40,800/600/80,1800/1200/160,4000/3000/350,8000/6000/700; tempos 10/20/40/60/120/240 min. Contraestilo raro a ancestral 100/200/300/400, um ativo, sem troca em batalha.
Runas Fúria/Guardião 50/100/200/400/800/1600; Divindade metade de cada. Fortuna 0.5/1/2/3/4/5 pontos percentuais de drop; Sabedoria/Vitalidade/Abissal 2/4/6/10/15/20% nos respectivos efeitos. Dois slots. Convergência: quatro iguais tipo e raridade, uma do próximo nível, garantida, consumir originais desequipadas, confirmação, máximo ancestral. Preservar inventário e probabilidades atuais.
## Território
Defesa natural 100/250/500/1000, sujeita à calibração conjunta. Slots 8/12/18/24. Habitat II madeira1000 pedra900 ferro600, 60min; III madeira2500 pedra2000 ferro1500 cristal1000,180min; IV madeira5000 pedra4500 ferro3500 cristal2500 pó1500 fragmento1000,360min.
Fortificações pedra300/800/2000/5000; defesa50/100/200/400; tempos15/30/60/120min; duas ativas. Objetos defensivos 25/50/75/100/150/200, quatro ativos.
## Economia
Armazém capacidade500/3000/6500/12000/24000/48000; proteção10/20/35/50/65/80%; carroças4/5/6/7/8/10. Receitas II–VI madeira/pedra/ferro: 300/100/100,1200/800/500,2500/2000/1500,5000/4000/2500,10000/8000/6000. Tempos30/60/120/240/480min. Autônomos mesmos requisitos, permitir evolução além de IV.
Saque proporcional dos expostos, inclusive derrota: relação ataque/defesa em % -> 50:0,60:2,70:5,80:10,90:15,100:20,110:30,125:45,150:60,175:75,200:90; interpolação linear, extremos limitados. Desonroso teto20%, marca24h, sem crédito militar. Duelos sem saque.
## Portões de publicação
Preservar patrimônio e Transcendência. Validar receitas versus capacidade, coleta e bots. Backup verificável, laboratório isolado, migração versionada, interface e Arauto sincronizados, testes essenciais e relatório GitHub. Não publicar antes da validação. Este documento não constitui implementação nem backup do banco.
