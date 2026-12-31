class_name ItemDb
extends RefCounted
## Everything a man can carry (Inventory). Sizes are in cells of the bag's grid.
##   size   cells, wide and high        stack  rounds or pieces in one place      kg  of one piece (of one round)
##   slot   where it is worn            grid   the room inside, if it holds things
##   show   the pieces that hang on him while he wears it (tools/kit_table.py, Gear)
##   gun    key of weapons.json

const T := {
	# --- headgear
	"de_helmet": {"name": "M35 steel helmet", "size": [2, 2], "kg": 1.2, "slot": "head", "show": ["de_helmet"], "info": "Stops splinters and glancing rounds."},
	"de_medhelmet": {"name": "M35 helmet, medical", "size": [2, 2], "kg": 1.2, "slot": "head", "show": ["de_medhelmet"], "info": "White discs with a red cross."},
	"de_fieldcap": {"name": "M38 field cap", "size": [2, 1], "kg": 0.1, "slot": "head", "show": ["de_fieldcap"]},
	"de_cap": {"name": "Officer's peaked cap", "size": [2, 2], "kg": 0.2, "slot": "head", "show": ["de_cap"]},
	"de_beret": {"name": "Panzer beret", "size": [2, 1], "kg": 0.2, "slot": "head", "show": ["de_beret"]},
	"su_helmet": {"name": "SSh-39/40 steel helmet", "size": [2, 2], "kg": 1.25, "slot": "head", "show": ["su_helmet"], "info": "Stops splinters and glancing rounds."},
	"su_medhelmet": {"name": "SSh-39/40 helmet, medical", "size": [2, 2], "kg": 1.25, "slot": "head", "show": ["su_medhelmet"]},
	"su_pilotka": {"name": "Pilotka", "size": [2, 1], "kg": 0.1, "slot": "head", "show": ["su_pilotka"]},
	"su_cap": {"name": "Officer's peaked cap", "size": [2, 2], "kg": 0.2, "slot": "head", "show": ["su_cap"]},
	"de_blackcap": {"name": "Black field cap", "size": [2, 1], "kg": 0.1, "slot": "head", "show": ["de_blackcap"]},
	"de_helmet_band": {"name": "M35 helmet with strap", "size": [2, 2], "kg": 1.25, "slot": "head", "show": ["de_helmet", "de_helmband"], "icon": "de_helmet", "info": "The strap of the bread bag, to hold grass and twigs."},
	"de_helmet_leaf": {"name": "M35 helmet with grass", "size": [2, 2], "kg": 1.3, "slot": "head", "show": ["de_helmet", "de_leaf"], "icon": "de_helmet", "info": "The strap of the bread bag, to hold grass and twigs."},
	"su_helmet36": {"name": "SSh-36 steel helmet", "size": [2, 2], "kg": 1.2, "slot": "head", "show": ["su_helmet36"], "info": "The older pattern with the wide brim, still common in 1941."},
	"su_capgreen": {"name": "Border guard's cap", "size": [2, 2], "kg": 0.2, "slot": "head", "show": ["su_capgreen"], "info": "Green crown: the border troops, first to be hit on 22 June."},
	"su_sailorcap": {"name": "Sailor's cap", "size": [2, 1], "kg": 0.15, "slot": "head", "show": ["su_sailorcap"], "info": "Sailors fighting ashore kept it on instead of a helmet."},
	"su_tanker": {"name": "Tanker's helmet", "size": [2, 2], "kg": 0.6, "slot": "head", "show": ["su_tanker"]},
	# --- the uniform stays on; its pockets hold little things
	"de_tunic": {"name": "M36 field tunic", "size": [3, 3], "kg": 2.6, "slot": "uniform", "grid": [4, 2]},
	"de_panzer": {"name": "Black Panzer jacket", "size": [3, 3], "kg": 2.4, "slot": "uniform", "grid": [4, 2]},
	"su_tunic": {"name": "M35 gymnastyorka", "size": [3, 3], "kg": 1.6, "slot": "uniform", "grid": [4, 2]},
	"su_overall": {"name": "Tanker's overalls", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2]},
	"de_tunic40": {"name": "M40 field tunic", "size": [3, 3], "kg": 2.6, "slot": "uniform", "grid": [4, 2], "icon": "de_tunic40", "info": "Field-grey collar, field-grey trousers."},
	"de_tunic_old": {"name": "Faded field tunic", "size": [3, 3], "kg": 2.5, "slot": "uniform", "grid": [4, 2], "icon": "de_tunic_old", "info": "Washed and bleached since Poland and France."},
	"de_drill": {"name": "Reed-green drill suit", "size": [3, 3], "kg": 1.7, "slot": "uniform", "grid": [4, 2], "icon": "de_drill", "info": "Light work dress, cooler than wool."},
	"de_shirt": {"name": "Grey shirt", "size": [3, 3], "kg": 0.9, "slot": "uniform", "grid": [4, 2], "icon": "de_shirt", "info": "Too hot for the tunic."},
	"de_shirt_white": {"name": "White shirt", "size": [3, 3], "kg": 0.9, "slot": "uniform", "grid": [4, 2], "icon": "de_shirt_white", "info": "The older issue shirt. Too hot for the tunic."},
	"de_poncho": {"name": "Shelter quarter worn as a poncho", "size": [3, 3], "kg": 3.7, "slot": "uniform", "grid": [4, 2], "icon": "de_poncho", "info": "Splinter pattern: keeps the rain off and hides him a little."},
	"de_panzer_old": {"name": "Worn Panzer jacket", "size": [3, 3], "kg": 2.4, "slot": "uniform", "grid": [4, 2], "icon": "de_panzer_old", "info": "The black has gone grey with dust and sun."},
	"de_panzer_drill": {"name": "Tanker's drill suit", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2], "icon": "de_panzer_drill", "info": "Light work dress, cooler than wool."},
	"de_stug": {"name": "Field-grey wrap jacket", "size": [3, 3], "kg": 2.4, "slot": "uniform", "grid": [4, 2], "icon": "de_stug", "info": "Assault gun and tank destroyer crews: the Panzer cut in field grey."},
	"su_tunic_old": {"name": "Bleached gymnastyorka", "size": [3, 3], "kg": 1.5, "slot": "uniform", "grid": [4, 2], "icon": "su_tunic_old", "info": "Cotton, washed nearly white by sun and sweat."},
	"su_tunic_green": {"name": "Green gymnastyorka", "size": [3, 3], "kg": 1.6, "slot": "uniform", "grid": [4, 2], "icon": "su_tunic_green", "info": "No two mills dyed the same khaki."},
	"su_tunic_wool": {"name": "Woollen gymnastyorka", "size": [3, 3], "kg": 1.9, "slot": "uniform", "grid": [4, 2], "icon": "su_tunic_wool", "info": "Last winter's issue."},
	"su_amoeba": {"name": "Amoeba camouflage suit", "size": [3, 3], "kg": 2.3, "slot": "uniform", "grid": [4, 2], "icon": "su_amoeba", "info": "Worn over the uniform by scouts, snipers and sappers."},
	"su_border": {"name": "Border guard's uniform", "size": [3, 3], "kg": 1.7, "slot": "uniform", "grid": [4, 2], "icon": "su_border", "info": "Dark blue breeches."},
	"su_navy": {"name": "Sailor's jumper", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2], "icon": "su_navy", "info": "Striped vest under the jumper."},
	"su_blue": {"name": "Commander's uniform", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2], "icon": "su_blue", "info": "Dark blue breeches."},
	"su_steel": {"name": "Tank commander's uniform", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2], "icon": "su_steel", "info": "Steel grey: only the armoured troops wore it."},
	"su_overall_blue": {"name": "Dark blue overalls", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2], "icon": "su_overall_blue", "info": "Tank crews wore what the depot had."},
	"su_overall_black": {"name": "Black overalls", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2], "icon": "su_overall_black", "info": "Tank crews wore what the depot had."},
	"su_overall_khaki": {"name": "Khaki overalls", "size": [3, 3], "kg": 1.8, "slot": "uniform", "grid": [4, 2], "icon": "su_overall_khaki", "info": "Tank crews wore what the depot had."},
	# --- belts and what sits on them
	"de_belt": {"name": "Belt and Y-straps", "size": [3, 1], "kg": 0.7, "slot": "belt", "grid": [4, 2], "show": ["de_belt", "de_ystrap"], "info": "Grenades are pushed behind the belt."},
	"de_belt_plain": {"name": "Leather belt", "size": [3, 1], "kg": 0.4, "slot": "belt", "grid": [4, 2], "show": ["de_belt"]},
	"su_belt": {"name": "Leather belt", "size": [3, 1], "kg": 0.4, "slot": "belt", "grid": [4, 2], "show": ["su_belt"], "info": "Grenades and bottles hang from the belt."},
	"de_pouches": {"name": "Rifle cartridge pouches", "size": [3, 1], "kg": 0.6, "slot": "pouch", "grid": [6, 1], "show": ["de_pouch_l", "de_pouch_r"], "info": "Six pockets, ten rounds in each."},
	"de_pouches_mp": {"name": "Submachine gun pouches", "size": [3, 2], "kg": 0.7, "slot": "pouch", "grid": [6, 2], "show": ["de_pouch_mp_l", "de_pouch_mp_r"]},
	"su_pouches": {"name": "Rifle cartridge pouches", "size": [3, 1], "kg": 0.5, "slot": "pouch", "grid": [6, 1], "show": ["su_pouch_l", "su_pouch_r"], "info": "Each of the pockets holds three clips."},
	"su_drumpouch": {"name": "Drum pouch", "size": [2, 2], "kg": 0.3, "slot": "pouch", "grid": [2, 2], "show": ["su_drumpouch"]},
	"su_panbag": {"name": "DP pan bag", "size": [3, 2], "kg": 0.9, "slot": "pouch", "grid": [6, 2], "show": ["su_panbag"], "info": "Three pans."},
	"de_ammobox": {"name": "MG ammunition box", "size": [3, 2], "kg": 2.3, "slot": "pouch", "grid": [6, 1], "show": ["de_ammobox"]},
	"de_holster": {"name": "P08 holster", "size": [2, 1], "kg": 0.35, "slot": "holster", "grid": [2, 1], "show": ["de_holster"]},
	"su_holster": {"name": "TT holster", "size": [2, 1], "kg": 0.3, "slot": "holster", "grid": [2, 1], "show": ["su_holster"]},
	"de_canteen": {"name": "Canteen", "size": [1, 2], "kg": 1.0, "slot": "bottle", "show": ["de_canteen"], "use": "drink", "sips": 4, "info": "Drink: he gets his breath back."},
	"su_canteen": {"name": "Canteen", "size": [1, 2], "kg": 0.95, "slot": "bottle", "show": ["su_canteen"], "use": "drink", "sips": 4, "info": "Drink: he gets his breath back."},
	"de_spade": {"name": "Entrenching spade", "size": [1, 3], "kg": 1.0, "slot": "tool", "show": ["de_spade"], "info": "Digs in faster than with bare hands."},
	"su_spade": {"name": "Entrenching spade", "size": [1, 3], "kg": 1.0, "slot": "tool", "show": ["su_spade"], "info": "Digs in faster than with bare hands."},
	"de_bayonet": {"name": "S84/98 bayonet", "size": [1, 2], "kg": 0.6, "slot": "blade", "show": ["de_bayonet"]},
	"de_mask": {"name": "Gas mask tin", "size": [2, 1], "kg": 1.3, "slot": "mask", "grid": [2, 1], "show": ["de_mask"], "info": "Most men keep something else in it."},
	"de_binoc": {"name": "6x30 binoculars", "size": [2, 1], "kg": 0.6, "slot": "neck", "show": ["de_binoc", "de_neckstrap"]},
	"su_binoc": {"name": "6x30 binoculars", "size": [2, 1], "kg": 0.6, "slot": "neck", "show": ["su_binoc", "su_neckstrap"]},
	# --- bags: the more of them, the more room
	"de_breadbag": {"name": "Bread bag", "size": [2, 2], "kg": 0.4, "slot": "side", "grid": [4, 3], "show": ["de_breadbag"]},
	"de_mapcase": {"name": "Map case", "size": [2, 2], "kg": 0.6, "slot": "side", "grid": [3, 3], "show": ["de_mapcase"]},
	"de_medbag": {"name": "Medic's bag", "size": [3, 2], "kg": 0.7, "slot": "side", "grid": [6, 4], "show": ["de_medbag", "de_bagstrap"]},
	"su_gasbag": {"name": "Gas mask bag", "size": [2, 2], "kg": 0.5, "slot": "side", "grid": [4, 3], "show": ["su_gasbag", "su_bagstrap"], "info": "The mask itself was often thrown away."},
	"su_mapcase": {"name": "Map case", "size": [2, 2], "kg": 0.6, "slot": "side", "grid": [3, 3], "show": ["su_mapcase", "su_bagstrap"]},
	"su_medbag": {"name": "Medic's bag", "size": [3, 2], "kg": 0.7, "slot": "side", "grid": [6, 4], "show": ["su_medbag", "su_bagstrap"]},
	"de_pack": {"name": "Tornister knapsack", "size": [4, 4], "kg": 2.4, "slot": "back", "grid": [6, 6], "show": ["de_pack", "de_packstrap"], "info": "Much room, much weight."},
	"de_aframe": {"name": "Assault pack", "size": [3, 3], "kg": 1.7, "slot": "back", "grid": [5, 3], "show": ["de_aframe"]},
	"de_tent": {"name": "Rolled shelter quarter", "size": [3, 1], "kg": 1.3, "slot": "back", "grid": [3, 1], "show": ["de_tent"]},
	"su_sidor": {"name": "Sidor backpack", "size": [4, 4], "kg": 0.9, "slot": "back", "grid": [6, 6], "show": ["su_sidor", "su_packstrap"], "info": "Much room, much weight."},
	"su_coat": {"name": "Rolled greatcoat", "size": [3, 2], "kg": 3.2, "slot": "back", "grid": [3, 1], "show": ["su_coat"]},
	# --- weapons (weight from the piece itself)
	"kar98k": {"name": "Kar98k", "size": [7, 1], "kg": 3.9, "gun": "kar98k", "slot": "primary"},
	"kar98k_zf": {"name": "Kar98k ZF39", "size": [7, 1], "kg": 4.4, "gun": "kar98k_zf", "slot": "primary"},
	"mp40": {"name": "MP 40", "size": [4, 2], "kg": 4.0, "gun": "mp40", "slot": "primary"},
	"mg34": {"name": "MG 34", "size": [7, 2], "kg": 12.1, "gun": "mg34", "slot": "primary"},
	"p08": {"name": "Luger P08", "size": [2, 1], "kg": 0.9, "gun": "p08", "slot": "primary"},
	"pzb39": {"name": "PzB 39", "size": [8, 2], "kg": 12.6, "gun": "pzb39", "slot": "primary"},
	"legrw36": {"name": "5 cm leGrW 36", "size": [4, 3], "kg": 14.0, "gun": "legrw36", "slot": "primary"},
	"mosin": {"name": "Mosin-Nagant 91/30", "size": [7, 1], "kg": 4.0, "gun": "mosin", "slot": "primary"},
	"mosin_pe": {"name": "Mosin 91/30 PE", "size": [7, 1], "kg": 4.6, "gun": "mosin_pe", "slot": "primary"},
	"mosin_pu": {"name": "Mosin 91/30 PU", "size": [7, 1], "kg": 4.5, "gun": "mosin_pu", "slot": "primary"},
	"svt40": {"name": "SVT-40", "size": [7, 1], "kg": 3.9, "gun": "svt40", "slot": "primary"},
	"ppd40": {"name": "PPD-40", "size": [4, 2], "kg": 3.6, "gun": "ppd40", "slot": "primary"},
	"ppsh41": {"name": "PPSh-41", "size": [4, 2], "kg": 3.6, "gun": "ppsh41", "slot": "primary"},
	"dp28": {"name": "DP-28", "size": [7, 2], "kg": 9.1, "gun": "dp28", "slot": "primary"},
	"tt33": {"name": "TT-33", "size": [2, 1], "kg": 0.85, "gun": "tt33", "slot": "primary"},
	"ptrd41": {"name": "PTRD-41", "size": [8, 2], "kg": 17.3, "gun": "ptrd41", "slot": "primary"},
	"rm40": {"name": "50-PM 40", "size": [4, 3], "kg": 9.5, "gun": "rm40", "slot": "primary"},
	"mg42": {"name": "MG 42", "size": [7, 2], "kg": 11.6, "gun": "mg42", "slot": "primary"},
	"g43": {"name": "Gewehr 43", "size": [7, 1], "kg": 4.4, "gun": "g43", "slot": "primary"},
	"stg44": {"name": "StG 44", "size": [5, 2], "kg": 4.6, "gun": "stg44", "slot": "primary"},
	"pps43": {"name": "PPS-43", "size": [4, 2], "kg": 3.0, "gun": "pps43", "slot": "primary"},
	"ptrs41": {"name": "PTRS-41", "size": [8, 2], "kg": 20.9, "gun": "ptrs41", "slot": "primary"},
	"panzerfaust": {"name": "Panzerfaust 30", "size": [6, 2], "kg": 6.1, "gun": "panzerfaust", "slot": "primary"},
	"grw34": {"name": "8 cm GrW 34", "size": [5, 3], "kg": 19.0, "gun": "grw34", "slot": "primary"},
	"pm37": {"name": "82-PM-37", "size": [5, 3], "kg": 19.0, "gun": "pm37", "slot": "primary"},
	# --- ammunition: kg is for one round
	"clip_792": {"name": "7.92 mm on clips", "size": [1, 1], "stack": 10, "kg": 0.027, "fits": ["kar98k", "kar98k_zf"]},
	"clip_762": {"name": "7.62 mm on clips", "size": [1, 1], "stack": 10, "kg": 0.024, "fits": ["mosin", "mosin_pu", "mosin_pe"]},
	"mag_mp40": {"name": "MP 40 magazine", "size": [1, 2], "stack": 32, "kg": 0.021, "fits": ["mp40"]},
	"mag_ppsh": {"name": "71-round drum", "size": [2, 2], "stack": 71, "kg": 0.026, "fits": ["ppsh41", "ppd40"]},
	"mag_svt": {"name": "SVT magazine", "size": [1, 1], "stack": 10, "kg": 0.05, "fits": ["svt40"]},
	"mag_p08": {"name": "P08 magazine", "size": [1, 1], "stack": 8, "kg": 0.02, "fits": ["p08"]},
	"mag_tt": {"name": "TT magazine", "size": [1, 1], "stack": 8, "kg": 0.02, "fits": ["tt33"]},
	"belt_792": {"name": "MG belt (7.92 mm)", "size": [2, 1], "stack": 50, "kg": 0.03, "fits": ["mg34", "mg42"], "show": ["de_mgbelts"]},
	"pan_dp": {"name": "DP pan magazine", "size": [2, 2], "stack": 47, "kg": 0.058, "fits": ["dp28"]},
	"mag_g43": {"name": "G43 magazine", "size": [1, 1], "stack": 10, "kg": 0.05, "fits": ["g43"]},
	"mag_stg44": {"name": "StG 44 magazine", "size": [1, 2], "stack": 30, "kg": 0.022, "fits": ["stg44"]},
	"mag_pps43": {"name": "PPS-43 magazine", "size": [1, 2], "stack": 35, "kg": 0.021, "fits": ["pps43"]},
	"round_792at": {"name": "7.92 mm anti-tank rounds", "size": [2, 1], "stack": 6, "kg": 0.084, "fits": ["pzb39"]},
	"round_145": {"name": "14.5 mm rounds", "size": [2, 1], "stack": 5, "kg": 0.2, "fits": ["ptrd41", "ptrs41"]},
	"rocket_pf60": {"name": "Panzerfaust 30 warhead", "size": [2, 1], "stack": 2, "kg": 2.9, "fits": ["panzerfaust"]},
	"shell_50": {"name": "5 cm mortar bombs", "size": [1, 2], "stack": 5, "kg": 0.9, "fits": ["legrw36"]},
	"shell_50s": {"name": "50 mm mortar bombs", "size": [1, 2], "stack": 5, "kg": 0.85, "fits": ["rm40"], "icon": "shell_50"},
	"shell_81": {"name": "8 cm mortar bombs", "size": [1, 2], "stack": 4, "kg": 1.6, "fits": ["grw34"]},
	"shell_82": {"name": "82 mm mortar bombs", "size": [1, 2], "stack": 4, "kg": 1.6, "fits": ["pm37"], "icon": "shell_81"},
	# --- grenades and what is thrown at tanks
	"m24": {"name": "M24 stick grenade", "size": [1, 2], "kg": 0.6, "grenade": true, "hang": "de_m24"},
	"rgd33": {"name": "RGD-33 grenade", "size": [1, 2], "kg": 0.75, "grenade": true, "hang": "su_rgd33"},
	"bundle_de": {"name": "Geballte Ladung", "size": [2, 2], "kg": 2.3, "at": true, "hang": "de_bundle", "info": "Seven charges in one: for tanks."},
	"bundle_su": {"name": "RGD-33 bundle", "size": [2, 2], "kg": 3.0, "at": true, "hang": "su_bundle", "info": "Five grenades tied together: for tanks."},
	"molotov": {"name": "KS bottle", "size": [1, 2], "kg": 0.8, "at": true, "hang": "su_bottle", "info": "Burns by itself when it breaks."},
	# --- engineering & tactical field equipment
	"satchel_de": {"name": "3 kg Geballte Satchel", "size": [2, 2], "kg": 3.0, "icon": "bundle_de", "info": "Heavy demolition charge for walls, bunkers and houses."},
	"satchel_su": {"name": "3 kg TNT Satchel", "size": [2, 2], "kg": 3.0, "icon": "bundle_su", "info": "Heavy demolition charge for walls, bunkers and houses."},
	"mine_at_de": {"name": "Tellermine 35 (AT)", "size": [2, 2], "stack": 2, "kg": 4.2, "info": "Anti-tank pressure mine. Blows tracks and damages hull."},
	"mine_at_su": {"name": "TM-35 Anti-Tank Mine", "size": [2, 2], "stack": 2, "kg": 4.0, "info": "Anti-tank pressure mine. Blows tracks and damages hull."},
	"mine_ap_de": {"name": "S-Mine 35 (AP)", "size": [1, 2], "stack": 2, "kg": 1.8, "info": "Bounding anti-personnel mine against enemy infantry."},
	"mine_ap_su": {"name": "POMZ-2 Stake Mine", "size": [1, 2], "stack": 2, "kg": 1.6, "info": "Fragmentation anti-personnel mine against enemy infantry."},
	"repair_kit": {"name": "Field Repair Tool Kit", "size": [2, 2], "kg": 2.6, "icon": "de_spade", "info": "Repairs damaged tank tracks, engines, guns and turrets in the field."},
	"supply_crate": {"name": "Field Ammo Crate", "size": [2, 2], "kg": 3.5, "icon": "de_ammobox", "info": "Deployable resupply crate that refills ammo, grenades and bandages nearby."},
	"flare_gun": {"name": "Leuchtpistole Flare Gun", "size": [2, 1], "stack": 2, "kg": 0.7, "icon": "p08", "info": "Fires an illumination parachute flare at night or dusk."},
	# --- small things
	"bandage": {"name": "Field dressing", "size": [1, 1], "stack": 4, "kg": 0.06, "info": "Stops the bleeding. One for each wound."},
	"medkit": {"name": "First aid tin", "size": [2, 2], "kg": 0.8, "use": "heal", "info": "Patches up a man who has a minute's peace."},
	"bread": {"name": "Army bread", "size": [2, 1], "kg": 0.7, "use": "eat"},
	"tin": {"name": "Tinned meat", "size": [1, 1], "kg": 0.4, "use": "eat"},
	"tobacco": {"name": "Tobacco", "size": [1, 1], "kg": 0.05, "use": "smoke"},
	"letters": {"name": "Letters from home", "size": [1, 1], "kg": 0.03, "info": "Not to be thrown away."},
}

## In the order of the inventory screen.
const SLOTS := ["head", "neck", "uniform", "primary", "sling", "holster", "belt", "pouch", "side", "back", "bottle", "tool", "blade", "mask"]
const SLOT_NAMES := {"head": "Head", "neck": "Neck", "uniform": "Uniform", "primary": "In hands", "sling": "Slung", "holster": "Holster", "belt": "Belt", "pouch": "Pouches",
	"side": "Shoulder bag", "back": "Back", "bottle": "Bottle", "tool": "Tool", "blade": "Blade", "mask": "Tin"}


static func of(id: String) -> Dictionary:
	return T[id]


static func size_of(id: String, turned := false) -> Vector2i:
	var s: Array = T[id]["size"]
	return Vector2i(s[1], s[0]) if turned else Vector2i(s[0], s[1])


static func stack_of(id: String) -> int:
	return int(T[id].get("stack", 1))


## What is put into this weapon.
static func load_for(gun: String) -> String:
	for id: String in T:
		if gun in T[id].get("fits", []):
			return id
	return ""


static var _icons := {}


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):  # kept: a picture nobody holds is gone before the frame is drawn
		var p := "res://assets/ui/items/%s.webp" % String(T[id].get("icon", id))
		_icons[id] = load(p) if ResourceLoader.exists(p) else null
	return _icons[id]
