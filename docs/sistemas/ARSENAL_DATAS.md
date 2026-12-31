# Arsenal por data

Pedido do usuário (31/dez/2026): tudo historicamente correto. Cada batalha tem uma **data** (`scripts/core/era.gd`): na campanha é a do calendário; fora dela, a linha YEAR do menu (padrão: verão de 1941). Só aparece o que já tinha chegado à frente.

- `data/factions.json`: `era` = quando chegou, `until` = quando sumiu da linha de frente, `before` = o que a mesma carta era antes de `until`.
- `Era.GUNS`: arma na mão do homem e o que ele usava antes. `Era.HEIRS`: tanque e o que ficou no lugar.
- Datas em ano com fração do mês (junho de 1941 = 1941,42). Campo de teste (sandbox): tudo liberado.

Fontes com peso C (enciclopédia, texto moderno), salvo indicação. Datas de retirada (`until`) são **estimativa nossa**.

| Arma | Chegou | Antes dela | Fonte |
|---|---|---|---|
| PPSh-41 | aceita em dez/1940, em quantidade só no outono de 1941 | PPD-40 | [PPSh](https://en.wikipedia.org/wiki/PPSh-41), [PPD](https://en.wikipedia.org/wiki/PPD-40) |
| Mosin com luneta PU | fim de 1942 | Mosin com luneta PE | [PU](https://en.wikipedia.org/wiki/PU_scope), [PE](https://en.wikipedia.org/wiki/PE_scope), [Forgotten Weapons](https://www.forgottenweapons.com/mosin-91-30-pu-soviet-standard-ww2-snipers-rifle/) |
| PTRD-41 | primeiro combate em nov/1941 | caça-tanques com feixe de granadas e garrafa | [PTRD](https://en.wikipedia.org/wiki/PTRD-41) |
| PPS-43 | 1943 | PPSh-41 | [PPS](https://en.wikipedia.org/wiki/PPS_submachine_gun) |
| MG 42, G43, StG 44, Panzerfaust 30 | 1942, 1943, fim de 1943, ago/1943 | MG 34, Kar98k, MP 40 | sem conferência própria ainda |
| Batalhão penal | ordem 227, 28/jul/1942 | não existia | [ordem 227](https://en.wikipedia.org/wiki/Order_No._227) |
| Nebelwerfer 41 | antes de Barbarossa | | [Nebelwerfer](https://en.wikipedia.org/wiki/Nebelwerfer) |
| BM-13 Katyusha | 14/jul/1941, em Orsha, sobre ZiS-6 | não existia | [Katyusha](https://en.wikipedia.org/wiki/Katyusha_rocket_launcher) |
| BM-13N, sobre caminhão americano | depois da metade de 1942 | BM-13-16 no ZiS-6 | idem |
| T-60 | outono de 1941 | T-40 | [T-60](https://en.wikipedia.org/wiki/T-60_tank) |
| BA-64B, GAZ-67B | 1943 | BA-10 | [BA-64](https://en.wikipedia.org/wiki/BA-64), [GAZ-64](https://en.wikipedia.org/wiki/GAZ-64) |
| Sd.Kfz. 250/1 | verão de 1941, primeira versão | | [Sd.Kfz. 250](https://en.wikipedia.org/wiki/Sd.Kfz._250) |
| La-5 | fim de 1942 | I-16 | sem conferência própria ainda |

## Outras correções

- O grupo de fuzileiros não tem atirador de luneta fixo; é mais um fuzileiro. O padioleiro ficou por jogabilidade (na vida real era do pelotão ou da companhia).
- Morteiros de 8 cm com modelo próprio. Na marcha o homem leva só o tubo; placa e bipé são carga dos outros.
- Modelos próprios: PPD-40, Mosin PE, MG 42, StG 44, PPS-43, G43, PTRS-41, Panzerfaust, GrW 34, 82-PM-37 (`tools/blender/small_arms.py`). Os que não têm fotografia por cima usam a cor do próprio material.
- Figuras do inventário: armas saem do modelo (`tools/gun_icons.gd`), cartuchos, granadas e minas de `tools/blender/ammo_icons.py`, com as medidas reais.
- `BM-13-16` nasce de `tools/blender/real_vehicles/katyusha_zis6.py` (cabine do nosso ZiS-5, segundo eixo, lançador).

## Falta conferir

- Forma do Sd.Kfz. 250 e 251 contra a versão de 1941.
- Proporção de MP 40 e PPD por grupo, e quantidade de SVT-40.
- O cartão da Katyusha ainda mostra o caminhão americano em 1941.
