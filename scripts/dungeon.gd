class_name Dungeon extends Node3D
## One indoor area, built from a text map far off to the side of the island.
## Every map runs in the same order: beat the guards for a key, unlock D, solve the crystals to open P, beat the miniboss.
## # wall  . floor  t torch  S way in and out  e enemy  g guard  k where the key drops  1-4 crystals  M miniboss  T treasure

const X0 := 500.0
const CELL := 3.0
const ALL := {
	"cellar": {"name": "Mossy Cellar", "pos": Vector2(-46, -24), "lvl": 6, "mobs": ["Blobbo", "Shroomp", "Gloomp"], "boss": "Gloomp", "title": "Moaning Mona",
		"wall": Color("6f8f6a"), "floor": Color("8a9a78"), "trim": Color("b8433f"), "map": [
		"###############",
		"#t...t#t.....t#",
		"#..g..#.1...2.#",
		"#.....#.......#",
		"#..k..D...3...#",
		"#..g..#.......#",
		"#.....#t.....t#",
		"###.######P####",
		"#t...t#t.....t#",
		"#.e...#...M...#",
		"#..S..#.......#",
		"#.....#..T....#",
		"#t...t#t.....t#",
		"###############"]},
	"vault": {"name": "Sunken Vault", "pos": Vector2(-28, 48), "lvl": 9, "mobs": ["Axolol", "Quacko", "Gloomp"], "boss": "Axolol", "title": "Gill the Drowned",
		"flame": Color("4ad0ff"), "wall": Color("5f8fb8"), "floor": Color("86a8b8"), "trim": Color("2f8f9a"), "map": [
		"#####################",
		"#t...t#t...t#t.....t#",
		"#.S...#..g..#.1...2.#",
		"#..e......k.D...4...#",
		"#.....#..g..#.3.....#",
		"#t...t#t...t#t.....t#",
		"################P####",
		"#t.................t#",
		"#....M.......e......#",
		"#.T.................#",
		"#t......e..........t#",
		"#####################"]},
	"crypt": {"name": "Ember Crypt", "pos": Vector2(40, 26), "lvl": 13, "mobs": ["Boneboi", "Magmole", "Gloomp"], "boss": "Magmole", "title": "Scorchy Senior",
		"wall": Color("9a5f58"), "floor": Color("b08a78"), "trim": Color("7a2f6a"), "map": [
		"###################",
		"#t....t#t........t#",
		"#..T...#...e......#",
		"#...M..P....1..2..#",
		"#......#...3..4...#",
		"#t....t#t........t#",
		"############D######",
		"#t.....t##t......t#",
		"#.S...........kg..#",
		"#..e....##..g.....#",
		"#t.....t##t......t#",
		"###################"]},
}

var id := ""
var info: Dictionary
var open := {}            # doors that have been opened
var doors := {}           # Vector2i -> node
var start := Vector3.ZERO
var key_at := Vector3.ZERO
var chest_at := Vector3.ZERO
var chest: MeshInstance3D
var looted := false
var guards := []
var boss_ref: Array = []  # untyped so a freed boss can be tested for
var keys := 0
var key_made := false
var crystals := []        # {node, n, pos, lit}
var next := 1
var lamps := []

func cell(c: int, r: int) -> Vector3:
	return Vector3(X0 + (c + 0.5) * CELL, 0, (r + 0.5) * CELL)

func at(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x - X0) / CELL), floori(z / CELL))

func solid(c: Vector2i) -> bool:
	if c.y < 0 or c.y >= info.map.size() or c.x < 0 or c.x >= info.map[c.y].length(): return true
	var ch: String = info.map[c.y][c.x]
	return ch == "#" or (ch in "DP" and not open.has(ch))

func _blocked(x: float, z: float, r: float) -> bool:
	for s in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		if solid(at(x + s.x, z + s.y)): return true
	return false

func move(from: Vector3, to: Vector3, r: float) -> Vector3:
	r = minf(r, 1.2)
	if _blocked(from.x, from.z, r):       # shoved into a wall: ease back to the middle of the tile
		var c := at(from.x, from.z)
		var mid := cell(c.x, c.y)
		return Vector3(lerpf(from.x, mid.x, 0.2), to.y, lerpf(from.z, mid.z, 0.2))
	if _blocked(to.x, from.z, r): to.x = from.x
	if _blocked(to.x, to.z, r): to.z = from.z
	return to

## True when nothing solid stands between two points.
func clear(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b)) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if solid(at(p.x, p.z)): return false
	return true

func setup(which: String) -> void:
	id = which
	info = ALL[which]
	var parts := []
	var ground := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(which)
	var spots := []
	for r in info.map.size():
		for c in info.map[r].length():
			var ch: String = info.map[r][c]
			var p := cell(c, r)
			if ch == "#":
				var w: Color = info.wall.darkened(rng.randf() * 0.18)
				parts.append(["box", p + Vector3(0, 1.3, 0), Vector3(CELL, 2.8, CELL), w, Vector3.ZERO, "brick"])
				parts.append(["box", p + Vector3(0, 0.14, 0), Vector3(CELL + 0.24, 0.5, CELL + 0.24), w.darkened(0.25), Vector3.ZERO, "flag"])
				parts.append(["box", p + Vector3(0, 2.85, 0), Vector3(CELL + 0.2, 0.34, CELL + 0.2), w.lightened(0.18), Vector3.ZERO, "flag"])
				if r + 1 < info.map.size() and info.map[r + 1][c] != "#":
					if rng.randf() < 0.3:        # a hanging banner, or a crack of moss
						parts.append(["box", p + Vector3(0, 1.75, CELL / 2 + 0.06), Vector3(0.95, 1.5, 0.05), info.trim, Vector3.ZERO, "cloth"])
						for x in [-0.72, 0.72]: parts.append(["box", p + Vector3(x, 1.5, CELL / 2 + 0.05), Vector3(0.07, 2.0, 0.05), info.get("flame", Color("ff9a4a")), Vector3.ZERO, "glow"])      # ship lights
						parts.append(["box", p + Vector3(0, 2.52, CELL / 2 + 0.08), Vector3(1.2, 0.09, 0.12), Color("ffc12e"), Vector3.ZERO, "metal"])
						parts.append(["gem", p + Vector3(0, 1.8, CELL / 2 + 0.09), Vector3(0.36, 0.5, 0.08), Color("ffe3a0")])
					elif rng.randf() < 0.4: parts.append(["ball", p + Vector3(rng.randf_range(-1, 1), rng.randf_range(0.4, 2.2), CELL / 2), Vector3(1.3, 0.7, 0.18), info.trim.lerp(Color("4f8a4a"), 0.7)])
				continue
			ground.append(["box", p + Vector3(0, -0.25, 0), Vector3(CELL, 0.5, CELL), info.floor.darkened(0.07 * ((r + c) % 2) + rng.randf() * 0.08), Vector3.ZERO, "flag"])
			if ch == "." and rng.randf() < 0.22:
				for k in 3: ground.append(["ball", p + Vector3(rng.randf_range(-1.2, 1.2), 0.03, rng.randf_range(-1.2, 1.2)), Vector3(0.3, 0.22, 0.26) * rng.randf_range(0.5, 1.1), info.wall.lightened(0.1), Vector3.ZERO, "rock"])
			match ch:
				"S": start = p
				"k": key_at = p
				"T": chest_at = p
				"t": _torch(p)
				"D", "P": _door(ch, Vector2i(c, r), p)
				"1", "2", "3", "4": spots.append(p)
	add_child(Art.made(ground, "", 0.36))
	var walls := Art.made(parts, "", 0.42)
	# walls closer than the hero dissolve, so the camera always sees into the room
	var cut: ShaderMaterial = Art.mat.duplicate()
	cut.set_shader_parameter("fade_near", 5.0)
	cut.set_shader_parameter("fade_far", 9.0)
	walls.material_override = cut
	add_child(walls)
	add_child(Game.I.beam(start, Color("6fe0ff"), 2.6))
	spots.shuffle()
	for i in spots.size():
		var s := 0.5 + i * 0.32
		var n := Node3D.new()
		var g := MeshInstance3D.new()
		g.mesh = Art.build([["gem", Vector3(0, 0.6 + s * 0.95, 0), Vector3(s, s * 1.9, s), Color.WHITE, Vector3.ZERO, "gem"], ["gem", Vector3(s * 0.5, 0.5 + s * 0.45, 0.1), Vector3(s, s * 1.9, s) * 0.45, Color.WHITE, Vector3(0, 0, -24), "gem"], ["gem", Vector3(-s * 0.45, 0.5 + s * 0.45, -0.1), Vector3(s, s * 1.9, s) * 0.4, Color.WHITE, Vector3(8, 0, 26), "gem"]])
		g.material_override = Art.shader("crystal")
		n.add_child(g)
		var l := OmniLight3D.new()
		l.omni_range = 4.5
		l.position.y = 1.2 + s
		n.add_child(l)
		n.position = spots[i]
		add_child(n)
		var base := Art.made([["cyl", Vector3(0, 0.15, 0), Vector3(1.5, 0.3, 1.5), info.wall, Vector3.ZERO, "flag"], ["cyl", Vector3(0, 0.36, 0), Vector3(1.15, 0.2, 1.15), Color("ffc12e"), Vector3.ZERO, "metal"]])
		base.position = spots[i]
		add_child(base)
		crystals.append({"node": n, "n": i + 1, "pos": spots[i], "lit": false})
	_paint()

func populate() -> void:
	for r in info.map.size():
		for c in info.map[r].length():
			var ch: String = info.map[r][c]
			if not ch in "egM": continue
			var p := cell(c, r)
			var sp: String = info.boss if ch == "M" else info.mobs.pick_random()
			var m := Game.I.spawn(sp, info.lvl + (3 if ch == "M" else randi_range(-1, 1)), Vector2(p.x, p.z), 1 if ch == "M" else 0)
			if ch == "g": guards.append(m)
			if ch == "M":
				m.gid = "dun_" + id
				m.title = info.title
				boss_ref.append(m)

func _torch(p: Vector3) -> void:
	var iron := Color("4a4458")
	var n := Art.made([["cyl", Vector3(0, 0.08, 0), Vector3(0.6, 0.16, 0.6), iron, Vector3.ZERO, "metal"], ["cyl", Vector3(0, 0.6, 0), Vector3(0.14, 1.1, 0.14), iron, Vector3.ZERO, "metal"], ["cone", Vector3(0, 1.18, 0), Vector3(0.75, 0.4, 0.75), iron, Vector3(180, 0, 0), "metal"], ["cyl", Vector3(0, 1.37, 0), Vector3(0.6, 0.06, 0.6), Color("ff7a2a"), Vector3.ZERO, "glow"]], "torch")
	n.position = p
	add_child(n)
	var f := Art.flame(0.95, info.get("flame", Color("ff8a2a")))
	f.position = p + Vector3(0, 1.3, 0)
	add_child(f)
	var l := OmniLight3D.new()
	l.light_color = info.get("flame", Color("ff9a4a"))
	l.omni_range = 8.5
	l.omni_attenuation = 1.3
	l.light_energy = 2.4
	l.position = p + Vector3(0, 2.2, 0)
	add_child(l)
	lamps.append(l)

func _door(ch: String, c: Vector2i, p: Vector3) -> void:
	var gold := Color("ffc12e")
	var side: bool = info.map[c.y][c.x - 1] != "#"       # passage runs left to right
	var parts := [["box", Vector3(0, 1.25, 0), Vector3(3, 2.5, 0.55), Color("8f5f3c") if ch == "D" else Color("6a5aa8"), Vector3.ZERO, "plank" if ch == "D" else "brick"]]
	for y in [0.45, 2.05]: parts.append(["box", Vector3(0, y, 0), Vector3(3.02, 0.24, 0.68), gold if ch == "D" else Color("4a4070"), Vector3.ZERO, "metal"])
	if ch == "D": parts += [["cyl", Vector3(0, 1.25, 0), Vector3(1.0, 0.8, 1.0), gold, Vector3(90, 0, 0), "metal"], ["ball", Vector3(0, 1.34, 0), Vector3(0.26, 0.26, 0.9), Color("1a0f24")], ["box", Vector3(0, 1.12, 0), Vector3(0.13, 0.34, 0.86), Color("1a0f24")]]
	else:
		for i in 3: parts.append(["gem", Vector3(-0.8 + i * 0.8, 1.25, 0), Vector3(0.5, 0.95, 0.85), Color("8a7aff"), Vector3.ZERO, "gem"])
	var n := Art.made(parts, "", 0.5)
	n.position = p
	n.rotation.y = PI / 2 if side else 0.0
	add_child(n)
	doors[ch] = n

func unlock(ch: String) -> void:
	open[ch] = true
	Game.I.sfx("slam")
	Game.I.shake(0.4)
	create_tween().tween_property(doors[ch], "position:y", -3.2, 0.7)

func boss_alive() -> bool:
	return is_instance_valid(boss_ref[0]) and boss_ref[0].alive()

func tick(_dt: float) -> void:
	var g := Game.I
	for i in lamps.size(): lamps[i].light_energy = 2.3 + sin(g.clock * 10 + i * 2.3) * 0.25 + sin(g.clock * 23 + i) * 0.2
	for c in crystals: c.node.rotation.y = g.clock * (3.0 if c.lit else 0.6)
	if not key_made and guards.all(func(m): return not is_instance_valid(m) or not m in g.critters):
		key_made = true
		g.drop("key", 1, key_at)
		g.sfx("caught")
		g.ui.toast("A key appeared!", Color("ffd23e"))
	if chest == null and not boss_alive():
		chest = Art.prop("chest", 0)
		chest.position = chest_at
		add_child(chest)
		g.burst(chest_at + Vector3(0, 1, 0), Color("ffd23e"), 24, 7)

func _paint() -> void:
	for c in crystals:
		var col := Color("ffc93a") if c.lit else Color("6a5ae8")
		c.node.get_child(0).set_instance_shader_parameter("tint", col)
		c.node.get_child(1).light_color = col
		c.node.get_child(1).light_energy = 3.0 if c.lit else 1.1

## The player swung: did they ring a crystal? Smallest to biggest opens the way.
func strike(p: Vector3, f: Vector3) -> bool:
	var hit := {}
	for c in crystals:
		var d: Vector3 = (c.pos - p) * Vector3(1, 0, 1)
		if d.length() < 2.6 and (d.length() < 1.0 or d.normalized().dot(f) > 0.2) and (hit.is_empty() or d.length() < p.distance_to(hit.pos)): hit = c
	if hit.is_empty(): return false
	var g := Game.I
	if hit.lit or open.has("P"): return true
	g.burst(hit.pos + Vector3(0, 1.4, 0), Color("ffe14a"), 12, 5)
	if hit.n == next:
		hit.lit = true
		next += 1
		g.sfx("coin", 0.7 + next * 0.15)
		if next > crystals.size():
			unlock("P")
			g.sfx("fanfare")
			g.ui.toast("The way is open!", Color("9ff0ff"))
	else:
		for c in crystals: c.lit = false
		next = 1
		g.sfx("escape")
		g.ui.toast("Wrong order! Smallest first", Color("ff9a9a"))
	_paint()
	return true

func objective() -> String:
	if looted: return "Cleared! Take the blue circle out"
	if chest: return "Open the treasure"
	if open.has("P"): return "Beat " + info.title
	if open.has("D"): return "Bonk the crystals, smallest first"
	if keys > 0: return "Unlock the golden door"
	return "Pick up the key" if key_made else "Beat the guards for the key"
