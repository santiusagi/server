extends RefCounted
# Every fighter is described here. Change numbers to balance them,
# or copy a block in LIST to make a new character.
#
# speed/jump/jumps : movement        weight : higher = knocked back less
# power : damage multiplier          reach  : hitbox size multiplier
# tempo : attack speed multiplier    size   : body width and height
# Optional traits: "armor", "float", "lifesteal"

const LIST = [
	{
		"name": "VEX", "role": "All-rounder",
		"info": "Balanced. Keeps you away with Core Shot.",
		"moves_info": "L: Core Shot   A/D+L: Dash Strike\nW+L: Rise   S+L: Core Burst",
		"color": Color(0.55, 0.25, 0.9),
		"speed": 7.0, "jump": 13.5, "jumps": 2, "weight": 1.0,
		"power": 1.0, "reach": 1.0, "tempo": 1.0, "size": Vector2(0.8, 1.6),
		"specials": {"neutral": "core_shot", "side": "dash_strike", "up": "rise", "down": "core_burst"},
	},
	{
		"name": "BRUTE", "role": "Tank",
		"info": "Slow and heavy. Heavy attacks have armor.",
		"moves_info": "L: Counter   A/D+L: Bull Charge\nW+L: Rise   S+L: Meteor Slam",
		"color": Color(0.85, 0.45, 0.1),
		"speed": 5.5, "jump": 13.0, "jumps": 2, "weight": 1.3,
		"power": 1.2, "reach": 1.2, "tempo": 0.8, "size": Vector2(1.1, 1.9),
		"armor": true,
		"specials": {"neutral": "counter", "side": "bull_charge", "up": "rise", "down": "meteor"},
	},
	{
		"name": "WISP", "role": "Air fighter",
		"info": "Light. 3 jumps, hold W to float, teleports.",
		"moves_info": "L: Spark   A/D+L: Blink\nW+L: Sky Blink   S+L: Core Burst",
		"color": Color(0.2, 0.85, 0.75),
		"speed": 8.5, "jump": 12.5, "jumps": 3, "weight": 0.8,
		"power": 0.85, "reach": 0.9, "tempo": 1.25, "size": Vector2(0.65, 1.4),
		"float": true,
		"specials": {"neutral": "spark", "side": "blink", "up": "sky_blink", "down": "core_burst"},
	},
	{
		"name": "REAVER", "role": "Life stealer",
		"info": "Hits heal your damage %. Hooks enemies in.",
		"moves_info": "L: Hook   A/D+L: Dash Strike\nW+L: Rise   S+L: Meteor Slam",
		"color": Color(0.7, 0.05, 0.2),
		"speed": 7.5, "jump": 13.5, "jumps": 2, "weight": 0.95,
		"power": 0.95, "reach": 1.05, "tempo": 1.0, "size": Vector2(0.8, 1.7),
		"lifesteal": 0.4,
		"specials": {"neutral": "hook", "side": "dash_strike", "up": "rise", "down": "meteor"},
	},
]

# startup/active/recovery are in seconds. offset.x is "in front of the fighter".
# "type" decides how a move behaves: hit, shot, dash, rise, blink, counter, dive.
const MOVES = {
	"light": {"type": "hit", "startup": 0.06, "active": 0.08, "recovery": 0.14, "damage": 5.0,
		"base_kb": 5.0, "growth": 0.07, "dir": Vector2(1.0, 0.4),
		"offset": Vector2(0.9, 0.9), "size": Vector2(1.1, 0.7)},
	"heavy_side": {"type": "hit", "startup": 0.14, "active": 0.10, "recovery": 0.28, "damage": 14.0,
		"base_kb": 8.0, "growth": 0.14, "dir": Vector2(1.0, 0.6),
		"offset": Vector2(1.1, 0.9), "size": Vector2(1.4, 1.0)},
	"heavy_up": {"type": "hit", "startup": 0.12, "active": 0.12, "recovery": 0.28, "damage": 13.0,
		"base_kb": 8.0, "growth": 0.13, "dir": Vector2(0.15, 1.0),
		"offset": Vector2(0.1, 2.0), "size": Vector2(1.5, 1.2)},
	"heavy_down": {"type": "hit", "startup": 0.12, "active": 0.10, "recovery": 0.32, "damage": 12.0,
		"base_kb": 7.0, "growth": 0.13, "dir": Vector2(1.0, 0.3), "away": true,
		"offset": Vector2(0.0, 0.3), "size": Vector2(2.8, 0.7)},

	"core_shot": {"type": "shot", "startup": 0.18, "active": 0.02, "recovery": 0.30, "damage": 7.0,
		"base_kb": 4.0, "growth": 0.06, "dir": Vector2(1.0, 0.3), "speed": 13.0, "life": 1.2},
	"spark": {"type": "shot", "startup": 0.08, "active": 0.02, "recovery": 0.18, "damage": 4.0,
		"base_kb": 2.5, "growth": 0.03, "dir": Vector2(1.0, 0.3), "speed": 18.0, "life": 0.6},
	"hook": {"type": "shot", "startup": 0.20, "active": 0.02, "recovery": 0.35, "damage": 6.0,
		"base_kb": 0.0, "growth": 0.0, "dir": Vector2(1.0, 0.3), "speed": 17.0, "life": 0.4,
		"pull": true},
	"dash_strike": {"type": "dash", "startup": 0.10, "active": 0.20, "recovery": 0.25, "damage": 10.0,
		"base_kb": 7.0, "growth": 0.10, "dir": Vector2(1.0, 0.5), "speed": 16.0,
		"offset": Vector2(0.5, 0.8), "size": Vector2(1.2, 1.0)},
	"bull_charge": {"type": "dash", "startup": 0.22, "active": 0.28, "recovery": 0.35, "damage": 12.0,
		"base_kb": 9.0, "growth": 0.11, "dir": Vector2(1.0, 0.6), "speed": 12.0, "armor": true,
		"offset": Vector2(0.5, 0.9), "size": Vector2(1.2, 1.3)},
	"rise": {"type": "rise", "startup": 0.03, "active": 0.28, "recovery": 0.15, "damage": 9.0,
		"base_kb": 9.0, "growth": 0.10, "dir": Vector2(0.2, 1.0),
		"offset": Vector2(0.2, 1.5), "size": Vector2(1.3, 1.4)},
	"blink": {"type": "blink", "startup": 0.08, "active": 0.08, "recovery": 0.18, "damage": 7.0,
		"base_kb": 6.0, "growth": 0.08, "dir": Vector2(1.0, 0.6), "jump_by": Vector2(4.0, 0.0),
		"offset": Vector2(0.0, 0.7), "size": Vector2(1.5, 1.4)},
	"sky_blink": {"type": "blink", "startup": 0.08, "active": 0.08, "recovery": 0.12, "damage": 7.0,
		"base_kb": 6.0, "growth": 0.08, "dir": Vector2(0.3, 1.0), "jump_by": Vector2(1.5, 4.5),
		"offset": Vector2(0.0, 0.7), "size": Vector2(1.5, 1.5)},
	"core_burst": {"type": "hit", "startup": 0.22, "active": 0.12, "recovery": 0.35, "damage": 12.0,
		"base_kb": 9.0, "growth": 0.11, "dir": Vector2(1.0, 0.8), "away": true,
		"offset": Vector2(0.0, 0.8), "size": Vector2(3.0, 2.4)},
	"meteor": {"type": "dive", "startup": 0.18, "active": 0.55, "recovery": 0.30, "damage": 12.0,
		"base_kb": 8.0, "growth": 0.11, "dir": Vector2(0.7, 1.0), "away": true,
		"offset": Vector2(0.0, 0.3), "size": Vector2(2.2, 1.1)},
	"counter": {"type": "counter", "startup": 0.05, "active": 0.40, "recovery": 0.35, "damage": 13.0,
		"base_kb": 9.0, "growth": 0.11, "dir": Vector2(1.0, 0.7)},
}
