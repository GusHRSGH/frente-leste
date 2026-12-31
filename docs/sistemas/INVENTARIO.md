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
| 3b | `tools/face_paint.py corpo` (Python do ComfyUI, com o ComfyUI ligado) | Fotografa o rosto em cima do relevo da própria cabeça: frente e dois lados em `assets/refs/faces/` |
| 4 | `tools/body_paint.py corpo` (Python do ComfyUI) | Projeta as três fotos, tinge o pano na cor de época, escreve `_col/_mask/_nrm/_aux.webp` |
| 5 | `tools/kit_pictures.py` | Foto de cada peça em `assets/refs/kit/` |
| 6 | `tools/kit_models.py` | TRELLIS 2 → `assets/models/gear/raw/` (fora do Git). Bolsas saem sem a segunda passada (em 1024 elas estouram os 6 GB da placa) |
| 6b | `tools/blender/kit_handmade.py` | As peças exatas (capacetes, cantil, pá, granadas, bibico...) feitas à mão no Blender; se existe o `.blend` em `raw/`, ele vence o do TRELLIS |
| 7 | `tools/blender/kit_pieces.py` | Bolsas ocas são preenchidas e recebem a foto por cima da frente. Tamanho real, malha leve (+ `_far`), textura. `-- gather` junta tudo em `assets/models/gear/gear.glb` |
| 8 | `tools/kit_atlas.py` | Uma imagem para todas as peças, correias desenhadas e os ícones de `assets/ui/items/` |
| 9 | `tools/gear_fit.py` | Mede cada corpo e escreve onde cada peça assenta: `data/gear_fit.json` |
| Armas | `gun_icons.gd -- shapes` → `gun_pictures.py` → `gun_skins.py` → `gun_icons.gd` | Foto no contorno exato do modelo, usada como textura dos dois lados; depois o ícone |

Quase todas aceitam `--missing`. Tamanhos e ladrilhos em `tools/kit_table.py`. **Mudou um corpo? Rode 9 de novo.** Depois de tudo, `--import`.

### Pano, couro e lona (26/dez/2026)

- **Foto do pano:** `tools/cloth_paint.py corpo` (ComfyUI ligado, ~3 min por corpo) fotografa o modelo cru em 4 vistas × 2 metades e o FLUX.2 klein veste essa mesma forma. Sai em `assets/refs/cloth/<corpo>_<vista>_<metade>.png`; o `body_paint.py` exige as 8 de cada corpo. Assim gola, bolso e botão caem onde estão modelados.
- **Peça pano limpo, nunca sujo:** com "gasto" ou "sujo" no pedido, a IA põe gravetos, ferrugem e manchas de sangue. O desgaste vem depois, em `worn()` no `body_paint.py`, cada coisa no lugar em que acontece.
- **Cor:** `CLOTH` no `body_paint.py`, mais `dye`/`depth` no `UNIFORM_SHADER`. Escuro demais no mapa? Suba o `depth`: a luz da batalha é bem mais escura que a do estúdio.
- **Correias e fivelas:** `strap()` no `kit_atlas.py`, tamanho das faixas em `STRIP` no `kit_table.py`; fivela do cinto é uma faixa própria (`de_buckle`, `su_buckle`), presa pelo `also` do cinto. A bandoleira no ombro (`_worn_sling`) usa a faixa do cinto soviético: se mudar a ordem de `STRAPS`, mude lá.
- **Bolsas, latas e madeira:** `aged()` no `kit_atlas.py`.
- **Memória:** cada `body_paint.py` usa uns 2,5 GB. No máximo 4 ou 5 ao mesmo tempo, com o ComfyUI desligado.

### Tamanho da cabeça e luz do rosto (31/dez/2026)

- As cabeças mediam 1/7 do corpo e eram largas e fundas demais (até 21 x 26 cm). `HEAD_SIZE` (`soldier_model.gd`) escala o osso da cabeça; capacete, boné e jugular vão junto porque pendem do mesmo osso. Primeiro foi a 0,87-0,91 e ele achou pequena demais; ficou em 0,94-0,965. Não refaça `gear_fit.json` por causa disso: ele mede no tamanho do modelo.
- `even_light` (`tools/body_paint.py`): iguala a luz larga dos dois lados do rosto, puxa a cor para o tom da pele e limita o claro (sem limite, orelha e queixo ficavam brancos).
- Olho no `UNIFORM_SHADER`: cílio e contorno perdem força quando ficam mais finos que um pixel (`thin`).

### Rostos (26/dez/2026)

Ele reclamou de "4 olhos e afins". A foto de um rosto colada de frente numa cabeça nunca casa com o relevo: pálpebra, nariz e boca da foto caem ao lado dos esculpidos. Agora o caminho é o contrário:

- `tools/face_paint.py` desenha o relevo cinza da cabeça já com a íris no lugar do olho esculpido (`EYES`, medido à mão em milésimos da imagem) e o FLUX.2 klein transforma **esse desenho** em foto. Só entra uma imagem: com uma segunda foto de referência ele muda os olhos de lugar.
- `settled()` acerta os últimos milímetros da pupila; `lay()` mostra ao modelo o perfil já com a frente pintada, para os lados combinarem.
- `wear()` projeta as três fotos; olhos, nariz e boca vêm só da frente. `new_face()` no `body_paint.py` tira a luz da foto, iguala o tom ao pescoço e limpa a linha da gola. Tom de pele de todos: `FACE_TONE`.
- **Nada de hiper-realismo** (pedido dele: "perde a sensação de jogo e cai no vale da estranheza"): `plain()` tira poro e fio de cabelo e reforça as linhas; `shape()` + `new_face()` pintam sombra nas órbitas, vermelho de nariz e bochecha, barba de dias e apagam o branco do olho.
- Corpo novo: meça `EYES` antes. Saiu com o olho fora do lugar? Troque a semente em `SEED`.

### Capacetes (26/dez/2026)

- `steel_hat()` no `kit_handmade.py`: casco, espessura, borda enrolada, forro de couro. No `kit_table.py`, `exact=True` pula o voxel e o recálculo de normais.
- `gear_fit.py` mede o crânio de cada um (escala), põe a borda na sobrancelha (altura acima do nariz) e desenha a jugular no rosto (`chin_strap`). A peça extra vai em `also`.
- `tuck.w` negativo = aço: o shader escurece a testa sob a aba (`shade`) e só o aço recebe lama.

### Quepes, boina e gorro de tanquista (30/dez/2026)

- Feitos à mão em `kit_handmade.py` (`peaked_cap`, `su_tanker`, `de_beret`), desenhados em volta de uma cabeça padrão (`HEAD_X`, `HEAD_Y`) com a borda da frente em z = 0. No `kit_table.py`, `keep=True` guarda essa origem e assa cada face com a própria cor.
- `HATS` no `gear_fit.py`: altura da borda sobre o nariz, na frente e atrás; largura e fundo saem da cabeça de cada um, no anel inclinado onde o chapéu fecha. Não meça a partir do topo do crânio: o cabelo engana.

### Fardas e mangas (30/dez/2026)

A farda é um item (`slot` "uniform" em `item_db.gd`); a aparência e o sorteio ficam em `scripts/units/wardrobe.gd`.

- `SUITS`: cor da túnica e da calça (linear), tipo (`kind`: ameba, mangas de camisa, poncho de lona, marinheiro), gola e chance de manga arregaçada. O shader recolore o corpo pela luminosidade da pintura (`tone` em `data/bare_arms.json`) e veste o poncho e o macacão empurrando os vértices.
- `COMPANIES`: o que cada depósito tinha. A **esquadra** sorteia o depósito (`company`), depois cada homem sorteia farda e chapéu (`dress`). Em 1944 não há guarda de fronteira nem SSh-36.
- Estampas: `tools/camo_cloth.py` (desenho nosso). Ícones: `tools/wardrobe_icons.py`. Peças de cabeça novas: `kit_handmade.py` → `kit_pieces.py` → `gather` → `kit_atlas.py` → `gear_fit.py`.
- Mangas: `scripts/units/bare_arms.gd` corta a manga do corpo e faz o rolo e o antebraço; `tools/sleeve_cloth.py` mede pano e pele de cada corpo. `warm()` prepara tudo no carregamento.
- Farda nova: uma linha em `SUITS`, uma em `item_db.gd`, a parte dela em `COMPANIES`, a tradução e o ícone.

O que a pesquisa mostrou: M36 com gola verde-garrafa e calça cinza-pedra, M40 toda feldgrau, as duas misturadas em 1941 ([Wikipedia](https://en.wikipedia.org/wiki/Uniforms_of_the_German_Army_(1935%E2%80%931945))); SSh-36 ainda distribuído até 1943 ([Wikipedia](https://en.wikipedia.org/wiki/SSh-36)); ameba desde 1938 ([Camopedia](https://camopedia.org/index.php/USSR)); guarda de fronteira com copa verde ([Under the Red Star](https://undertheredstar.com/border.htm)). **Fora:** blusas camufladas alemãs (1942) e SS. **Sem confirmação em fonte:** cor dos macacões de tanquista, brim verde no front em 1941 e a proporção de cada farda (escolha nossa).

### Acabamento (26/dez/2026)

- **Cabeça e pescoço:** `tidy_head` em `tools/body_paint.py` define a linha do cabelo pela forma (não pelas três fotos), uma cor só de cabelo, garganta e bochecha no tom do próprio rosto, gola sem borda branca nem buraco.
- **Queixo:** `settle_collar` prende queixo e mandíbula inteiros ao osso da cabeça (o rosto olha para −Z no `.glb`). Antes ele ficava meio preso ao pescoço e esticava em ponta quando o homem olhava de lado.

- `soldier_shell.wrap()` não apaga mais as faces escondidas na axila e entre as pernas: era isso que deixava farrapos.
- `split_legs` fecha cada perna da calça como um tubo; `weigh(..., apart)` dá cada uma só ao seu lado (menos no macacão do `su_crew`).
- Axila: `sleeves()` espalha o peso por um palmo (`soft`) e `iron()` alisa as dobras amassadas.
- `body_paint.py`: iguala manchas largas e mantém dobra e costura; tinge o pano com `CLOTH`; pescoço, gola, mãos, botas e cabelo têm máscara própria. Mudou uma máscara? Olhe as mãos, a gola **de trás** e a nuca.
- `kit_atlas.py`: cor do capacete em `STEEL`, lascas de tinta mais fracas. Roda com o Python comum; o `body_paint.py`, com o do ComfyUI.
- **Calça sob a túnica:** a parte que sobe por dentro usa o pano de baixo dela (`cloth` em `raise_legs`) e é pintada antes, para não apagar o pano certo.
- **Costura da textura:** em `raise_legs` cada aresta guarda a própria posição na textura. Por vértice, um pedaço de pano cruzava o mapa e caía no rosto, no peito e na braçadeira.
- **Gola:** `settle_collar()` (no `body_paint.py`) tira da cabeça o peso do que é pano; parte sempre dos pesos do modelo cru.
- **Preto não é vazio:** `covered()` no `kit_atlas.py` diz onde a peça existe no ladrilho; antes a pala preta do quepe virava cinza.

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
