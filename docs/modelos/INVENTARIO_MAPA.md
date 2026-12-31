# Inventário do mapa e dos tanques (24/dez/2026)

Mapa jogável: `eastern_sector_1941` (1,2 km). Tudo aqui é de época; nada vem de Gates of Hell, Call to Arms, Men of War ou Defilade.

## Fontes e licenças

| Origem | O que é | Licença |
|---|---|---|
| **Scripts nossos no Blender** (`tools/blender/`) | Tanques, armas, `assets/models/props/ww2/` | Nossa |
| **Imagem → 3D** (TRELLIS 2 no PC, `tools/comfy_batch_world.py` + `prep_world_props.py`) | Casas brancas (khata), igreja, poço, trator, `assets/models/props/world/` | Imagens de entrada geradas pelo usuário no Google Flow; TRELLIS 2 é MIT |
| **Desenho em Python** (`tools/foliage_cards.py`) | Folhas, capim, junco e trigo (`assets/textures/foliage/card_*.png`) | Nossa |
| **Poly Haven / ambientCG** | Texturas de chão | CC0 (ver os `CREDITS.md` em `assets/textures/`) |

## Props e o que cada um faz no jogo

A tabela completa fica em `KINDS`, no `scripts/world/props/prop_field.gd` (tamanho, vida, passagem, se o tanque derruba, distância em que some). Quem decide onde cada um vai é o `set_dresser.gd`.

| Grupo | Itens | Origem |
|---|---|---|
| Militar | caixas de munição alemãs e soviéticas, caixa aberta, pilhas, tambores, galões, ouriço, barraca, arame, revestimento de trincheira, estrado, escada | Blender |
| Militar | sacos de areia (reto e curvo), bunker de toras | IA |
| Casas | 2 khatas, 3 izbás de toras (`log_izba_a/b/c`), celeiro do kolkhoz e igreja (`tools/blender/props/houses.py`); galpão de toras e de barro | Blender |
| Quintal | portão, cerca de ripas, poço com telhadinho, esterco, cepo de lenha, rebolo, quadro de avisos, grade de arado | Blender |
| Quintal | cerca de tábua, de vime e de varas, muro de pedra, barris, banco, cocho, colmeias, casinha, adega, lenha | Blender |
| Quintal | carroças, palheiro, pilha de toras, poço, trator | IA |
| Estrada | postes inteiros e quebrados, com fio | Blender |
| Destruição | caminhão, T-26, BT-7 e Pz 38(t) destruídos, casa queimada, vigas, entulho | Blender |
| Rastro da guerra | maca, túmulo alemão e soviético, carroça e trouxas de refugiados, tronco arrebentado | Blender |
| Destruição | ruínas de tijolo, parede solta, fábrica | IA |

## Como o mapa é gerado

`world_pipeline.gd` chama, nesta ordem: rio (`hydrology_gen`), vilas e ruas (`settlement_gen`), estradas (`road_network`), lotes, campos e cercas vivas (`parcel_gen`), mata e marcas da guerra (`war_traces`). O `map_validator.gd` dá nota de 0 a 100; abaixo de 88 tenta outra vez (até 7) e fica com a melhor.

- Cada lote (`layout["plots"]`) guarda casa, portão, galpão, canteiros e árvores. O `set_dresser.gd` só põe coisas a partir dele: nada é espalhado por sorteio.
- `ground_plan.gd` pinta o chão fino (estrada, quintal batido, canteiro) numa textura de 2048 px.
- `tools/map_audit.gd` (`FROM`, `COUNT`, `OUT` no ambiente) dá a nota de várias sementes e desenha a planta de cada uma. Em 24/dez/2026: 36 sementes, nenhuma com erro, média 94,7; duas sem kolkhoz.
- Madeira dos props: `tools/wood_grain.py` + UV no sentido do veio, feita no `ww2_props.py`.

## Rastro da guerra (30/dez/2026)

Pedido dele: guerra mais "sombria e suja". O plano sai de `war_traces.gd`; cada coisa tem motivo:

- `_barrage`: a luta pela travessia. Crateras dos dois lados, um tanque queimado de cada lado, mortos, capacetes e fuzis largados, troncos arrebentados.
- `_aid_post`: macas e 4 a 6 túmulos na ponta de fora da rua de cada vila, nunca dentro do trigo.
- `_refugees`: carroças e trouxas na estrada a leste. **Não há civis**: não existe modelo, só o que largaram.
- `fallen.gd` põe os mortos (física de verdade, assentada no carregamento), as carcaças (`TankModel` queimado, vira cobertura e bloqueia o caminho) e os objetos soltos.
- Água na cratera: `add_pool` e `finish_pools` em `battle_scars.gd`, desenhada no shader do chão. Disco de malha ficou feio. `bare_ground` é terra pisada, sem fuligem.
- Sujeira no homem: `spatter` e `add_gore` em `soldier_model.gd`, desenho em `UNIFORM_SHADER`.
- Garoa em 3 de cada 5 batalhas de dia (sorteio pela semente) e cinza perto do fogo: `weather.gd`.
- Auditoria: 36 sementes, nenhuma com erro, média 94,2.

## Vegetação

`organic_trees.gd`: carvalho, bétula, choupo, salgueiro, pinheiro, abeto, macieira, arbusto e árvore morta. O `village.gd` escolhe pelo lugar: pomar em fileira, choupo na beira da estrada, salgueiro no rio, mata misturada, árvore quebrada onde caiu artilharia. Capim e trigo (`grass_field.gd`) existem só em volta da câmera.

## Terreno do lugar (campanha)

`WorldPipeline.country` = {`woods`, `fields` (0 a 1), `town` (0 aldeias menores, 1 cidade pequena, 2 cidade grande), `marsh`}. Vazio = o mapa de sempre. Mata até 46% do mapa, árvores um pouco mais espaçadas quando há muita; cidade grande ganha ruas laterais e lotes estreitos (`plan_quarters` em `settlement_gen.gd`), 140 a 170 casas. Clareira de mata fechada é campina, sem trigo nem terra arada. Conferir: `COUNTRY=woods:0.9` no `tools/map_audit.gd`.

## Tanques

- Modelos por peças: casco, torre, canhão, escotilha, rodas, motriz, tensora e elos separados, cada um com o seu pivô.
- Refeitos em 24/dez/2026: torre com cantos arredondados, para-lamas acima da esteira, visores, soldas, rebites, molas e rodas próprias de cada tanque. De 14 a 23 mil triângulos por modelo, com todas as variantes dentro.
- `tools/blender/tank_finish.py` faz o acabamento de todos: tira faces escondidas, abre a malha numa textura só e assa cor, relevo e brilho (`<id>_col/_nrm/_orm.webp`). O `PAINT_SHADER` (em `tank_model.gd`) põe por cima poeira, lama e queimado.
- `TANK_DRAFT=1` assa um rascunho rápido, só para conferir a forma.

## Testes desta rodada

- `tools/map_check.gd` (modos `props|move|fight|grid`): bala, cobertura e quebra de cada prop; gente e tanque atravessando a vila; combate de perto; chão alcançável.
- `tools/world_shots.gd`: fotos sempre das mesmas câmeras, com tempo de quadro (`--cams=tank`, `--quality=0..2`).
- RTX 4050, 1600x900: 5,7 a 6,4 ms (baixa), 6,6 a 7,5 ms (média), 7,5 a 8,7 ms (alta). Não medido em placa mais fraca.

**Bugs antigos corrigidos:** no mapa de 1,2 km a célula de navegação tem 2 m, e os obstáculos eram marcados como se tivesse 1 m: gente atravessava casa e não havia cobertura junto dela. O rio também não bloqueava. Hoje se atravessa só pelas três pontes, por cima do tabuleiro (`terrain.decks`).

## Lacunas

- Dois tanques de frente na mesma rua desviam cada um para a sua direita, mas uma fila de tanques na vila ainda engarrafa.
- A borda do mapa continua com a moldura de maquete; o terreno em volta agora segue a altura da borda.
- Saíram do mapa em 24/dez/2026, por parecerem fracos de perto: tanques destruídos (`wreck_*`), `ruin_wall`, `ruin_a/b`, `factory_ruin`, `bunker`, `tent`, `cellar` e `burnt_beams`. Voltam se forem refeitos.

- **Referências de tanque do Google Flow:** não estão neste PC. Sem elas, não há base do Modddif.
- **Modddif:** os termos proíbem robô ou script usando a conta, então quem gera é o usuário. No plano grátis, imagens enviadas e projetos ficam públicos sob CC BY e podem treinar IA; licença própria só no plano pago. Conferir de novo antes de publicar: https://app.modddif.com/legal/terms
- Um modelo do Modddif precisa chegar em `.glb`, com casco, torre, canhão e rodas separados (ou separáveis), para virar as peças da lista acima.
- Os mapas antigos continuam com os props velhos.
