# Inventário, corpos limpos e equipamento separado

Pedido (25/dez/2026): o tecido esticava com a animação; peças separadas (uniforme, armas, munição, granadas, mochilas), tela de inventário no modelo do DayZ, coerência entre o que ele tem e o que se vê, troca entre soldados como em Men of War / Gates of Hell. Só a ideia da tela veio desses jogos; arte nenhuma.

## Por que esticava

Os corpos antigos vinham da IA com cinto, porta-cartuchos, bornal e mochila **fundidos no pano**, numa malha só presa aos ossos; a túnica era colada nas coxas. A animação estava certa. Agora o corpo vem só de uniforme, a túnica é uma peça solta da calça, e o equipamento é rígido, por cima.

## Do desenho ao jogo

| Ordem | Ferramenta | O que faz |
|---|---|---|
| 1 | `tools/bare_sheets.py` (Python do ComfyUI) | Tira o equipamento das fichas de `assets/refs/soldiers/` com o FLUX.2 klein: frente, costas e lado em `assets/refs/bare/`, com recorte. `FACE` dá rosto, idade e cabelo de cada um |
| 2 | `tools/bare_men.py` | TRELLIS 2 → `assets/models/soldiers/raw/bare/` (fora do Git) |
| 3 | `tools/blender/rig_bare_soldiers.py -- corpo [--lod=0\|1]` | Fecha a malha, corta a barra da túnica, separa mangas, troca as mãos, pesa os ossos → `assets/models/soldiers/` |
| 4 | `tools/body_paint.py corpo` (Python do ComfyUI) | Projeta as três fotos, tinge o pano na cor de época, escreve `_col/_mask/_nrm/_aux.webp` |
| 5 | `tools/kit_pictures.py` | Foto de cada peça em `assets/refs/kit/` |
| 6 | `tools/kit_models.py` | TRELLIS 2 → `assets/models/gear/raw/` (fora do Git). Bolsas saem sem a segunda passada (em 1024 elas estouram os 6 GB da placa) |
| 6b | `tools/blender/kit_handmade.py` | As 22 peças exatas (cantil, pá, granadas, bibico...) feitas à mão no Blender; se existe o `.blend` em `raw/`, ele vence o do TRELLIS |
| 7 | `tools/blender/kit_pieces.py` | Bolsas ocas são preenchidas e recebem a foto por cima da frente. Tamanho real, malha leve (+ `_far`), textura. `-- gather` junta tudo em `assets/models/gear/gear.glb` e tira forro e jugular dos capacetes (atravessavam o rosto) |
| 8 | `tools/kit_atlas.py` | Uma imagem para todas as peças, correias desenhadas e os ícones de `assets/ui/items/` |
| 9 | `tools/gear_fit.py` | Mede cada corpo e escreve onde cada peça assenta: `data/gear_fit.json` |
| Armas | `gun_icons.gd -- shapes` → `gun_pictures.py` → `gun_skins.py` → `gun_icons.gd` | Foto no contorno exato do modelo, usada como textura dos dois lados; depois o ícone |

Quase todas aceitam `--missing`. Tamanhos e ladrilhos em `tools/kit_table.py`. **Mudou um corpo? Rode 9 de novo.** Depois de tudo, `--import`.

### Acabamento (26/dez/2026)

- **Cabeça e pescoço:** `tidy_head` em `tools/body_paint.py` define a linha do cabelo pela forma (não pelas três fotos), uma cor só de cabelo, garganta e bochecha no tom do próprio rosto, gola sem borda branca nem buraco.
- **Queixo:** `settle_collar` prende queixo e mandíbula inteiros ao osso da cabeça (o rosto olha para −Z no `.glb`). Antes ele ficava meio preso ao pescoço e esticava em ponta quando o homem olhava de lado.

- `soldier_shell.wrap()` não apaga mais as faces escondidas na axila e entre as pernas: era isso que deixava farrapos.
- `split_legs` fecha cada perna da calça como um tubo; `weigh(..., apart)` dá cada uma só ao seu lado (menos no macacão do `su_crew`).
- Axila: `sleeves()` espalha o peso por um palmo (`soft`) e `iron()` alisa as dobras amassadas.
- `body_paint.py`: iguala manchas largas e mantém dobra e costura; tinge o pano com `CLOTH`; pescoço, gola, mãos, botas e cabelo têm máscara própria. Mudou uma máscara? Olhe as mãos, a gola **de trás** e a nuca.
- `kit_atlas.py`: cor do capacete em `STEEL`, lascas de tinta mais fracas. Roda com o Python comum; o `body_paint.py`, com o do ComfyUI.
- **Rosto:** só a foto da frente pinta a cara; a de lado entra da orelha para trás. Misturar as duas dava duas bocas.
- **Calça sob a túnica:** a parte que sobe por dentro usa o pano de baixo dela (`cloth` em `raise_legs`) e é pintada antes, para não apagar o pano certo.
- **Costura da textura:** em `raise_legs` cada aresta guarda a própria posição na textura. Por vértice, um pedaço de pano cruzava o mapa e caía no rosto, no peito e na braçadeira.
- **Gola:** `settle_collar()` (no `body_paint.py`) tira da cabeça o peso do que é pano; parte sempre dos pesos do modelo cru.
- **Preto não é vazio:** `covered()` no `kit_atlas.py` diz onde a peça existe no ladrilho; antes a pala preta do quepe virava cinza.
- **Corte da cabeça sob o chapéu (`cut` no `gear_fit.py`):** no capacete de tanquista vale a altura da testa, não a das abas, senão o rosto some até o olho.

## No jogo

- `scripts/data/item_db.gd`: cada item: nome, tamanho na grade, peso, vaga, grade interna, pilha, `show` (peças visíveis), `hang` (presa no cinto).
- `scripts/units/inventory.gd`: vagas (`worn`), grades (`Box`), pilhas, peso, `issue()` (dotação por função) e `pieces()` (o que se vê). Todo método avisa por `changed`.
- `scripts/units/gear.gd`: junta as peças de um homem numa malha só (guardada por corpo + conjunto) e desenha as correias.
- `scripts/units/ground_heap.gd`: o que está no chão.
- `scripts/ui/inventory_screen.gd`: a tela (tecla L ou botão KIT). A batalha para enquanto está aberta.
- Cabelo: acima da borda do capacete ou boné o corpo não é desenhado (`tuck`: altura da borda na testa, têmpora, orelha e nuca, medida pelo `gear_fit.py`), para não furar a peça. Capacete assenta logo acima da sobrancelha, medido a partir do nariz.
- Lado: `data/factions.json` tem `id` em cada exército; é ele que decide o equipamento. Sem isso um soviético recebia peças alemãs.
- Ícones ficam guardados em `ItemDb.icon()`: textura que ninguém segura some antes do quadro e vira quadrado branco.

## Regras

- A dotação nunca pesa: `load_free` = o que ele recebeu + 5 kg (mínimo 30). Acima disso, até 35 % mais lento e cansa o dobro.
- Sem munição, `draw_spare()` pega a arma das costas ou a pistola.
- Sem pá, cavar rende 55 %.
- A última arma não sai da mão de quem está lutando.
