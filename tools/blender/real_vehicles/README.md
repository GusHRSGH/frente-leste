# Veículos a partir de modelos reais

Transforma um modelo livre (CC BY, lista em `assets/models/tanks/CREDITS.md`) nas peças que o jogo usa: `Hull`, `Turret`, `Gun_x`, `Hatch`, `Wheel`/`WheelB`, `Sprocket`, `Idler`, `Roller`, `LinkA/B` e `Skirt_L0..R4` (chapas que caem).

1. Baixe os `.glb` para `src/mdl/cand/<oito primeiros caracteres do id>/m.glb` (ou aponte `REAL_SRC`). Os glb antigos do jogo, de onde saem algumas peças feitas à mão, ficam em `oldglb/`. Nada disso vai para o Git.
2. `blender -b --factory-startup -P convert.py -- pz3 draft` mede e tira fotos; sem `draft`, pinta e exporta para `out/`. `python bake.py pz3 t34` faz vários de uma vez.
3. `confs.py` diz, por veículo, o que é torre, canhão, camuflagem, saias e as peças refeitas à mão.
4. Copie `out/*` para `assets/models/vehicles/`, junte as medidas em `measures.json` e rode `python tools/real_vehicles.py`: ele ajusta `data/vehicles.json` (rodas, esteira, torre, boca do canhão, cruzes) sem tocar em blindagem, canhões ou velocidades. Rode de novo depois de `tank_data.py`.

O que cada veículo faz de próprio está em `scripts/vehicles/tank_traits.gd`.

## Aviões

Os seis aviões (`ju87_stuka`, `il2_sturmovik`, `la5`, `i16`, `he111`, `bf109f`) saem dos `air_*.py`: `air_parts.py` extrai as imagens do modelo, `air_skins.py` repinta (camuflagem, cruzes, estrelas; sem suástica) e `air_plane.py -- NOME PASTA` separa `Body`, `Glass`, `Prop`/`Prop2`, `Bomb` e `Rocket0..7`, com o nariz em -Z. `air_look.py` tira as fotos. O voo e o combate estão em `scripts/core/air.gd`.
