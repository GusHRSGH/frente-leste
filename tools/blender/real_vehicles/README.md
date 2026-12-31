# Veículos a partir de modelos reais

Transforma um modelo livre (CC BY, lista em `assets/models/tanks/CREDITS.md`) nas peças que o jogo usa: `Hull`, `Turret`, `Gun_x`, `Hatch`, `Wheel`/`WheelB`, `Sprocket`, `Idler`, `Roller`, `LinkA/B` e `Skirt_L0..R4` (chapas que caem).

1. Baixe os `.glb` para `src/mdl/cand/<oito primeiros caracteres do id>/m.glb` (ou aponte `REAL_SRC`). Os glb antigos do jogo, de onde saem algumas peças feitas à mão, ficam em `oldglb/`. Nada disso vai para o Git.
2. `blender -b --factory-startup -P convert.py -- pz3 draft` mede e tira fotos; sem `draft`, pinta e exporta para `out/`. `python bake.py pz3 t34` faz vários de uma vez.
3. `confs.py` diz, por veículo, o que é torre, canhão, camuflagem, saias e as peças refeitas à mão.
4. Copie `out/*` para `assets/models/vehicles/`, junte as medidas em `measures.json` e rode `python tools/real_vehicles.py`: ele ajusta `data/vehicles.json` (rodas, esteira, torre, boca do canhão, cruzes) sem tocar em blindagem, canhões ou velocidades. Rode de novo depois de `tank_data.py`.

Medidas do jogo que servem de escala (largura, bitola) vêm de `data/vehicles.json`; para repetir uma conversão antiga, aponte `VEH` para o `vehicles.json` da época.

## Veículos leves

Os 18 leves (família 251, 250, 222, Puma, 7/1, Panzerwerfer, Kübelwagen, Horch, BA-10, ZiS-5, Studebaker, GAZ-AAA, Katyusha, M3) são montados à mão com pedaços de modelos livres:

1. `blender -b --factory-startup -P light_parts.py` tira dos modelos de `src/` os pneus e a MG 34 e grava `tyres.blend` (não vai para o Git).
2. `light.py` é a caixa de ferramentas; `light_de.py` e `light_su.py` têm uma função por veículo.
3. `python ld.py sdkfz251 puma` faz rascunhos com fotos em `lv/sheet.jpg`; `python ld.py final sdkfz251 puma` pinta e exporta para `out/`.
4. O passo 4 acima vale igual. A chave `def` em `measures.json` vai direto para o veículo: `seats` são os lugares `[x, piso, z, altura do assento, rumo em graus]`, `doors` são os pontos de subida `[x, z, altura da borda]` e `men` são os tripulantes à vista (posto, quadril, volante ou punhos da arma). Quem desenha a tripulação é `scripts/vehicles/vehicle_crew.gd`; quem embarca e desembarca é `vehicle_ride.gd`.

5. Portas e tampas: depois de reexportar um leve, rode `python leaves.py nome`. Ele recorta as folhas do `.glb` pronto (`Leaf0`, `Leaf1`) com a origem na dobradiça; sem isso a porta fica fechada.
6. Caminhões de tropa: `python tools/blender/real_vehicles/troop_beds.py` tira a lona e a carga, põe piso, bancos e arcos e escreve `seats` e `doors` em `measures.json`. Depois, `tools/real_vehicles.py` e `--import`.

As fichas das unidades são fotografadas no próprio jogo: `godot --path . --resolution 1024x1024 -s res://tools/unit_portraits.gd`.

O que cada veículo faz de próprio está em `scripts/vehicles/tank_traits.gd`.

## Aviões

Os seis aviões (`ju87_stuka`, `il2_sturmovik`, `la5`, `i16`, `he111`, `bf109f`) saem dos `air_*.py`: `air_parts.py` extrai as imagens do modelo, `air_skins.py` repinta (camuflagem, cruzes, estrelas; sem suástica) e `air_plane.py -- NOME PASTA` separa `Body`, `Glass`, `Prop`/`Prop2`, `Bomb` e `Rocket0..7`, com o nariz em -Z. `air_look.py` tira as fotos. O voo e o combate estão em `scripts/core/air.gd`.

## Acabamento de guerra, tralha e números (31/dez/2026)

Vale para qualquer veículo ou canhão, venha de onde vier. Depois do `tank_finish.py` (ou dos passos acima), nesta ordem:

1. `tools/blender/tank_weather.py -- PASTA_LIMPA PASTA_SAIDA id ...` gasta a pintura (lascas, ferrugem, óleo, lama nos vãos, esteira polida). Parte sempre dos mapas **limpos**: rodar em cima do próprio resultado acumula sujeira.
2. Copie os mapas para `assets/models/vehicles/` e rode `tools/blender/stowage_fit.py -- id ...`: raios procuram onde a tralha cabe (`data/stowage.json`) e onde há chapa livre para número e cruz (`data/vehicle_marks.json`). Todos de uma vez: `part=1/3` em paralelo, depois `join`.
3. `--import`, e refaça o cartão do veículo.

A tralha é modelada em `tools/blender/stowage_kit.py` (`kit_de.glb`, `kit_su.glb`); os algarismos em `tools/vehicle_marks.py`. No jogo: `_stow` e `_markings` em `tank_model.gd`.
