# River Line | Campaign prototype

Open **Play** and choose **Grand Campaign**. Custom Battle and Quick Battle remain separate options.

Capture East HQ or eliminate all opposing units by the end of turn ten. Losing West HQ or all friendly forces ends the operation. The map is a fictional sector with three crossings and fifteen linked positions.

## Field orders

- Click a blue unit, then a highlighted destination. Wheel to zoom and drag with the right button to pan.
- Infantry moves one link per turn. Armour moves two. Attacks consume remaining actions. Hover over a reachable enemy for a strength comparison.
- Adjacent allies contribute two power each. Armour adds three. Headquarters and crossing positions add two to defence. A stronger attack can force a retreat if a neighbouring position is empty.
- End Turn transfers control to the eastern force. The campaign saves after orders and enemy turns in a dedicated user data file. Restart requires a second click.

## Integration boundary

The operation resolves combat on the map. Custom battles still use the existing tactical scene. This prototype has no tactical battle handoff, persistent tactical casualties, logistics or historical order of battle.

A future handoff needs an encounter record with the two force IDs, their remaining strength, crossing type and turn number. Save that record before entering the tactical scene. Apply the outcome once on return, then resume remaining orders. Keep the quick resolution option for off-screen engagements.
