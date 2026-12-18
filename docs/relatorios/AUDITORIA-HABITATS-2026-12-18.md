# Aeterna — Auditoria dos habitats e plano de integração
Data: 18/12/2026 · Branch: `era-das-riquezas`

## Inventário validado
A pasta 03 - Habitats, dentro de AETERNA - Era das Riquezas, contém 40 arquivos JPEG, correspondentes aos dez povos do catálogo e aos níveis 01–04. Os 40 nomes são exclusivos e seguem exatamente `{povo}_nivel_0{nivel}.jpg`. Nenhum arquivo ausente, inesperado ou vazio. Total: 34.497.243 bytes (34,50 MB decimais); menor: 685.672 bytes; maior: 1.055.091 bytes. A consulta dos checksums retornou valores para os 40 arquivos, sem duplicatas de conteúdo binário entre eles.

| Povo | Níveis | Bytes |
|---|---:|---:|
| alvor | 4/4 | 3.800.713 |
| nyxel | 4/4 | 3.099.923 |
| ametis | 4/4 | 3.088.101 |
| solis | 4/4 | 3.366.769 |
| zefiro | 4/4 | 3.389.319 |
| florael | 4/4 | 3.769.834 |
| coralim | 4/4 | 3.661.031 |
| rosalia | 4/4 | 3.351.760 |
| aquaris | 4/4 | 3.336.422 |
| rubion | 4/4 | 3.633.371 |

Esta etapa validou metadados, inventário e checksums do Drive; não baixou nem decodificou todas as imagens. Dimensões, proporção 4:3, continuidade visual, área livre e eventual presença de marcas ou elementos indesejados ainda exigem validação visual. Nenhum arquivo original foi modificado ou compartilhado.

## Estado técnico antes deste relatório
- Branch confirmada, oito commits à frente de main, nenhum atrás no instante da auditoria (base da comparação: da662cc6ed3ddcdf69a8f71dccf25a19c604fd58).
- `vercel.json` contém `git.deploymentEnabled.era-das-riquezas: false`.
- As dez pastas em `assets/riquezas/habitats/{povo}/` já existem na branch, com placeholders .gitkeep na comparação com main.
- `scripts/importar-riquezas.py` já reconhece os nomes dos 40 JPEGs: converte com ImageMagick, aplica orientação, limita a 1920×1920 sem ampliar imagens menores, remove metadados e produz WebP qualidade 83. `riqueza-assets.js` já resolve os caminhos de acordo com povo e nível.
- `riquezas.js` já exibe o habitat selecionado sob demanda e apresenta o catálogo de espaços decorativos em cartões separados. O código atual não posiciona os objetos sobre a imagem. `riquezas.css` usa object-fit: contain.
- Divergência a resolver: a regra existente em 021_riquezas.sql define 8, 12, 18 e 24 espaços nos níveis I–IV; a orientação artística reservou espaço visível para oito. Não mudar limites econômicos ou regras do servidor sem decisão explícita. Proposta: criar ancoragem visual responsiva por imagem (coordenadas normalizadas), com distribuição e escala adequadas para os limites aprovados, validando composição; se 24 objetos saturarem o cenário, avaliar revisão com direção do projeto.

## Plano de integração (a executar; sem autorização de publicação)
1. Copiar os 40 JPEGs para preparação local isolada; preservar originais e compartilhamento do Drive. Inventariar checksums, decodificar cada arquivo, medir dimensão e proporção, produzir folha de contato e confirmar que há espaço frontal útil e diferença visual entre níveis.
2. Usar o importador existente na branch, após validar dependências e executar `python tests/riquezas-importacao.py`; executar `python scripts/importar-riquezas.py DIRETORIO`. Conferir ausência de avisos de ausentes/duplicados, 40 WebP válidos, relação de tamanho e fidelidade visual (não recortar nem esticar).
3. Confirmar exatamente 40 caminhos `assets/riquezas/habitats/{povo}/{povo}_nivel_0{nivel}.webp` e compatibilidade com `ArteReino.home`. Verificar arte ausente, acessibilidade, tamanho e carregamento sob demanda.
4. Testar pessoalmente os quatro níveis de cada povo e a visita a habitats, em desktop e celular (360 e 1280 px), em laboratório/preview privado independente da produção. Conferir ausência de cortes, distorção, 404 ou falhas no fallback. Sem ativar as flags de wealth.rules em produção.
5. Publicar apenas os assets e relatório de testes na branch de desenvolvimento, em commit dedicado (sem merge, deploy oficial, novas migrações ou mudança da economia).
6. Planejar a camada decorativa separadamente: âncoras responsivas por cenário, profundidade, tamanho e ordem de desenho, transparência WebP dos adornos, controles de posicionar/trocar/retirar e visualização para visitantes; validar limites e preservar o espaço arquitetônico.
7. Continuar catálogo de decorações, recursos, mapas e outros assets e homologar o restante do pacote segundo o relatório A-ERA-DAS-RIQUEZAS.md antes de autorizar a implantação.

## Gate de liberação
Esta auditoria não é homologação da arte, importação, deploy, migração ou integração concluída. Não há alterações em main, na Vercel, no Supabase ou nos originais do Drive. O próximo passo recomendado é preparar os 40 WebP e homologar os cenários na branch isolada. Os testes laboratoriais e economia pendentes do relatório anterior permanecem aplicáveis.
