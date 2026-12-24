# Áudio do Frente Leste 1941

Tudo é sintetizado por scripts nossos; nada é gravação. Edite o script, não o arquivo:

- `tools/compose_battle_audio.py`: `ambience/bed_*` (vento, folhas, chuva, rio, fogo, front), `ambience/*` (pássaros, bichos, rangidos, trovão), `foley/` (pano, kit, botas, ferrolho), `guns/` (tiros perto/média/longe, eco, explosões, impactos) e `engine/`. `python tools/compose_battle_audio.py bird` refaz só os que começam assim.
- `tools/compose_menu_audio.py`: música e sons do menu (`music/menu_*`, `ambience/menu_*`, `ambience/far_*`, `ui/*`).

O `SoundBank` agrupa `nome_01.ogg`, `nome_02.ogg`... e nunca toca a mesma variação duas vezes seguidas: para variar mais, basta pôr outro número. Quando cada som ambiente aparece (lugar, hora, chuva, vento, calma, descanso) está na tabela `LIFE` de `scripts/audio/ambience_controller.gd`. Tiros e soldados: `scripts/fx/sound.gd`.

Vozes ainda não existem. O jogo já procura por `voices/de/` e `voices/ru/`: select, move, attack, under_fire, reload, grenade, casualty, capture, retreat, victory (`_01.ogg`...).
