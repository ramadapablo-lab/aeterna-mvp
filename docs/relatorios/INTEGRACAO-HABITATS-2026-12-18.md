# Aeterna — Integração dos 40 habitats
18/12/2026 · branch `era-das-riquezas` · origem: auditoria a0a0030.

## Entrega
Os 40 JPEGs do Drive foram baixados temporariamente (somente leitura). A quantidade, o nome e o tamanho de cada arquivo coincidiram com a listagem. Os originais foram decodificados individualmente e todos medem 1152 × 864 px (4:3). Foi executado o importador já existente, sem alteração em sua lógica, com ImageMagick e WebP qualidade 83: orientação automática, sem ampliar, sem recortar, sem deformar, sem metadados EXIF/XMP/ICC nos resultados.

| Indicador | Resultado |
|---|---:|
| Povos / níveis | 10 / 4 |
| JPEG de origem | 40 |
| WebP de destino | 40 |
| Ausências / duplicatas binárias de destino | 0 / 0 |
| Tamanho de origem | 34.497.243 bytes |
| Tamanho convertido | 7.013.930 bytes |
| Redução | 79,67% |
| Menor / maior WebP | 101.980 / 247.746 bytes |
| PSNR RGB mínimo / mediano / máximo | 36,27 / 37,34 / 38,92 dB |

PSNR mede a diferença pixel a pixel em relação à decodificação JPEG; a conversão WebP com perdas não é identidade bit a bit. Todas as imagens finais foram visualizadas por meio de folhas de contato, comparadas às originais, sem alteração aparente importante de composição. Os níveis I e II de alguns povos, especialmente Florael e Aquaris, apresentam mudanças mais discretas; mantivemos integralmente a arte aprovada pela direção, sem refazer os desenhos. Certos habitats elevados têm praça frontal mais estreita que outros; o desenho de âncoras deverá respeitar isso.

## Evidências
- `python tests/riquezas-importacao.py`: passou.
- `python scripts/importar-riquezas.py ../habitats-originais`: 40 mensagens Importado, nenhuma Ausente ou Duplicado.
- Verificação Pillow: 40 WebP abertos e decodificados; tamanho 1152 × 864 para todos, sem EXIF/XMP/ICC; hashes SHA-256 distintos.
- `node tests/habitats-assets.test.mjs`: passou. Executa os módulos reais `riqueza-assets.js` e `riquezas.js` em Node com DOM/RPC simulados; 40 habitats próprios, 40 visitados e 40 respostas HTTP locais 200 do tipo image/webp com assinatura RIFF/WEBP. Confirma carregamento lazy, correspondência exata dos caminhos e os limites 8/12/18/24, assim como distinção entre controles de dono e de visitante.
- `python -m py_compile tests/habitats-browser.py`: passou. O teste local de navegador foi preparado para 360 e 1280 px (80 exibições por largura), mas não foi executado: o executável do Chromium não existe atrás do wrapper instalado e a tentativa de instalar Chromium Headless Shell pelo Playwright falhou com HTTP 403. **A homologação visual responsiva permanece pendente**; o teste Node não substitui renderização real nem backend.
- Demais categorias (mapas, armazéns, defesas e decorações) continuam fora do escopo desta importação e podem conter placeholders/fallback.

## Limites e próximo passo
A imagem de cada habitat é resolvida pelo caminho `assets/riquezas/habitats/{povo}/{povo}_nivel_0{nivel}.webp` já usado pelo jogo. Nenhum JS/CSS, regra econômica, migração SQL, dado real, cron, configuração da Vercel ou arquivo do Drive foi alterado. Não houve merge com main, deploy, migração oficial ou ativação de flags. A quantidade de espaços ainda é 8/12/18/24; não há objetos sobrepostos na imagem no cliente atual. A preparação das âncoras visuais para cada imagem e a homologação com navegador local completo são as próximas tarefas. Este commit é exclusivamente de desenvolvimento.

## Manifesto dos arquivos WebP

| Arquivo | Bytes | SHA-256 |
|---|---:|---|
| alvor_nivel_01.webp | 218816 | `b434f9a3078963ef22b176e57f93a1e1bf759fed5b2859d5000ffa7c452f2eff` |
| alvor_nivel_02.webp | 217456 | `75f406422a1cf7cc34255fea54c3a86640d531905fa8eee7ceb87673bc55b88b` |
| alvor_nivel_03.webp | 220214 | `61f44a126ed51d33cfbfca3bb89d6f55a8b8a5fc270700180cc88d02fce257ec` |
| alvor_nivel_04.webp | 215486 | `07cb3ea729bd2404d73a0227ba45645592f45873ad51c85cb9e56498058b7c72` |
| ametis_nivel_01.webp | 111146 | `9849f70de31b5b18f3eb5459dd664a76eec23fcb54087a84a642a18fb4b0152a` |
| ametis_nivel_02.webp | 113800 | `3d37746d848b2c7c6062af7b33ef075dbd2ff8584ba2145c4be972831e2fb6d5` |
| ametis_nivel_03.webp | 140184 | `67bd7cf3be700f5ae2484b45b1d33c1f5fc7b0d20ed70c94b42bd06fd8b92216` |
| ametis_nivel_04.webp | 157902 | `0d2560080f0dc372070c9cf2a9c7932e9127a3c5c8e2fc755e67b0551a56272b` |
| aquaris_nivel_01.webp | 127592 | `b6680c379c510f18ae6d91c735a1231778c7c83045c67f8d56404524abdfc797` |
| aquaris_nivel_02.webp | 149592 | `6b9dfbaf40ee58d9a1d6a79f4c75f0ab953294d2db2eade9823cfe088a2787a1` |
| aquaris_nivel_03.webp | 156472 | `7b664fcd126cdec627bb9b7b1e3a9d4bd80887a97ee46c9786ecbf0c8eef2f56` |
| aquaris_nivel_04.webp | 217224 | `ab6d2d067a3de9655810435fd8588a73d686068d8d85cd60821e41fc2edb9c04` |
| coralim_nivel_01.webp | 147198 | `06217acfcf4506462ebde91e3861c6f95f41e9923848affcc71ac5ab5d4207cb` |
| coralim_nivel_02.webp | 167836 | `5f5c8f08a3cfe266b0f88992550c5ee5f09f78e28c26fbb1fa0fa2fa2b2e3b53` |
| coralim_nivel_03.webp | 233278 | `ab2afe08807ad6b8e33e25de03e0bf5c79dda02f05e232c0da6cc1cc778a6fe1` |
| coralim_nivel_04.webp | 217464 | `91d93b1a33db449108ebc0a2a50722c173be8612095af43fed7f23a77636b63a` |
| florael_nivel_01.webp | 177234 | `facf0d16f3374f97e0ce3d7529249086f5095c19fa7e2b960db4de277fbed4de` |
| florael_nivel_02.webp | 181794 | `d52547ae3532c30b335ef932d9b64db8b33dc92003ed45516242ac7a4910bed4` |
| florael_nivel_03.webp | 226322 | `98602bd8f2df07a42eb9691a3aeb01b350108137513237017f082371e905eb6b` |
| florael_nivel_04.webp | 247746 | `ed5caa9c4d829865b62858acb60462967d7fc906fa00592f9603dc67cb98909d` |
| nyxel_nivel_01.webp | 101980 | `99f473701766d0c0ae8cc313448bfe22e4147294344bd7f9301762f33dd88f33` |
| nyxel_nivel_02.webp | 127354 | `1737baeb856228080aeacea6dcb1ce561682f3094ef6a247ede1e9beebdce201` |
| nyxel_nivel_03.webp | 147476 | `d5e068fb16c04ee338211631977c9dfa591a2da591452619c575e12c534e7333` |
| nyxel_nivel_04.webp | 173202 | `4a57ccc99d39ba4b537e24dc95b771083e58164cf372b029339b042ebfb4cb50` |
| rosalia_nivel_01.webp | 128806 | `4edf230c61a4c09d753e7397ce839b2090d8e1886644e92d887e96f94d1fe7ab` |
| rosalia_nivel_02.webp | 155722 | `810f0d7ce98f851b21157022d6de1731e8782b4eb872ce2a03bf85243de4b34e` |
| rosalia_nivel_03.webp | 162826 | `06ab495a811b331c31cce9b367eb2e4b5d1b151432ee0828b1dab205fa1f36d3` |
| rosalia_nivel_04.webp | 197956 | `0af12023a2e6dc29da7945bd957d29e8025160fa9d79323d67fe632996658f19` |
| rubion_nivel_01.webp | 179900 | `128ea238e4c27e59fb2735ef8e096d584b1b3dc04dee14c6eef2adc0d6ee2f59` |
| rubion_nivel_02.webp | 200668 | `a52d1502b91878c3fab96588a897a86408c43249455c908eaa9fd2bf4545e49e` |
| rubion_nivel_03.webp | 223182 | `af08dec9f57b3c076da8022c3ac7eef47f02148b75b1543771ccdeb4ee166144` |
| rubion_nivel_04.webp | 193598 | `6085536df4aec91d8af5d16427aa85fae45cd3655f71d610ed8a545ffc4acbd3` |
| solis_nivel_01.webp | 127106 | `0b19c0696bca6a3b3581488a40f64e7926599a38fdbb62159b3db319772538cf` |
| solis_nivel_02.webp | 152640 | `7dbb5f60273efc2d8db3db629b314dd6c0d862992bcf4bc222597e3701a80ac1` |
| solis_nivel_03.webp | 193736 | `9f84ea350956cd6c5d273f56baf63a6a00fb920d02581208e82fbc7f318b22b0` |
| solis_nivel_04.webp | 206720 | `3ac8fb2c11ad18049d6a599a2865803a5cb5dc11b46d9890bcddff6cb140cfc4` |
| zefiro_nivel_01.webp | 143078 | `d0d3f47aaff8c688c51ea10f8ab3783f665574486b938c53535b94190cf82bbe` |
| zefiro_nivel_02.webp | 173072 | `9f10d5a18fa1ba11e0185972d3a5883f5c59879b958919efc4ab0a0651adc9a3` |
| zefiro_nivel_03.webp | 191812 | `f9f64eec2903926313bcea51b5f88867eafdc36147a0ff9dc7aaf53a5e82203e` |
| zefiro_nivel_04.webp | 188340 | `c02080af8a0eab313c2d0c0d16a65ffc3df221d5765e221074fff6ea816ccecb` |
