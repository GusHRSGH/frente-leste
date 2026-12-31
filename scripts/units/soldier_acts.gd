class_name SoldierActs
extends RefCounted
## What a soldier can be seen doing besides moving and shooting. Each act plays the captured
## movement of the same name (data/anim_moves.json, made by tools/retarget_clips.py).
##   part  "all": the whole body. "upper": from the waist up, over whatever the legs do.
##         "arm_l": only the left arm and the head; the right hand keeps the weapon.
##   gun   "keep": where the calculated pose holds it, hands on it. "hands": between the captured
##         hands. "trail": hanging from the right hand. "port": upright before the chest.
##         "bait": straight up, something on the muzzle. "blind": level over the edge of the cover,
##         held up by hands he does not look at. "slung" or "none".
##   prop  something in his hand: [kind, side 0 left / 1 right, part of the movement after which it is gone]
##   cue   the moment that matters (0..1): the grenade leaves the hand, the arm gives the order.
const T := {
	# signals
	"signal_halt": {"part": "arm_l", "gun": "keep", "cue": 0.35},
	"signal_advance": {"part": "arm_l", "gun": "keep", "cue": 0.4},
	"signal_rally": {"part": "arm_l", "gun": "keep", "cue": 0.4},
	"signal_point": {"part": "arm_l", "gun": "keep", "cue": 0.35},
	"signal_spread": {"part": "arm_l", "gun": "keep", "cue": 0.4},
	"signal_flank": {"part": "arm_l", "gun": "keep", "cue": 0.4},
	"tap_shoulder": {"part": "arm_l", "gun": "keep", "cue": 0.3},
	# cover
	"peek_over": {"part": "all", "gun": "low"},
	"peek_quick": {"part": "all", "gun": "low"},
	"peek_side": {"part": "all", "gun": "port"},
	"peek_side_m": {"part": "all", "gun": "port"},
	"wall_hug": {"part": "all", "gun": "port"},
	"helmet_bait": {"part": "all", "gun": "bait", "prop": ["helmet", 2, 1.0]},
	"hunker": {"part": "all", "gun": "low", "free": [0]},
	"sit_cover": {"part": "all", "gun": "hands"},
	"blind_over": {"part": "all", "gun": "blind"},
	"blind_side": {"part": "all", "gun": "blind"},
	"slide_cover": {"part": "all", "gun": "low"},
	"dive_cover": {"part": "all", "gun": "low"},
	# loading
	"reload_bolt": {"part": "all", "gun": "reload"},
	"reload_stand": {"part": "upper", "gun": "reload"},
	"reload_mag": {"part": "upper", "gun": "reload"},
	"reload_prone": {"part": "all", "gun": "reload"},
	"feed_belt": {"part": "all", "gun": "none"},
	"tube_load": {"part": "all", "gun": "none", "prop": ["shell", 1, 0.42]},
	# grenades and charges
	"throw_stand": {"part": "all", "gun": "slung", "prop": ["grenade", 1, 0.6], "cue": 0.6},
	"throw_cover": {"part": "all", "gun": "slung", "prop": ["grenade", 1, 0.46], "cue": 0.46},
	"throw_prone": {"part": "all", "gun": "slung", "prop": ["grenade", 1, 0.85], "cue": 0.85},
	"throw_back": {"part": "all", "gun": "slung", "prop": ["grenade", 1, 0.25], "cue": 0.25},
	"place_charge": {"part": "all", "gun": "slung", "prop": ["satchel", 1, 0.55], "cue": 0.55},
	# hurt
	"hit_chest": {"part": "all", "gun": "low"},
	"hit_leg": {"part": "all", "gun": "low"},
	"hit_arm": {"part": "all", "gun": "trail"},
	"lie_hurt": {"part": "all", "gun": "none"},
	"crawl_hurt": {"part": "all", "gun": "none"},
	"dazed": {"part": "all", "gun": "trail"},
	# helping each other
	"bandage": {"part": "all", "gun": "slung", "prop": ["bandage", 1, 1.0]},
	# a tourniquet on his own arm or leg: he sits, SoldierModel.tie_hand leads the hands
	"tie_arm_l": {"part": "all", "gun": "slung", "legs": "sit_cover"},
	"tie_arm_r": {"part": "all", "gun": "slung", "legs": "sit_cover"},
	"tie_leg_l": {"part": "all", "gun": "slung", "legs": "sit_cover"},
	"tie_leg_r": {"part": "all", "gun": "slung", "legs": "sit_cover"},
	# from sitting onto a knee and up: SoldierModel._between_seats
	"get_up": {"part": "all", "gun": "slung"},
	"drag_backward": {"part": "all", "gun": "slung"},
	"carry_sack": {"part": "all", "gun": "slung"},
	"boost": {"part": "all", "gun": "slung"},
	# at the flagpole: standing, the rope leads the arms (SoldierModel.haul_hand)
	"haul": {"part": "all", "gun": "slung", "legs": "idle_a"},
	# terrain
	"dig": {"part": "all", "gun": "slung", "prop": ["spade", 3, 1.0]},
	"climb_high": {"part": "all", "gun": "slung"},
	"drop_in": {"part": "all", "gun": "low"},
	"kick_door": {"part": "all", "gun": "low"},
	"wall_sidestep": {"part": "all", "gun": "hands"},
	# crews
	"hatch_out": {"part": "all", "gun": "none"},
	"binoculars": {"part": "upper", "gun": "slung", "prop": ["binoculars", 2, 1.0]},
	# nerves and rest
	"give_up": {"part": "all", "gun": "none"},
	"exhausted": {"part": "all", "gun": "trail"},
	"scared": {"part": "upper", "gun": "keep"},
	"smoke_sit": {"part": "all", "gun": "none", "prop": ["cigarette", 0, 1.0]},
	"clean_rifle": {"part": "upper", "gun": "hands", "legs": "sit_cover"},
	"cold_hands": {"part": "upper", "gun": "slung"},
	"cold_shiver": {"part": "upper", "gun": "slung"},
	"drink": {"part": "upper", "gun": "slung", "prop": ["canteen", 1, 1.0]},
	"talk_a": {"part": "upper", "gun": "slung"},
	"talk_b": {"part": "upper", "gun": "slung"},
}
