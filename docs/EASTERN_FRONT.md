# Eastern Front | Playtest

Choose **Play / Grand Campaign**, pick an operation, a side and your command (one of five armies, or the whole front), then start. Continue restores the single Atlas save.

## The map

The front lies before you in relief: real heights (seventeen times too steep, or nobody would see a hill), rivers, woods, towns, roads and railways. The wheel goes from the whole front to single houses, the middle button or WASD moves, Q and E turn, F shows everything and comes back. From afar the formations are counters with military symbols; close by, their soldiers and tanks stand there. The light follows the hour and the sky follows the weather. At high speed the nights are kept light, or they would flicker.

The bar at the top holds stores, objectives, weather, date and clock. The buttons beside the weather are the chief of staff's alerts: battles, formations cut off, low on supply, without orders. Each click shows the next one. At the bottom right the map changes to supply, weather, or the printed sheets of 1944.

`tools/campaign_relief.py` makes the relief, the woods, the country's squares of the sea and the provinces (`data/campaign_relief.bin`, `data/campaign_country.json`, `assets/campaign/`); `tools/campaign_ui.py` paints the panels. `scripts/campaign/` draws it all: `campaign_theatre.gd` (ground, light, weather, ways), `campaign_tokens.gd` (counters, names, men and tanks), `campaign_country.gd` (heights and provinces) and `campaign_kit.gd` (the panels' metal). Provinces only name places so far; the rules still see squares.

**What the rules know of the country** comes from a real map of the time: four sheets of the British War Office's *Europe 1:2,000,000* (GSGS 4464, printed 1944), joined into one and brought to the same projection. Railways are the black lines, roads the red ones. The green over it is forest, from a reconstruction of land use in 1960, the oldest one with that detail that can be used freely. Both are credited in [Credits](CREDITS.md).

`tools/campaign_map.py` does all of it: it joins the scans, reads the roads, railways, rivers, marshes and hills off them, prints `assets/ui/menu/map_campaign.jpg` and writes `data/campaign_roads.json` and `data/campaign_ground.json`. Run `tools/campaign_relief.py` after it: it marks the bays as water in the ground file. The scans themselves (`raw/maps44/`) are not in the repository; the credits say where to get them. **Change the script, not the picture.** The rules see the country in squares of about 14 km, and one unit of the map is 1.38 km.

The front of 22 June 1941 and the one of June 1944 follow the historical lines. The formations are fictional, with the armour near the places it really stood.

## Time

Both sides move at once, hour by hour, for sixty days. SPACE stops and starts the clock, 1 to 3 set its pace, and orders can be given at any time. Choose what should stop the clock by itself: battles, contact, news, cities, arrivals, pockets, orders.

## Your army

Ten armies hold the front, five on each side. You lead the one you chose; the others fight on by themselves, and so does the enemy. Your divisions carry an orange edge, your neighbours' counters are grey. (With "The whole front" you lead all five; pick the army in its sheet.)

Left alone, an army spreads its divisions along its stretch of the front, rests the tired ones and fills gaps. Everything else is drawn on the map:

| Key | Order | What to draw |
|---|---|---|
| L | **Front line** | Drag along the front the army should hold. Its neighbours take over the rest |
| O | **Offensive** | Drag an arrow from your front to where the attack should go, up to three. Spearheads gather behind each. Two arrows that meet make a ring |
| B | **Fallback line** | Drag a line through your own country. It is dug while the front still holds |
| G | **Launch**, or break off | The longer the army prepared, the harder the first days hit (up to +24 %) |
| Delete | **Wipe the plan** | |

- On the first day the attacker's offensive is already prepared. Later ones take about two days, longer in mud.
- *Careful*, *Steady* and *Bold* say at what odds the army attacks.
- *Fall back* takes the army to its prepared line in good order.
- You can still move any of your divisions by hand. It then stays out of the plan until you click *Back to the army's plan*.
- **Rings.** A division with no road home is cut off: it gets no supplies, fights worse every hour and in the end surrenders. A red dashed ring marks one of yours, a yellow one the enemy's. *Break out* sends a trapped division for the nearest way home.

**High command** sets your army tasks: take this city, hold that one, by such a day. Done in time, its confidence grows; failed, it falls. Confidence pays for what you ask: a fresh division (20), stores (10), bombers over your battles (10), an attack by your neighbours (15).

The rules of the armies are in `scripts/core/front_command.gd`.

## One soldier

The same campaign can be lived by one man while the staffs lead both sides (`scripts/core/soldier_career.gd`, page in `scripts/ui/soldier_page.gd`, battle in `scripts/core/soldier_battle.gd`). A battle of his moves the fight of his division by less than half of what a commander's battle does. It has a save of its own. Test: `godot --headless --path . -s res://scripts/qa/career_smoke.gd`.

## Marching

- Choose formations with a click, SHIFT or a frame. Right-click where they should go; drag with the right button to draw the way by hand; SHIFT adds another leg. Several formations keep their places in the group.
- **The country decides the pace.** A road is fast, open country slower, and woods, marsh, hills and rivers are slow, most of all for armour. In mud the roads suffer least. Rest the mouse on the map with a formation chosen to read what the ground there is like.
- **Trains.** Far from the enemy a formation that marches along one of its own railways is loaded within four hours and goes by train. The order sheet tells how many kilometres go by rail, by road and across country, and when it arrives.
- Woods also hide: a halted formation in a forest is seen from much nearer only.
- Four stances: attack, defend (digs in), forced march, retreat.

## Fighting and supply

- Formations fight in contact, and a battle goes on for hours or days. The sheet of a battle lists everything that counts: men, tanks, neighbours, experience, morale, ammunition, woods, marsh, hills, rivers, works, aircraft, encirclement. Tanks lose much of their worth among trees and in the streets of a city.
- Supplies come by rail from the home edge to depots and by cart from there. A formation without a road home runs dry. Cities raise divisions, build depots, factories, airfields, forts and more. The price order is steel, oil, food, men and industry.
- The attacker has to hold all three objectives; the defender wins by keeping one until the sixty days are over.

## Battles in 3D

Lead or watch any battle from its sheet, at most once every six hours. The armies are what the two formations really have, with their experience and morale, and the result goes back into the fight.

**The battlefield is made for the place on the map:**

| On the map | In the battle |
|---|---|
| Forest | Up to almost half the land under trees, meadows instead of corn, smaller villages, and the flags stand in the thick of the wood |
| Open country | Fields and few woods, as many as really grow there |
| Town | Larger villages with narrower plots |
| Large city | 140 to 170 houses in streets and side streets, and the fighting is there |
| Marsh | The wooded, wet style of Belarus |

Leaves between the camera and the men thin out, so nobody is lost under the trees. To try a kind of country without the campaign: `--map=eastern_sector_1941 --country=woods:0.8,town:2` (woods 0 to 1, fields 0 to 1, town 0 to 2).

## Known limits

- Cities are quarters of wooden and clay houses. The game has no blocks of flats or stone buildings yet.
- The map was printed in 1944, so a few names and railways are later than June 1941; the forests are those of 1960.
- True 1944 tanks do not exist yet: the newest Panzer IV and T-34 in the game stand in for them.
- Computer against computer, the attacker wins about three campaigns in four. Balance against a person is still open.

## Testing

`godot --headless --path . --script res://scripts/qa/front_smoke.gd` must end with `ALL PASS`. It works in memory and leaves the player's save alone. `COUNTRY=woods:0.9 ... tools/map_audit.gd` checks battlefields of one kind.
