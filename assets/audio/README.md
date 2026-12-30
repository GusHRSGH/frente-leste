# Ostfront | Audio

Every sound is a recording under a free licence. Sources and credits are in [Field recordings](../../docs/FIELD_AUDIO.md).

- `tools/audio/field_cuts.py` cuts wildlife, weather, equipment, paper, radio and aircraft from Freesound recordings. `tools/audio/field_cuts.json` says which recording goes into which sound. Run `python tools/audio/field_cuts.py <folder with the downloads> foley/bolt` to redo one of them.
- `tools/audio/winter_ambience.py` does the same for the winter map.
- `field/` holds weapons, engines, armour hits and aircraft; `guns/` holds echoes and bullet impacts.
- `tools/compose_songs.py` plays the menu's marches on recorded instruments. `tools/compose_laments.py` does the three laments (`menu_elegy`, `menu_lacrimosa`, `menu_chorus`) with a choir of recorded singers (`tools/choir.py`). No audio in the game is synthesised.

`SoundBank` groups numbered variations such as `name_01.ogg` and `name_02.ogg` and avoids immediate repeats. The `LIFE` table in `scripts/audio/ambience_controller.gd` controls when ambient sounds play. See `scripts/fx/sound.gd` for weapon and soldier sounds.

See [Soldier voices](../../docs/FIELD_AUDIO.md#soldier-voices) for actor credits. The game uses numbered recordings under `voices/de/` and `voices/ru/`. Each side has several men (`voices/<side>/<man>/<event>_NN.ogg`), and a soldier keeps one of those voices for the whole battle. `scripts/audio/voice_callout_system.gd` gives the floor to one speaker at a time, picks what is worth saying near the view and calls for replies. Command responses are centred. Nearby soldiers shout from their position. Guns and ambience are lowered while somebody speaks.

Small talk between idle men is text only: write it in `tools/soldier_chats.txt` and run `python tools/soldier_chats.py`.

Rifles and machine guns use shuffled sets without replacement. Armour impacts have three outcomes. Vehicle losses and ammunition detonations use separate players so a rifle volley cannot interrupt the blast.
