# Eastern Front | Playtest

Choose **Play / Grand Campaign**, pick an operation and a side, then start. Continue restores the single Atlas save. The River Line prototype uses a separate file.

## Operational map

The 64 positions represent a schematic theatre, with an illustrative road network and fictional formations. The two openings use historical dates and approximate starting sectors. Both sides can change the outcome. The attacker must hold all three designated objectives within 120 twelve-hour turns. The defender can win by keeping at least one objective until time expires. Destroying all enemy formations also ends the campaign.

- Left-click a friendly unit to inspect it. Right-click a highlighted neighbour to move or attack. Gold dots indicate available actions.
- Use the wheel to zoom around the pointer. Drag with the middle mouse button to pan. Full front shows both flanks.
- Detach sends half a formation to an empty adjacent friendly city. Combine transfers the formation to a neighbouring friendly unit. These actions conserve personnel and tanks. Ranks represent simplified counters, not a complete historical order of battle.
- Friendly positions must connect to the home edge to receive supply. Isolation drains stocks and morale. Enemies are visible only on roads next to friendly counters.
- Click an owned position to build. The price order is steel, oil, food, manpower and industry. Depots, rail and truck pools improve local supply. Recruitment and factories enable reinforcement. Construction is immediate. Convoys are abstracted and road and bridge upgrades do not create new routes.

## Engagements

Player attacks offer direct command, observation or automatic resolution. Enemy-initiated engagements resolve automatically. Large contacts can use two small 3D battles, in a village and a forest. The terrain and available equipment come from the existing tactical game. They do not reproduce the named city or the historical force roster.

Return to campaign from the battle report. Confirmed deaths and knocked-out tanks in a tactical sector are deducted from the parent units. Automatically resolved combat uses estimated losses. Leaving a tactical battle before its conclusion cancels that sector. An equal sector score leaves the defender in place.

## Testing

Run `godot --headless --path . --script res://scripts/qa/front_smoke.gd --quit-after 5` and check the log for assertions. This checks campaign state in memory without overwriting a player save.
