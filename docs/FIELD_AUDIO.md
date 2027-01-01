# Ostfront | Field recordings

The mono Ogg Vorbis files in `assets/audio/field/` are edits of the recordings below. Credit follows the recordings when redistributed. The code licence does not replace the audio licences.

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

## Men, hatches and more takes (30 Dec 2026)

More takes of falls, boots, cloth, bullet strikes, pistol, fire and engines, and new banks for pain, effort, hard breathing, hatches, cab doors, landing and distant shouting. All from Freesound, each page checked: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/); the names are given as thanks. Cut by `tools/audio/field_cuts.py`; added takes are numbered from 21.

- alegemaate / [bodyfall, land](https://freesound.org/s/364690/).
- Alex_hears_things / [cab door](https://freesound.org/s/379916/), [impact hard, metal](https://freesound.org/s/376665/).
- burbujafilms / [bodyfall](https://freesound.org/s/392008/).
- craigsmith / [step dirt](https://freesound.org/s/480423/), [pistol](https://freesound.org/s/675649/), [petrol](https://freesound.org/s/438121/), [bed fire](https://freesound.org/s/483323/).
- DeqstersLab / [land](https://freesound.org/s/819656/).
- dilsun / [cab door, hatch](https://freesound.org/s/508279/).
- goochiano / [step dirt](https://freesound.org/s/632363/).
- greatmganga / [light](https://freesound.org/s/329800/).
- kyles / [hatch](https://freesound.org/s/407323/).
- launemax / [bodyfall](https://freesound.org/s/250033/).
- leonelmail / [bodyfall, land](https://freesound.org/s/504626/).
- modusmogulus / [impact dirt](https://freesound.org/s/789388/).
- Richard27 / [impact hard](https://freesound.org/s/530209/).
- Rudmer_Rotteveel / [hatch](https://freesound.org/s/718445/).
- saangosu / [step grass](https://freesound.org/s/781080/).
- sherby168 / [breath](https://freesound.org/s/542078/).
- Sheyvan / [impact dirt](https://freesound.org/s/569746/).
- snds_good / [bed fire](https://freesound.org/s/554855/).
- soundandmelodies / [step grass](https://freesound.org/s/852318/).
- SPAudiobooks / [breath](https://freesound.org/s/843335/).
- theoneandtruelybitch / [bed fire](https://freesound.org/s/698209/).
- vadersfear / [breath](https://freesound.org/s/716947/), [breath](https://freesound.org/s/716948/).
- Vrymaa / [cloth](https://freesound.org/s/770050/).
- worthahep88 / [impact dirt](https://freesound.org/s/319222/), [impact dirt](https://freesound.org/s/319216/).

## Wildlife, weather, equipment and aircraft

These replaced the last synthesised sounds of the game. All come from Freesound and are [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/); the names are given as thanks. `tools/audio/field_cuts.py` finds the single calls and blows in each recording, filters, fades, levels and encodes them. Cuts were made from Freesound's Ogg versions.

- alberto59 / [dog](https://freesound.org/s/615258/).
- Andy_Gardner / [bird skylark](https://freesound.org/s/277149/).
- AugustSandberg / [bolt](https://freesound.org/s/508747/).
- bandooga / [bird nightingale](https://freesound.org/s/506015/).
- BeeProductive / [bird sparrow](https://freesound.org/s/383160/), [bird tit](https://freesound.org/s/389404/), [fly](https://freesound.org/s/395593/).
- BillSchaferJr / [rooster](https://freesound.org/s/649270/).
- bmacphail / [optic](https://freesound.org/s/569534/).
- breadparticles / [kit su](https://freesound.org/s/584396/).
- Breviceps / [paper](https://freesound.org/s/447931/).
- bruce965 / [radio](https://freesound.org/s/321906/).
- CapsLok / [kit de, kit rattle](https://freesound.org/s/181924/).
- CharliesFoley / [step snow](https://freesound.org/s/841534/).
- chris_dagorne / [bird cuckoo](https://freesound.org/s/425315/).
- clif_creates / [plane pass](https://freesound.org/s/251971/).
- craigsmith / [plane pass](https://freesound.org/s/437786/), [plane](https://freesound.org/s/437839/), [metal](https://freesound.org/s/481921/), [bed front, far burst](https://freesound.org/s/486027/).
- crcavol / [radio](https://freesound.org/s/154654/).
- Danwardvs / [belt, casing](https://freesound.org/s/205126/).
- deleted_user_11205508 / [bird sparrow](https://freesound.org/s/512805/).
- Department64 / [creak](https://freesound.org/s/95264/).
- dtown1220 / [step snow](https://freesound.org/s/263399/).
- DylanTheFish / [far burst](https://freesound.org/s/455513/).
- dynamique / [kit de, kit rattle](https://freesound.org/s/617023/).
- eddies2000 / [stamp, tap](https://freesound.org/s/448474/).
- faxfaxfax / [bird owl](https://freesound.org/s/655380/).
- felix.blume / [cow](https://freesound.org/s/163727/), [creak, wood](https://freesound.org/s/414115/).
- Filmscore / [hen](https://freesound.org/s/823065/).
- Fission9 / [thunder](https://freesound.org/s/581125/).
- flashdeejay / [wings](https://freesound.org/s/241032/).
- Further_Roman / [bird swallow](https://freesound.org/s/208063/).
- Garuda1982 / [rooster](https://freesound.org/s/627335/).
- giddster / [bird cuckoo](https://freesound.org/s/719066/).
- GirlWithSoundRecorder / [creak](https://freesound.org/s/441041/).
- GrayJoy / [casing](https://freesound.org/s/210102/).
- hoshisato / [bird nightingale](https://freesound.org/s/853566/).
- I.fekry / [stamp](https://freesound.org/s/470710/).
- ibirdfilm / [belt, casing](https://freesound.org/s/128157/).
- IENBA / [kit su](https://freesound.org/s/536187/).
- inspire153 / [bird swallow](https://freesound.org/s/865746/).
- invertedturtle / [cow](https://freesound.org/s/546479/), [cow](https://freesound.org/s/546481/).
- jackmichaelking / [creak](https://freesound.org/s/527838/).
- JKata / [bird woodpecker](https://freesound.org/s/620236/).
- jsbarrett / [rooster](https://freesound.org/s/200334/).
- ken788 / [crow](https://freesound.org/s/386768/).
- Kinoton / [bird skylark](https://freesound.org/s/387426/).
- Kostrava / [far blast, far burst](https://freesound.org/s/320788/), [far blast](https://freesound.org/s/324277/).
- kyles / [breech, metal, wood](https://freesound.org/s/407319/), [shutter](https://freesound.org/s/450381/), [shutter](https://freesound.org/s/455758/).
- launemax / [menu wind](https://freesound.org/s/82558/).
- leosalom / [hen](https://freesound.org/s/234879/).
- mfraczek / [bird nightingale](https://freesound.org/s/476843/).
- Mish7913 / [crow](https://freesound.org/s/741366/).
- moneybags-anon / [handle](https://freesound.org/s/620936/).
- moosegravy / [clip, mag](https://freesound.org/s/431830/).
- morganpurkis / [far gun](https://freesound.org/s/384714/), [far gun](https://freesound.org/s/384715/), [far gun](https://freesound.org/s/384716/), [far gun](https://freesound.org/s/384717/).
- Moulaythami / [click](https://freesound.org/s/842480/).
- Mr_KeybOred / [far blast](https://freesound.org/s/372086/).
- musicradiocreative / [hen](https://freesound.org/s/197103/).
- naturenotesuk / [bird woodpecker](https://freesound.org/s/428146/).
- nayahnaidoo / [fly](https://freesound.org/s/656042/).
- NebulousRoyale / [menu radio](https://freesound.org/s/343740/).
- nickcase / [hen](https://freesound.org/s/553068/).
- nickmaysoundmusic / [thunder](https://freesound.org/s/513250/).
- Nordliecht / [bird cuckoo](https://freesound.org/s/855951/).
- Nox_Sound / [step snow](https://freesound.org/s/613849/).
- odilonmarcenaro / [bird skylark](https://freesound.org/s/851227/).
- Oleh.Ibrahimov / [creak](https://freesound.org/s/620759/).
- Patrick_Corra / [bird owl](https://freesound.org/s/745208/).
- pfranzen / [radio](https://freesound.org/s/528272/).
- phuonglamb / [gust](https://freesound.org/s/738085/).
- pillonoise / [drip](https://freesound.org/s/329578/).
- pillwave / [click](https://freesound.org/s/423957/).
- ProductionNow / [drip](https://freesound.org/s/232300/).
- qubodup / [cow](https://freesound.org/s/181955/), [clip, mag](https://freesound.org/s/855580/).
- Qvantor / [thunder](https://freesound.org/s/879260/), [far blast](https://freesound.org/s/879283/).
- Rae_chuuu / [gust](https://freesound.org/s/792292/).
- rammbostein / [bolt](https://freesound.org/s/263459/), [bolt](https://freesound.org/s/267895/).
- reg7783 / [fly](https://freesound.org/s/321868/).
- richwise / [thunder](https://freesound.org/s/584946/).
- Sacha.Julien / [bird finch](https://freesound.org/s/725328/).
- Sadiquecat / [dog](https://freesound.org/s/737196/), [thunder](https://freesound.org/s/737428/).
- SamsterBirdies / [gust](https://freesound.org/s/565140/).
- SEF7 / [radio](https://freesound.org/s/701330/).
- serøutōnin--deprivəd / [gunfall](https://freesound.org/s/675009/), [handle](https://freesound.org/s/725399/), [handle](https://freesound.org/s/725403/), [gunfall](https://freesound.org/s/755987/).
- shelbyshark / [clip](https://freesound.org/s/508248/).
- soren216 / [paper](https://freesound.org/s/853097/).
- sound368 / [bird owl](https://freesound.org/s/864872/).
- Spaghetto87 / [paper](https://freesound.org/s/731484/).
- SpliceSound / [mag](https://freesound.org/s/153559/).
- spurioustransients / [cow](https://freesound.org/s/513565/).
- Squidems / [paper](https://freesound.org/s/709961/).
- straget / [crow](https://freesound.org/s/404687/).
- studioste / [plane](https://freesound.org/s/818695/).
- Teebee_Deael / [kit de](https://freesound.org/s/626503/).
- TheKingOfGeeks360 / [bird sparrow](https://freesound.org/s/861888/).
- timsc / [step snow](https://freesound.org/s/174907/).
- Travesia_Sonora / [bird finch](https://freesound.org/s/332851/).
- Tribunal01 / [click](https://freesound.org/s/759792/).
- TRP / [thunder](https://freesound.org/s/567728/), [wings](https://freesound.org/s/574656/), [wings](https://freesound.org/s/616623/), [fly](https://freesound.org/s/717567/).
- tsidilin / [bird nightingale](https://freesound.org/s/456208/).
- urupin / [bird finch](https://freesound.org/s/122618/).
- VaderNinja / [bag close, bag open, kit su](https://freesound.org/s/574457/).
- vintage2005 / [bag close, bag open, kit su](https://freesound.org/s/435533/).
- Vrymaa / [shutter](https://freesound.org/s/735344/), [bird owl](https://freesound.org/s/735744/).
- Walking.With.Microphones / [crow](https://freesound.org/s/556233/), [bolt](https://freesound.org/s/802673/).
- zachrau / [bird woodpecker](https://freesound.org/s/867542/).
- Zott820 / [bolt](https://freesound.org/s/370345/).

## Screams and shell bursts

Cut by `tools/audio/field_cuts.py` (kind `take`) from Freesound's Ogg versions, all [CC0](https://creativecommons.org/publicdomain/zero/1.0/): actors and volunteers screaming, moaning and charging, and real blasts, guns, close thunder and falling stone. A shell burst plays four of them together: the crack of the air, the blow, the report itself, and the earth coming down a moment later. The cries are men only; the shriller ones are slowed a little, as on tape, and those that still sounded like a woman or a cartoon were left out. The thunder and the cannon shots only lend their first half second to the crack.

- Jerome_Walter_Bigoli_Bang / [pain](https://freesound.org/s/795435/).
- khenshom / [warcry](https://freesound.org/s/527737/).
- SuddenDice, donated voices / [scream, warcry](https://freesound.org/s/559711/), moan ([1](https://freesound.org/s/558550/), [2](https://freesound.org/s/621872/), [3](https://freesound.org/s/558603/), [4](https://freesound.org/s/643915/), [5](https://freesound.org/s/638232/), [6](https://freesound.org/s/558639/)), pain ([1](https://freesound.org/s/558575/), [2](https://freesound.org/s/621892/)), warcry ([1](https://freesound.org/s/558539/), [2](https://freesound.org/s/643886/), [3](https://freesound.org/s/558484/), [4](https://freesound.org/s/558626/), [5](https://freesound.org/s/558590/)).
- cognito perceptu / [blast crack](https://freesound.org/s/721072/).
- craigsmith / [burst far](https://freesound.org/s/438693/), [moan](https://freesound.org/s/481763/).
- EskildNP / [scream](https://freesound.org/s/876656/).
- esmayorga / [scream](https://freesound.org/s/569083/).
- felix.blume / [blast low, burst big, burst far](https://freesound.org/s/251401/).
- Garuda1982 / [burst far](https://freesound.org/s/613560/).
- loganzsound / [blast crack](https://freesound.org/s/840628/).
- martian / [scream](https://freesound.org/s/530471/).
- qubodup / [blast low, burst big](https://freesound.org/s/182822/), [blast crack, blast low](https://freesound.org/s/187767/).
- The_Sound_Side / [blast low, burst big](https://freesound.org/s/262436/).
- TRP / [blast crack](https://freesound.org/s/574412/).
- TyrantTim / [pain](https://freesound.org/s/800872/).
- unfa / [moan](https://freesound.org/s/610998/).
- WelvynZPorterSamples / [warcry](https://freesound.org/s/621352/).
- wyskoj / [burst big](https://freesound.org/s/530163/).
- Zerono1 / [burst big](https://freesound.org/s/568140/).
- AncientWarrior / [pain, scream](https://freesound.org/s/567989/).
- guamorims / [far shouts, scream](https://freesound.org/s/391365/).
- JD_Brick_Productions / [scream](https://freesound.org/s/745726/).
- JacobMatthews00 / [scream](https://freesound.org/s/845162/).
- Nox_Sound / [pain](https://freesound.org/s/474651/).
- salemaudio / [effort, pain](https://freesound.org/s/803168/).
- Blankened / [pain](https://freesound.org/s/554443/).
- IENBA / [pain](https://freesound.org/s/770124/).
- aphexx_ / [effort, pain](https://freesound.org/s/347337/).
- InfrawaveSound / [effort, pain](https://freesound.org/s/524558/).
- Halgrimm / [effort, pain](https://freesound.org/s/218895/).
- Sebasteks / [pain](https://freesound.org/s/876075/).
- pepsimanfan / [pain](https://freesound.org/s/546123/).
- Kathesound / [moan](https://freesound.org/s/400370/).
- craigsmith / [moan](https://freesound.org/s/675807/).
- WelvynZPorterSamples / [scream](https://freesound.org/s/621386/).

## Men on the run (31 Dec 2026)

Cut by `tools/audio/field_cuts.py` (kinds `foot` and `crowd`), chosen by ear out of three mixes. `foley/run_boot`: whole footfalls with their attack; `run_gear`: what a man carries, low-passed; `run_crowd`: a stereo loop of a group. All from Freesound, each page checked: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/); the names are given as thanks.

- Boots: Vendarro / [gravel forest road](https://freesound.org/s/584321/); kyles / [dirt](https://freesound.org/s/637549/).
- Gear: Puerta118m / [backpack when running](https://freesound.org/s/471616/). Group: dlanders / [group running on dirt](https://freesound.org/s/508410/).

Since the evening of 31 December 2026 `tools/audio/steps.py` makes the boots out of these takes and the older steps credited above: running (`run_<ground>`) and walking (`step_<ground>`) on earth, grass, stone, mud, wood, snow and in water, `run_gear`, `kit_walk` and `crawl`. The takes it starts from are in commit `31db30f`.

## Soldier voices

The soldiers speak only through 22 edited recordings of real people, grouped by cue type; the generated voices were removed on 30 December 2026. A line with few takes rests longer before it is heard again, so most of what a fight sounds like is the real cries listed above.

The edits use mono conversion, cuts, filtering, fades, level matching and Ogg Vorbis encoding. Each edited recording retains its source license. German and Russian acknowledgements play over the command channel. Field calls come from nearby units.

- German / boomerangquest, [German Orders](https://freesound.org/people/boomerangquest/packs/14543/), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Movement and advance use [Los, los, los](https://freesound.org/s/237290/), [Los](https://freesound.org/s/237291/) and [Schnell, schnell](https://freesound.org/s/237294/). Crews leaving a vehicle use [Raus, raus](https://freesound.org/s/237293/).
- Russian / qubodup, [Russian Cheeky Soldier Voice](https://freesound.org/people/qubodup/sounds/212429/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Five cuts cover a move order, two fire commands, a response to panic and victory.
- Thogarma, uploaded by balloonhead, [sighting](https://freesound.org/s/443433/), [quickly](https://freesound.org/s/443434/) and [get him](https://freesound.org/s/443436/). [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
- qubodup, [Grunts of pain by military soldiers](https://freesound.org/s/166944/), and marc3122, [Male Screams](https://freesound.org/s/556976/). [CC0](https://creativecommons.org/publicdomain/zero/1.0/).

## Body and echo of the small arms (31 December 2026)

`tools/audio/dress_guns.py` puts a low thump under the existing takes of Kar98k, Mosin, SVT-40, pistol, MP 40, PPSh-41, MG 34 and DP-28, cuts automatic fire short and levels them all; it must start from the bare takes (commit `93f1f03`), never from dressed ones. It also cuts `field/roll_*`, the echo over open ground that `Sound._roll()` plays after a shot or a burst.

Both come from the USC Sound Effects Library, digitised by Craig Smith, [CC0](https://creativecommons.org/publicdomain/zero/1.0/): the thump from [R30-21 Pistol or Rifle Single Shots](https://archive.org/details/Red_Library_Guns_Misc), the echo from [G35-18 Drawn Out Rifle Shots](https://archive.org/details/GOLD_TAPE_35_Gun_Shots).

## Real tanks (31 December 2026)

Engines and tracks, `run_<tank>_idle` and `run_<tank>_drive`, are made by `tools/audio/engines.py` for thirteen kinds of tank and half-track: slowed or quickened, with a copy an octave lower under them, their bands brought to a balance of their own, looped and mixed. The guns are made by `tools/audio/tank_takes.py`. There is no free recording of most of these tanks; the ones used are:

- Soviet diesels at rest: T-34-85, [video of 6 May 2014 in Luhansk](https://commons.wikimedia.org/wiki/File:6_%D0%BC%D0%B0%D1%8F_2014_%D0%B3%D0%BE%D0%B4%D0%B0,_%D0%9B%D1%83%D0%B3%D0%B0%D0%BD%D1%81%D0%BA._%D0%A2%D0%B0%D0%BD%D0%BA!_%D0%A3%D0%A0%D0%90%D0%90%D0%90%D0%90%D0%90!_(4).ogv) by the channel «Че Гевара», Wikimedia Commons, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
- Soviet diesels on the move: [T-34-85 tanks in Alabino](https://commons.wikimedia.org/wiki/File:T-34-85_tanks_in_Alabino_(31-03-2020).webm), Ministry of Defence of the Russian Federation, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- Most German tanks and the BT-7: nicStage, Sherman E8 [starting and running](https://freesound.org/s/368670/) and [driving](https://freesound.org/s/368671/), CC BY 4.0.
- Light tanks, half-tracks and all tracks: USC Sound Effects Library, digitised by Craig Smith, CC0: `G15-21` light tank, `G15-23` to `G15-26` M4 tanks, and an army tank driving.
- The new layers of `tank_big` and `tank_mid`: USC Sound Effects Library, digitised by Craig Smith, CC0; the guns keep the takes credited above.

## Explosions and glancing shells (31 December 2026)

Made by `tools/audio/blasts.py`: `burst_small`, `burst_big`, `burst_far`, `wreck`, `cookoff` and `armor_skip`. Each take is one or two old recordings of blasts at different speeds, split into six bands, every band led along a curve of its own: a hard blow, then a long low roll. No earlier take of these banks is left.

- USC Sound Effects Library, digitised by Craig Smith, [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/): bombs, grenades and gunfire from the Gold and Red tapes (`R30-06`, `R30-07`, `G33-03`, `G33-07`, `G33-19`, `G33-32`, `G35-15`), a heavy sharp explosion, blows on metal and rifle ricochets.

Sounds a player puts in `sounds_local` are not part of the project and are never committed or built into the game.

## Aircraft (31 December 2026)

Every aircraft has its own engine and its own pass overhead, cut by `tools/audio/field_cuts.py` like the rest; the game shifts the pitch with speed and distance.

- **Ju 87 siren:** the dive-bombers' own, from the German film *Sieg im Westen* (1941), reel 7, 4:48 to 4:57, where Stukas dive on ships in the Channel. US National Archives, [ARC 44317](https://archive.org/details/gov.archives.arc.44317.7), listed there as [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) / public domain. The hiss of the film was lowered around the tones and the steady part made into a loop. It replaces a generated tone.
- craigsmith (USC and Warner libraries), CC0 1.0 / [Stuka engine, also in the He 111](https://freesound.org/s/437771/), [C-47 engine, for the Il-2](https://freesound.org/s/437839/), [radial engine and pass](https://freesound.org/s/437726/).
- Fight2FlyPhoto, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) / [Bf 109 E, DB 601 engine](https://freesound.org/s/142898/), [Bf 109 pass](https://freesound.org/s/143558/), [P-47 pass, for the radial engines](https://freesound.org/s/143560/). Trimmed, filtered and levelled.
- Geldart, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) / [Avro Lancaster passing, for every aircraft going down](https://freesound.org/s/325563/). Trimmed, levelled, sped up towards the end, filtered and overdriven.
- YleArkisto, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) / [Viima trainer of 1939 diving, for the radial engines](https://freesound.org/s/254511/). Trimmed, filtered and levelled.
