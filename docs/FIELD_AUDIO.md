# Ostfront | Field recordings

The 106 mono Ogg Vorbis files in `assets/audio/field/` are edits of the recordings below. Credit follows the recordings when redistributed. The code licence does not replace the audio licences.

We used [bghryct's edited excerpts and source manifest](https://github.com/bghryct/TacticalCommand/tree/21b87cbb364aacb2295f8828b0173ff52b183f2a/assets/audio) at revision `21b87cbb364aacb2295f8828b0173ff52b183f2a`. The excerpts were already trimmed, mixed to mono, levelled and encoded. Ostfront applied additional filtering, gain changes, fades, speed adjustments on selected sounds, layered explosions and track noise, crossfaded loops and re-encoding at 44.1 kHz. No endorsement is implied.

## Freesound | [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/)

- YleArkisto (Yle, the Finnish Broadcasting Company archive) / [Mosin rifle and bolt](https://freesound.org/s/255265/), [Maxim](https://freesound.org/s/255270/), [76 mm gun](https://freesound.org/s/332935/), [155 mm gun](https://freesound.org/s/332934/), [incoming shell and impact](https://freesound.org/s/258206/), [grenade and echo](https://freesound.org/s/256300/), [ricochets](https://freesound.org/s/401921/), [tank pass and tracks](https://freesound.org/s/386590/).
- Lubini / [PPSh-41](https://freesound.org/s/338323/), [MP 38](https://freesound.org/s/338046/), [P 38](https://freesound.org/s/338045/).
- juskiddink / [near explosion with debris](https://freesound.org/s/108641/), [distant explosion](https://freesound.org/s/108640/).
- nicStage / [Sherman M4A3E8 engine](https://freesound.org/s/368670/).

## [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)

- Walking.With.Microphones / [Kar98k](https://freesound.org/s/802675/), [bolt](https://freesound.org/s/802673/), [ZiS-3](https://freesound.org/s/556132/), [distant ZiS-3](https://freesound.org/s/634629/).
- MPierluissi / [Garand](https://freesound.org/s/460851/).
- qubodup / [mortar](https://freesound.org/s/184382/).
- sidohzen / [explosion with debris](https://freesound.org/s/165808/).
- USC Sound Effects Library, digitised by Craig Smith / [tank engines and tracks](https://archive.org/details/GOLD_TAPE_15_Tanks_Bulldozers), [machine guns](https://archive.org/details/Red_Library_Guns_Machine), [guns and bullet cracks](https://archive.org/details/SSE_Library_GUNS), [SSE explosions](https://archive.org/details/SSE_Library_EXPLOSIONS), [Red Library explosions](https://archive.org/details/Red_Library_Explosions).

## What you hear

Rifles use Kar98k and Mosin recordings, with separate bolt sounds by faction. The PPSh-41 has its own takes. Shots in a burst follow the weapon simulation. The SFX limiter leaves 2 dB of headroom on that bus.

Some recordings stand in for other weapons. MP 38 covers MP 40, P 38 covers pistols, Garand covers SVT-40, Maxim covers DP-28 and DT, and archive machine-gun shots cover MG 34 and MG 37(t). Anti-tank rifles use shortened artillery transients. Light cannon use modified anti-tank gun shots. Heavy guns use 76 mm recordings, with distant ZiS-3 reports. Shell impacts combine recordings including the 155 mm gun. The motor loops use a Sherman for petrol, a light vehicle for light tanks and a slower half-track for the diesel profile. Track clatter is mixed independently. These are sound design choices, not model-specific historical documentation.

## Additional combat edits

The petrol and track loops were recut from the field recordings to avoid background speech. Six short link impacts in `foley/tread_*.ogg` are filtered edits of those same track recordings and retain the Yle and USC credits above. Tank movement layers them with slower ground contacts. The grass and hard-surface boot variations combine the existing sole, earth, wood and grass sounds. Village streets, rubble and legacy paved road masks stand in for hard surfaces. The main and secondary rural roads use earth.

Indoor and open-field reflections are mixed from the actual shot on separate Godot reverb buses feeding SFX. Exterior echoes are rate-limited by environment. The distant rifle recordings already include their own tails.

The same source manifest linked above supplies the additional rifle reports, Maxim and machine-gun takes, and the following layers. Kar98k, Mosin and SVT variants use alternate field and archive rifle transients. The two machine-gun banks use additional separate shots. Armour stops, penetrations and ricochets use different mixes of the USC breech, steel track, gun and explosion cuts with the Yle shell impacts and ricochets. Wrecks and ammunition detonations use separate edits of the USC explosions, Yle shell and artillery recordings and sidohzen's debris recording. These composites are sound design, not recordings of individual vehicle types. The sources containing CC BY material retain their attribution under CC BY 4.0.

## Winter ambience

Cut by `tools/audio/winter_ambience.py` from Freesound's Ogg versions: mono, filtered, faded and levelled; the wind is crossfaded into a loop.

- DBlover, [Howling winter storm](https://freesound.org/s/505999/). [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
- Walking.With.Microphones, [The creaking of pine trees in the wind](https://freesound.org/s/798280/). [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
- felix.blume, [Dogs barking far with echo in a small village at night](https://freesound.org/s/705299/). [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
- Tomlija, [flock of crows](https://freesound.org/s/98379/). [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).

## Soldier voices

The game uses 36 edited human takes. Actors d, e and f are grouped by cue type. The six historical folders a, b and c contain 193 ElevenLabs free-plan takes for reference only. They require attribution, are restricted to noncommercial use and are excluded from the sound bank and Windows export.

The edits use mono conversion, cuts, filtering, fades, level matching and Ogg Vorbis encoding. Each edited recording retains its source license. German and Russian acknowledgements play over the command channel. Field calls come from nearby units.

- German / boomerangquest, [German Orders](https://freesound.org/people/boomerangquest/packs/14543/), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Movement and advance use [Los, los, los](https://freesound.org/s/237290/), [Los](https://freesound.org/s/237291/) and [Schnell, schnell](https://freesound.org/s/237294/). Crews leaving a vehicle use [Raus, raus](https://freesound.org/s/237293/).
- Russian / qubodup, [Russian Cheeky Soldier Voice](https://freesound.org/people/qubodup/sounds/212429/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Five cuts cover a move order, two fire commands, a response to panic and victory.
- Thogarma, uploaded by balloonhead, [sighting](https://freesound.org/s/443433/), [quickly](https://freesound.org/s/443434/) and [get him](https://freesound.org/s/443436/). [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
- qubodup, [Grunts of pain by military soldiers](https://freesound.org/s/166944/), and marc3122, [Male Screams](https://freesound.org/s/556976/). [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
- Jeuwre, [bereit](https://commons.wikimedia.org/wiki/File:De-bereit.ogg), [Feind](https://commons.wikimedia.org/wiki/File:De-Feind.ogg), [Nachladen](https://commons.wikimedia.org/wiki/File:De-Nachladen.ogg). [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- Church of emacs, [Jawohl](https://commons.wikimedia.org/wiki/File:De-Jawohl.ogg). [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/).
- Longbow4u, [Panzer](https://commons.wikimedia.org/wiki/File:De-Panzer.ogg). Public domain.
- The Shtooka Project, [да](https://commons.wikimedia.org/wiki/File:Ru-да.ogg), [есть](https://commons.wikimedia.org/wiki/File:Ru-есть.ogg), [огонь](https://commons.wikimedia.org/wiki/File:Ru-огонь.ogg). [CC BY 2.0 France](https://creativecommons.org/licenses/by/2.0/fr/).
