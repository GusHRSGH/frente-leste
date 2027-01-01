# Ostfront | Field manual

[Home](../README.md) · [Controls](#controls) · [Operations](#operations) · [Objectives](#objectives) · [Armour](#armour) · [Testing](#modding-and-testing)

## Start a battle

Open `project.godot` in [Godot 4.3 Standard](https://godotengine.org/download/archive/4.3-stable/), wait for the first import and press **F5**. If you already have a Windows build, launch its executable directly.

Press any key at the opening to see the whole halt. Everything in it that carries a steel tag is an option: click the tag or the men themselves, or use the arrow keys and Enter. Esc takes you back.

| In the picture | Option | Purpose |
| --- | --- | --- |
| The officers at the map | Grand Campaign | The whole Eastern Front, with a battle wherever you lead one. |
| The halted tank | Skirmish | Up to three commanders a side, each with points of his own. |
| The man at the signpost | Custom Battle | Your map, rules, side and army. The year decides which weapons and vehicles exist. |
| The smokers by the cart | Sandbox | Lay out both armies by hand. |
| The lookout | Watch a Battle | The computer leads both sides. |
| The signaller | Options | Display, sound, game and keys. |

**Quick Battle** at the lower right repeats the last battle you set up. Field Manual, News, Credits, Dev Mode and Quit are on the bar at the lower left.

A battle is set up one step at a time, and the plate on the left keeps what you have chosen. The numbered tabs jump between the steps. **Make a Map** opens the map generator. **Map Number** fixes the number a field grows from, so that you get the same one again.

### Deployment

In Platoon Battle, you have 1,500 points. Click a card to add a unit or right-click to remove it. **Auto** draws a force and **Clear** empties the roster. Unspent points become reserves. Difficulty sets the opposing budget to 80%, 100% or 120% of yours.

Point at a unit card to read what those men wore in 1941 and in which document it stands. **Open** shows that document in your browser. In battle the same file, in short, is in the tooltip of the reinforcement cards.

Select a card and click inside the dashed deployment boundary. Hold Shift to keep placing the same unit type or right-click to cancel. Units reposition immediately inside the deployment zone before combat begins. Give your first orders while paused, then press Space.

## Controls

These are the default bindings. Reassign keys in Options except for number keys, Esc and mouse inputs.

| Input | Action |
| --- | --- |
| Left-click a soldier or a flag | Select the whole squad, or the tank. Click empty ground to deselect. |
| Double-click a soldier | Select only that soldier. |
| Left-drag / Shift | Draw a selection box. Shift adds units or removes those already selected. |
| 1–9 or unit card | Select a squad, tank or group. Double-tap or double-click to move the camera there. |
| Ctrl + 1–9 | Save the selection as a group. |
| Backtick | Select everybody. |
| Right-click terrain | Move and seek nearby cover on arrival. |
| Right-click a visible enemy | Concentrate fire on the target. |
| Right-click a flagpole | Send up to two soldiers to raise the flag. The others cover them. |
| Right-click a house | Occupy its doors and windows. |
| Right-drag | Draw a formation line. Soldiers keep their relative order. |
| Shift + right-click | Queue waypoints. Soldiers seek cover at the final destination. |
| Hold right mouse button | Open the order wheel and release over a command. Ghosts show where everybody will stand and which way tanks and guns will face. |
| U | Assault: half the squad fires while the other half runs. With a loaded transport selected: everybody out. With a towing vehicle: unhook the gun. |
| R / Y | Run without stopping, or sneak crouched. |
| I / O | Defend a position, or fall back to one. |
| G | Throw a grenade with the nearest selected soldier or order four mortar rounds. |
| Z / X / C / V | Stand, crouch, go prone or choose stance automatically. |
| H | Hold position without seeking cover. |
| J | Start or stop digging at the current position. Use Dig In on the wheel to pick another site. |
| K | Send one or two of the selected soldiers to raise the nearest flag, or stop them. |
| B / N | Open the reinforcement cards or fire support. |
| T | Take or release direct control of a selected soldier, tank or field gun. |
| M | Toggle the minimap. Left-click it to move the camera or right-click to send units. |
| WASD / arrows | Pan the camera, faster with Shift. Edge scrolling is optional. |
| Q / E or middle-drag | Rotate the camera. |
| Shift + middle-drag | Drag the ground. |
| Wheel | Zoom on the place under the mouse. |
| F | Follow the selected soldier, squad or tank from close behind; again (or Esc, or moving the camera) to stop. The wheel comes closer and the middle button looks round. |
| Tab / Shift + Tab | While following: the next / previous man, squad or tank. |
| Space | Pause or resume. Orders remain available during a pause. |
| Minus / equals | Decrease or increase speed through 0.5×, 1×, 2× and 4×. |
| F1 / F3 | Hide help or toggle performance information. |
| Esc / F9 | Open the pause menu or restart. |

The orders U, R, Y, I, O and G wait for a click that says where. Press the same key again to use the place under the mouse, hold Shift to keep the order in hand, or right-click to cancel. The same orders are buttons above the unit cards while something is selected.

The pointer shows what a right-click will do: move, take cover, attack or occupy a house. A pale ghost of each selected soldier shows where he will stand and in which posture; a green ghost is in cover. Options / Game turns the ghosts off. After an order, a ring marks each soldier's destination. Red lines show who the selected soldiers are firing at.

Symbols appear over a soldier only when something is wrong: wounded, in panic, falling back, out of ammunition, suppressed or reloading. Names appear under the mouse or from very close.

Pausing preserves the selected speed. New contact after a lull or the appearance of a tank can return speed to 1×. Disable this behaviour in gameplay options.

## Operations

| Mode | Objective |
| --- | --- |
| Platoon Battle | Break the opposing platoon before yours collapses. |
| Skirmish | Point capture with one to three commanders a side, you and the computer. Its own page under PLAY: set level (Easy to Veteran) and taste (balanced, infantry, armour, guns) for each computer, starting points, income and length. You command only your own men; allies fight by themselves. |
| Capture Points | Control five flags and spend command points on reinforcements. |
| Hold the Line | Defend the village against five, six or seven waves, depending on difficulty. |
| Last Stand | Survive endless waves and beat your saved record. |
| Breakthrough | Take three successive lines. Each capture adds time and points. |
| Defence in Depth | Hold those lines until the attacker runs out of time. |
| The Crossing | Accumulate four minutes of control over the central objective. |
| Meeting Engagement | Contest three flags as both armies arrive in three waves. |
| Encircled | Get half your men across the exit line while under attack from both directions. |
| Raid | Send one or two men to the pole of each of three depots to set the charges, then leave within ten seconds. The first explosion alerts the enemy. |
| Armour Clash | Spend up to 2,600 points on a force of up to seven tanks per side. |

### Grand campaign: your army

Choose one of five armies when you start. It holds its front by itself. Press **O** and drag an arrow to plan an offensive, let it prepare, then press **G**. **B** draws a line to fall back to, **L** the stretch of front to hold. Two arrows that meet surround the enemy between them. More in [Eastern Front](EASTERN_FRONT.md#your-army).

### Grand campaign: your company

Select a formation on the campaign map to see its roster.

- **Veterans.** Crews and soldiers who survive a battle with kills to their name come back in the next one.
- **Refit & Repair** at a depot fills ammunition, fuel and food, lifts morale and repairs up to four tanks. Once every 12 hours.
- **Promote Veterans** costs food and men, and raises experience and morale.
- **Attachments** are bought at a depot, up to three per company. They fight in every battle of that company until they are destroyed. In a meeting engagement some of them arrive with the later waves.

| Campaign | Germany | Soviet Union |
| --- | --- | --- |
| 1941 | PaK 36, Sd.Kfz. 7/1, Sd.Kfz. 251/2 mortar, Sd.Kfz. 222 | 45 mm gun, GAZ-AAA 4M, BM-13 Katyusha, KV-2 |
| 1944 | PaK 40, Wirbelwind, Panzerwerfer, Sd.Kfz. 251/16 | ZiS-3, GAZ-AAA 4M, BM-13 Katyusha, OT-34 |

Detach half shares the attachments out between the two halves. Combine brings them together.

### Grand campaign: one soldier

"Fight it as one soldier" on the campaign's first sheet. Choose the operation and side, a man, and two rules: what happens if you fall (another man takes over, wounded and back, one life) and if you disobey (nothing, trust and promotion, arrest and penal company).

On the map the clock runs for both armies and you only watch. "On to the next fight" jumps to the day his battalion goes in. The sheet keeps the squad, the diary, the dead, and transfers to another job.

| Key in battle | What it does |
|---|---|
| Mouse, left button | Look and aim, fire |
| Right button | Sights. With a mortar: see where the rounds fall |
| W A S D, Shift | Move, sprint |
| Z X C | Stand, crouch, lie down |
| Space | Over a fence or wall |
| V | Third or first person |
| R, G | Reload, grenade |
| F | Bandage a comrade, raise a flag, man a gun, take ammunition |
| E | Drag a wounded man, and let go. At the anti-tank gun: have it towed forward |
| B, H | Bandage yourself, dig in |
| Wheel | Range of the mortar |
| Tab | The squad |
| 1 2 3 4 | As a sergeant: follow, hold, attack there, on their own |
| K | Give up, when you lie wounded |
| Esc | Pause |

A yellow diamond on the compass and in the field shows where the sergeant wants you. Chevrons are your comrades; a red cross is one who bleeds.

## Objectives

Germany starts with the flags nearest its map edge, the Soviet side with those nearest its own. The middle is neutral. Standing in the circle takes nothing. Select one or two soldiers and right-click the flagpole, or press K for the nearest one: they go to the rope and haul. An enemy flag has to come down before yours goes up.

| Men at the rope | Lower the enemy flag | Raise your own |
| --- | --- | --- |
| One | 18 s | 28 s |
| Two | 10 s | 16 s |

There is room for two. If you send a whole squad, the others take cover around the pole. A soldier at the rope cannot shoot. Under heavy fire, or with an enemy closer than 25 m, he lets go and the flag stays where it is. He goes on when it is quiet. Tanks and their crews cannot raise a flag. A yellow circle means both sides are present.

Each side starts with 500 victory points. Holding fewer flags drains your total. A wider gap accelerates the loss, and casualties cost points too. Reach zero and you lose. After 40 minutes, the higher score wins.

Command points accumulate faster for each flag held. Press B to order riflemen, assault troops, machine-gun teams, snipers, stretcher bearers or tanks. They march or drive in from your own edge of the map, so allow about a minute until they reach their place. Each side can field up to 60 soldiers and four tanks in this mode.

## Terrain and visibility

Choose the map in Customize:

- **Eastern Sector 1941.** A 1,200 m field crossed by a river, with villages, wheat and woods.
- **Winter Steppe.** Open snow with ploughed roads. Use the yards, snow fences, wrecks and rifle pits as cover. Troops wear winter coats.
- **Pine Ridge.** Dense summer forest.
- **Rasputitsa Mud.** Autumn mud at dusk.

Sandbox also offers an empty field.

- **Open country.** Ridges, ravines and crater rims can block sight and bullets. Wheat hides prone troops but does not stop fire. Tree trunks provide physical protection.

The hour goes on during the battle: over 25 minutes the sun travels, the shadows turn and the sky changes, but it never gets so dark that sight distance drops. In the dark, vehicles on the march show blackout lamps, which go out when they stop or find a target; they do not make a vehicle easier to spot. Choose late afternoon, misty morning, rain or random weather. Morning fog initially reduces sight distance to about 55% of normal and lifts over roughly five minutes. Local sounds change with weather, location and nearby activity.

## Voices and small talk

In a fight one man at a time also says in a bubble what is happening to him; stories are for quiet hours. The bubbles can be turned off in the options. Selected units and units given an order answer you. Bring the camera close to a fight to hear the men call out contacts, reloads, wounds and fear, and answer each other. Unseen enemies keep their words to themselves, but anyone may scream. Move the camera close to men standing idle and they talk in speech bubbles: small talk, what has just happened, or a whole story. Shooting breaks a story off; the man picks it up again when it is quiet. Voice volume is under Options / Audio, and the bubbles can be switched off under Options / Game.

## Reading the battlefield

The ring below a soldier changes from green to yellow under suppression, orange when pinned and red during panic or retreat. A flashing red ring marks a downed soldier. The **DOWN** timer shows how long a rescue can wait.

With troops selected, hover over a position. Green markers indicate protection from known threats, yellow indicates partial cover and grey means exposed ground. A red question mark indicates uncertain enemy information. White lines show planned movement.

### Infantry

A soldier behind cover has to look over or around it to spot targets. Incoming rounds passing within 2.5 m can suppress troops even when they miss. Wounds, suppression and nearby casualties reduce morale. An isolated soldier with very low morale may surrender at close range.

Motion capture drives stride length. Soldiers turn before moving through sharp angles, brace heavy weapons and adjust their posture to fire from cover. Use J to dig individual fighting positions. A low stone wall can be vaulted if that route is faster than going around.

Soldiers can recover compatible ammunition from casualties. German riflemen can use 7.92 mm ammunition from an MG 34 and Soviet riflemen can use 7.62 mm from a DP-28. Automatic weapons conserve their last ammunition by switching to aimed single shots. When a man has nothing left to fire, he takes the weapon from his back or draws the pistol from its holster.

### Ambush

Open the order wheel over the ground you want covered and choose **Ambush**. Tanks and field guns stop, are harder to spot and fire only at what enters a cone of 35 degrees to either side. Infantry crouches, holds and watches that way. A move order ends the ambush.

### Vehicles by their work

- **Turretless guns** (StuG, SU-85, Marder and the like) are seen late and aim better after eight seconds without moving.
- **Scouts** (light tanks, armoured cars, field cars) mark the enemies in their sight for everyone else, as long as the commander is alive.
- **Open tops** (Marder, SU-76, half-tracks, anti-aircraft vehicles) lose men to shells bursting beside or above them.
- **Rocket launchers** refill their racks standing still and at least 95 m from the nearest known enemy.
- **Heavy vehicles** start, brake and turn slowly. Narrow tracks sink in mud and snow; wide ones float.

### Aircraft

A called aircraft takes about ten seconds to arrive. The Ju 87 comes in high, dives with its siren on and drops one bomb, which can miss; the climb and the dive give you a few seconds to move. The Il-2 makes two passes with cannon and rockets. Either can be turned back or shot down by enemy fighters and anti-aircraft guns, so bring your own (Flak 38, Wirbelwind, 37 mm AA, ZSU-37) when the enemy flies. Fighters and bombers also cross the field on their own, except at night and in rain.

### The end of a battle

A side left with about a third of its strength, facing a clearly stronger enemy and with no reinforcements coming, breaks: men close to the enemy surrender and the rest run for their edge. Your own side holds on longer, to about a fifth. If both are worn down and nothing happens for a while, the weaker one withdraws.

### Engineers

With an engineer selected, the order bar offers anti-tank and anti-personnel mines, sandbags, an ammunition crate and a satchel charge, as far as he carries them, and **Repair** for the nearest damaged tank. A right-click on a damaged friendly tank does the same.

### Inventory

Select a soldier and press L, or click **KIT** in the order bar. The battle waits while the inventory is open. On the left is everything within three metres: things on the ground, the fallen of both sides and comrades. In the middle is the man himself, with a slot for everything he wears. On the right is what he carries, bag by bag.

| Input | Action |
| --- | --- |
| Drag | Move an item to a grid, a slot, another man or the ground |
| R while dragging | Turn the item |
| Ctrl + drag | Take half of a stack |
| Double-click | Send it across: from him to the ground, or from anywhere else to him |
| Right-click | Use it: bandage, first-aid kit, food, water, tobacco, or take a weapon in hand |
| Tab or the numbers on top | Next man of the squad |
| L or Esc | Close |

- **Bags give room.** A Tornister or a sidor holds far more than a bread bag. Without a bag there are only pockets, belt and pouches. A bag that is taken off keeps what is in it.
- **What you see is what he has.** Pack, pouches, canteen, spade, helmet, grenades behind the belt and a second weapon over the shoulder are separate pieces on the man. Take one away and it is gone from him; hand it to another and he wears it.
- **Ammunition is real.** Each weapon needs its own clips, magazines, drums or belts, and they take up space. Weapons of the enemy can be picked up and used as long as their ammunition lasts.
- **Weight counts.** What a man was issued with never slows him. Beyond that he runs slower and tires sooner, up to 35 % slower.
- Without a spade, digging takes almost twice as long.

## Armour

Select a friendly tank and press T. Drive with WASD, turn the hull with A and D, aim with the mouse and fire with the left button. Right-click switches between the chase camera and the gun sight. Scroll to zoom in the sight. Keys 1–3 choose ammunition for the next reload. Press T or Esc to return control.

The sight ring tracks the actual gun direction. Green means aligned and ready. Yellow means the turret is still turning. Red means the gun cannot fire. Check the reload bar, gunner and weapon condition in the lower-left panel. The panel also shows tracks, crew stations, ammunition, speed and headings.

The Pz. 38(t) Ausf. E has 50 mm of frontal protection compared with 25 mm on the Ausf. C. Impact angle matters as well as thickness. A penetrating round can hit crew and internal components. A broken track stops movement, while damage to fuel or engine components can start a fire.

### Riding along

With soldiers selected, right-click a friendly transport or tank with free seats: they walk to the door or tailboard and climb aboard, and the vehicle waits until they are seated. Press U with the vehicle selected to let them out; it stands still until the last man is down. Motorised squads arrive already mounted.

While the vehicle rolls slowly the men jump over the side instead of queuing at the door. A friendly tank that was abandoned but is not burning can be manned again: right-click it with soldiers selected. Two men are enough to bring it back into the fight.

### Field guns

Field guns come with their crew. They can be pushed by hand with a move order or towed by a truck or half-track. A gun without a crew can be manned again, by either side. Press T to aim and fire a gun yourself.

### Indirect fire

Light mortars cost 100 points and take about six seconds to deploy. Select a mortar and press G over a target for a four-round mission. The crew corrects aim after the first round and avoids firing close to friendly troops.

Press N for mortar fire, howitzer fire or smoke. A living officer must see the target. Allow 20–40 seconds for the battery to aim, then watch for a ranging shot before the main salvo. Keep the officer in position to improve corrections. Smoke blocks infantry and tank sight for about a minute. Support and reinforcements share command points in Capture Points.

## Modding and testing

Weapon, grenade, squad and vehicle definitions live in `data/weapons.json`, `data/grenades.json`, `data/factions.json` and `data/vehicles.json`. Vehicle definitions include armour plates, slope, crew, modules and speed.

Open Dev Mode from the menu or press F10 in Sandbox. Build a scene and use Play and Reset to repeat it. Tab switches visibility views. Use the bracket keys to change speed and the period key to advance one step.

Run a headless battle from the project root to print a summary.

```
godot --headless --path . --fixed-fps 30 -- --autobattle --seconds=480 --seed=1
```

Pass game options after `--`. Scenario tests such as `--test-grenade` also need `--autobattle --seconds=40`.

| Purpose | Options |
| --- | --- |
| Forces | `--play-soviet`, `--no-tanks`, `--swap-squads`, `--squads=1\|2\|3` |
| Session | `--difficulty=0\|1\|2`, `--spectator`, `--lang=pt\|en` |
| Operation | `--mode=hold\|last_stand\|breakthrough\|defence\|crossing\|meeting\|encircled\|raid\|armour` |
| Terrain | `--map=eastern_sector_1941\|winter_steppe\|summer_forest\|rasputitsa_1941\|sandbox_flat\|blueprint`, `--map-seed=N` |
| Infantry | `--test-orders`, `--test-grenade`, `--test-rescue`, `--test-vault` |
| Tanks | `--test-armor`, `--test-at`, `--test-drive`, `--test-drive=sight` |
| Support | `--test-buy=atr,mortar`, `--test-support` |
| Diagnostics | `--debug-tanks`, `--debug-shots`, `--debug-armor`, `--debug-clear` |
| Screenshots | `--shots=10,20`, `--shot-dir=FOLDER` |
| Menu pictures | `--menu --menu-shot=FOLDER`, `--menu-table` (past the opening), `--menu-page=new\|skirmish\|watch\|sandbox\|options`, `--menu-step=0..2`, `--menu-over=campaign\|skirmish\|new\|sandbox\|watch\|options`, `--menu-hour=0..4`, `--menu-place=0..8` |
| Interface tests | `--ui-test=pause\|options\|report` |

`tools/mode_check.gd` runs a mode with computer-controlled forces. Set `GODOT` to the Godot 4.3 executable (the console executable on Windows). Run `python tools/run_tests.py 1 60 --gpu` to import assets, capture the home and skirmish menus, check the campaign and soldier career, then run a 60-second battle and the fixed anti-tank and menu-option scenarios. Omit `--gpu` for headless tests without screenshots. The Bash entry point `tools/run_tests.sh` accepts the same arguments and requires Python 3.

After switching branches, run `godot --headless --path . --import` before launching scripts directly. This refreshes the global class registry. The regression runner and Windows exporter do this automatically. A zero exit code alone does not confirm a clean run. Check the log for engine errors and the expected completion line.

[Credits and sources](CREDITS.md) · [Roadmap](ROADMAP.md)
