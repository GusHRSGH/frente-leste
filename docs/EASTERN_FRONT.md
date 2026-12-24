# Eastern Front | Playtest

Choose **Play / Grand Campaign**, pick an operation and a side, then start. Continue restores the single Atlas save. The River Line prototype uses a separate file.

## Operational map

The campaign is played on the command post's table: a printed staff map, the staff's crayon and one painted wooden block for every formation. Rectangular blocks are infantry, pointed ones armour. Brass studs show the orders a formation has left. `tools/campaign_map.py` prints the map and its roads, `scripts/ui/campaign_board.gd` shows the table and `scripts/ui/operation.gd` writes the sheets.

The map is a schematic theatre with 64 cities, an illustrative road network and fictional formations. Formations are not tied to the cities: they march anywhere their time and fuel allow. Roads are fast, woods, marsh, hills and river crossings are slow, and so is passing close to an enemy. The two openings use historical dates and approximate starting sectors. Both sides can change the outcome. The attacker must hold all three designated objectives within 120 twelve-hour turns. The defender can win by keeping at least one objective until time expires. Destroying all enemy formations also ends the campaign.

- Pull a block to where it should go, or select it and click a place. The green ground is within reach this turn. Nothing moves yet: the table shows the way, a pale block where it ends, the new front line in black, the ground gained, the cities taken and any enemy it would cut off. ENTER or Confirm orders the march, ESC cancels it.
- The front follows the troops. A march clears the country beside it, a formation at rest pushes the line into empty country, and the line settles overnight. Land that is surrounded and holds no troops changes hands.
- Formations only fight in contact: when sent straight at an enemy, or when he bars the way. An enemy nobody has seen can stop a march too. Then choose to lead the battle, watch it, leave it to the staff or simply hold there.
- Strength counts men, tanks, neighbours, morale, ammunition, forts, aircraft, woods, marsh, hills, rivers and encirclement. A beaten formation falls back, and one with nowhere to go loses prisoners. The garrison of an objective holds on until it is worn down.
- Use the wheel to zoom around the pointer. Drag with the left or middle button, or use WASD, to pan. TAB selects the next formation with orders left, F shows the whole front and ENTER ends the turn.
- Detach places half a formation beside the other half. Combine transfers the formation to a friendly one close by. These actions conserve personnel and tanks. Ranks represent simplified counters, not a complete historical order of battle.
- Ground must connect to the home edge to carry supply. Isolation drains stocks and morale. Enemies are visible only near friendly formations.
- Click an owned position to build. The price order is steel, oil, food, manpower and industry. Depots, rail and truck pools improve local supply. Recruitment and factories enable reinforcement. Construction is immediate. Convoys are abstracted and road and bridge upgrades do not create new routes.

## Engagements

Player attacks offer direct command, observation or automatic resolution. Enemy-initiated engagements resolve automatically. Large contacts use two 3D battles on the Eastern Sector map: The Crossing for the town, then a platoon battle on the flank. Each side fields two rifle squads, a machine gun, medics and at most two tanks if the formation has any. In 1944 the light tanks are gone and the newest Panzer IV and T-34 in the game take their place; true 1944 models do not exist yet. The terrain and available equipment come from the existing tactical game. They do not reproduce the named city or the historical force roster.

Return to campaign from the battle report. The men on the field stand for their whole formation, which loses in proportion to the share of them that fell. The loser also pays for giving up the ground. Automatically resolved combat uses estimated losses. Leaving a tactical battle before its conclusion cancels that sector. An equal sector score leaves the defender in place.

## Testing

Run `godot --headless --path . --script res://scripts/qa/front_smoke.gd` and look for `ALL PASS`. This checks campaign state in memory without overwriting a player save.
