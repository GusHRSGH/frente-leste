# Ostfront | Audio

Combat audio prioritises edited [field recordings](../../docs/FIELD_AUDIO.md) in `field/`. Keep this directory separate from the following generators. Their gun and engine files are fallbacks.

- `tools/compose_battle_audio.py` handles environmental layers (`ambience/bed_*`), wildlife and weather (`ambience/*`), equipment and footsteps (`foley/`), gunfire and impacts (`guns/`) and engines (`engine/`). The command `python tools/compose_battle_audio.py bird` selects sounds whose names start with `bird`.
- `tools/compose_menu_audio.py` handles menu audio in `music/menu_*`, `ambience/menu_*`, `ambience/far_*` and `ui/*`.

`SoundBank` groups numbered variations such as `name_01.ogg` and `name_02.ogg` and avoids immediate repeats. The `LIFE` table in `scripts/audio/ambience_controller.gd` controls when ambient sounds play. See `scripts/fx/sound.gd` for weapon and soldier sounds.

See [Soldier voices](../../docs/FIELD_AUDIO.md#soldier-voices) for actor credits. The game uses numbered recordings under `voices/de/` and `voices/ru/`. Each side has several men (`voices/<side>/<man>/<event>_NN.ogg`), and a soldier keeps one of those voices for the whole battle. `scripts/audio/voice_callout_system.gd` gives the floor to one speaker at a time, picks what is worth saying near the view and calls for replies. Command responses are centred. Nearby soldiers shout from their position. Guns and ambience are lowered while somebody speaks.

Small talk between idle men is text only: write it in `tools/soldier_chats.txt` and run `python tools/soldier_chats.py`.

Rifles and machine guns use shuffled sets without replacement. Armour impacts have three outcomes. Vehicle losses and ammunition detonations use separate players so a rifle volley cannot interrupt the blast.
