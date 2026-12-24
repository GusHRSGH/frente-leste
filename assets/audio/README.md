# Ostfront | Audio

Combat audio prioritises edited [field recordings](../../docs/FIELD_AUDIO.md) in `field/`. Keep this directory separate from the following generators. Their gun and engine files are fallbacks.

- `tools/compose_battle_audio.py` handles environmental layers (`ambience/bed_*`), wildlife and weather (`ambience/*`), equipment and footsteps (`foley/`), gunfire and impacts (`guns/`) and engines (`engine/`). The command `python tools/compose_battle_audio.py bird` selects sounds whose names start with `bird`.
- `tools/compose_menu_audio.py` handles menu audio in `music/menu_*`, `ambience/menu_*`, `ambience/far_*` and `ui/*`.

`SoundBank` groups numbered variations such as `name_01.ogg` and `name_02.ogg` and avoids immediate repeats. The `LIFE` table in `scripts/audio/ambience_controller.gd` controls when ambient sounds play. See `scripts/fx/sound.gd` for weapon and soldier sounds.

Voice lines are pending. The game checks `voices/de/` and `voices/ru/` for numbered files covering select, move, attack, under_fire, reload, grenade, casualty, capture, retreat and victory.
