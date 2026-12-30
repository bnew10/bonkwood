class_name Data
## All the balance numbers and content tables.

const SKILLS := ["Bonking", "Woodcutting", "Mining", "Fishing", "Cooking", "Taming"]
const SKILL_COL := {"Bonking": Color("ff5d5d"), "Woodcutting": Color("7ed957"), "Mining": Color("c9b8a0"),
	"Fishing": Color("5cc8ff"), "Cooking": Color("ffa53d"), "Taming": Color("ff8ae2")}

const ITEMS := {"coin": "Coins", "orb": "Bonk Orbs", "log": "Logs", "oak": "Oak Logs", "copper": "Copper",
	"iron": "Iron", "gold": "Gold", "fish": "Raw Fish", "meal": "Cooked Fish"}
const ITEM_COL := {"coin": Color("ffd23e"), "orb": Color("ff4f6d"), "log": Color("a8703c"), "oak": Color("6b4226"),
	"copper": Color("e08146"), "iron": Color("b9c4d6"), "gold": Color("ffd23e"), "fish": Color("7cc4f0"), "meal": Color("ff9a3d")}

const PISTOLS := [      # clip: shots in a full charge, zoom: field of view down the scope; the smith sells the next one up
	{"name": "Rusty Blaster", "dmg": 2.7, "clip": 8, "zoom": 36, "col": Color("ff5f4a"), "cost": {}},
	{"name": "Copper Repeater", "dmg": 4.5, "clip": 10, "zoom": 30, "col": Color("ff9a3a"), "cost": {"copper": 8, "coin": 15}},
	{"name": "Ion Blaster", "dmg": 6.5, "clip": 12, "zoom": 24, "col": Color("4db8ff"), "cost": {"iron": 8, "coin": 40}},
	{"name": "Golden Raygun", "dmg": 11.0, "clip": 16, "zoom": 18, "col": Color("ffd23e"), "cost": {"gold": 8, "coin": 100}},
]
const WEAPONS := [
	{"name": "Sad Glowstick", "dmg": 3.0, "cost": {}},
	{"name": "Beam Club", "dmg": 5.0, "cost": {"log": 8}},
	{"name": "Copper Plasma Hammer", "dmg": 9.0, "cost": {"copper": 10, "log": 8}},
	{"name": "Ion Bonker", "dmg": 15.0, "cost": {"iron": 14, "oak": 10}},
	{"name": "Golden Gigabonker", "dmg": 25.0, "cost": {"gold": 12, "iron": 10, "coin": 120}},
]

## el: element, hp: base hp, spd: run speed, size: body scale, aggro: attacks on sight
const SPECIES := {
	"Blobbo": {"el": "leaf", "hp": 8, "spd": 4.0, "size": 1.0, "aggro": false, "col": Color("6fe04b")},
	"Shroomp": {"el": "leaf", "hp": 11, "spd": 4.2, "size": 1.0, "aggro": true, "col": Color("ff5148")},
	"Flapbat": {"el": "none", "hp": 7, "spd": 6.0, "size": 0.9, "aggro": true, "fly": 1.1, "col": Color("8b5cf0")},
	"Quacko": {"el": "water", "hp": 10, "spd": 4.6, "size": 1.0, "aggro": false, "col": Color("ffe14a")},
	"Axolol": {"el": "water", "hp": 13, "spd": 4.4, "size": 1.0, "aggro": true, "col": Color("ff9ecb")},
	"Rokko": {"el": "none", "hp": 18, "spd": 3.2, "size": 1.15, "aggro": true, "col": Color("a39a90")},
	"Cindercub": {"el": "fire", "hp": 12, "spd": 5.2, "size": 1.0, "aggro": true, "col": Color("ff7a2e")},
	"Boneboi": {"el": "none", "hp": 14, "spd": 5.0, "size": 1.1, "aggro": true, "col": Color("f3ecd8")},
	"Zappit": {"el": "none", "hp": 9, "spd": 6.0, "size": 0.95, "aggro": false, "col": Color("ffe94a")},
	"Snowl": {"el": "water", "hp": 10, "spd": 5.2, "size": 0.95, "aggro": false, "fly": 0.9, "col": Color("dff4ff")},
	"Cactoad": {"el": "leaf", "hp": 15, "spd": 3.8, "size": 1.05, "aggro": true, "col": Color("4fb86a")},
	"Magmole": {"el": "fire", "hp": 16, "spd": 4.4, "size": 1.1, "aggro": true, "col": Color("5a4048")},
	"Gloomp": {"el": "none", "hp": 10, "spd": 4.6, "size": 1.0, "aggro": true, "fly": 0.5, "col": Color("b8a0ff")},
	"King Bonk": {"el": "none", "hp": 130, "spd": 5.4, "size": 2.6, "aggro": true, "col": Color("7a48c8")},
}
const CATCHABLE := 13
## Companion special moves (D-pad down): name, kind, cooldown in seconds
const MOVES := {
	"Blobbo": ["Body Slam", "slam", 9.0], "Snowl": ["Blizzard", "slam", 9.0], "Cactoad": ["Needle Ring", "slam", 9.0], "Magmole": ["Lava Burst", "slam", 9.0],
	"Quacko": ["Water Blast", "bolt", 8.0], "Cindercub": ["Fireball", "bolt", 8.0], "Boneboi": ["Bone Toss", "bolt", 8.0],
	"Shroomp": ["Healing Spores", "heal", 20.0], "Axolol": ["Regrow", "heal", 20.0],
	"Flapbat": ["Screech", "stun", 12.0], "Zappit": ["Thunderclap", "stun", 12.0],
	"Rokko": ["Stone Guard", "guard", 18.0], "Gloomp": ["Ghost Veil", "guard", 18.0],
}
const EL_COL := {"leaf": Color("7ed957"), "water": Color("5cc8ff"), "fire": Color("ff7a2e"), "none": Color("d8d0e0")}
const BEATS := {"leaf": "water", "water": "fire", "fire": "leaf"}

const GUARDIANS := {
	"forest": {"sp": "Shroomp", "name": "Elder Shroomp", "lvl": 8, "pos": Vector2(-72, 8)},
	"lake": {"sp": "Quacko", "name": "Sir Quacksalot", "lvl": 11, "pos": Vector2(4, 80)},
	"quarry": {"sp": "Rokko", "name": "Big Rokko", "lvl": 14, "pos": Vector2(74, 6)},
}

## Wild spawns: centre, inner/outer radius, species, level range, how many
const ZONES := [
	[Vector2(0, 0), 24, 38, "Blobbo", 1, 3, 8],
	[Vector2(-52, 4), 4, 22, "Shroomp", 3, 7, 5],
	[Vector2(-55, -6), 4, 24, "Flapbat", 4, 8, 3],
	[Vector2(0, 54), 17, 24, "Quacko", 4, 8, 5],
	[Vector2(0, 54), 17, 24, "Axolol", 6, 10, 3],
	[Vector2(54, 4), 4, 20, "Rokko", 6, 11, 5],
	[Vector2(50, -14), 2, 16, "Cindercub", 7, 12, 4],
	[Vector2(0, -44), 1, 11, "Boneboi", 10, 14, 4],
	[Vector2(30, -34), 2, 13, "Zappit", 3, 7, 3],
	[Vector2(-32, 40), 2, 14, "Snowl", 6, 10, 3],
	[Vector2(46, 30), 2, 15, "Cactoad", 6, 10, 3],
	[Vector2(-26, -50), 2, 13, "Magmole", 9, 13, 3],
]

const TILES := {"grass": Color("72c63c"), "forest": Color("3fa04a"), "dirt": Color("d8a85c"), "sand": Color("ffe39a"),
	"rock": Color("d9905a"), "ash": Color("6a5488"), "bed": Color("4aa0a8")}

static func need(lvl: int) -> int:
	return int(32.0 * pow(lvl, 1.5))

static func level(xp: float) -> int:
	var l := 1
	while l < 99 and xp >= need(l):
		xp -= need(l)
		l += 1
	return l

## 0..1 progress into the current level
static func progress(xp: float) -> float:
	var l := 1
	while l < 99 and xp >= need(l):
		xp -= need(l)
		l += 1
	return clampf(xp / need(l), 0, 1)

static func xp_for(lvl: int) -> int:
	var t := 0
	for l in range(1, lvl):
		t += need(l)
	return t

static func effect(att: String, def: String) -> float:
	if BEATS.get(att, "") == def: return 1.6
	if BEATS.get(def, "") == att: return 0.65
	return 1.0

static func catch_chance(hp_frac: float, lvl: int, taming: int) -> float:
	return clampf(0.2 + (1.0 - hp_frac) * 0.75 + taming * 0.02 - lvl * 0.02, 0.05, 0.97)
