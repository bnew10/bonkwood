class_name World extends Node3D
## Island terrain, scenery and collision. Collision is circles on a height grid: no physics engine needed.

const N := 201          # grid points per side
const CELL := 1.0
const HALF := 100.0
const LAKE := Vector2(0, 54)
const ARENA := Vector2(0, -72)
const PATHS := [
	[Vector2(0, 0), Vector2(-19, 4), Vector2(-35, -5), Vector2(-53, -1), Vector2(-72, 8)],
	[Vector2(0, 0), Vector2(21, -3), Vector2(38, 7), Vector2(57, 1), Vector2(74, 6)],
	[Vector2(0, 0), Vector2(3, -17), Vector2(-5, -33), Vector2(-1, -45), Vector2(0, -56)],
	[Vector2(0, 0), Vector2(-3, 14), Vector2(2, 27), Vector2(13, 37), Vector2(24, 50), Vector2(21, 66), Vector2(4, 80)]]
## The lie of the land: middle, reach, height, and how much of it breaks into cliffs. Too steep to climb means go round, or fly;
## the `land` test checks that everything worth reaching can still be walked to, and walked home from.
const HILLS := [[Vector2(-34, -46), 25, 21.0, 1.0], [Vector2(-62, -40), 22, 13.0, 1.0], [Vector2(38, -48), 25, 19.0, 1.0], [Vector2(63, -42), 18, 10.0, 1.0], [Vector2(-60, 34), 23, 17.0, 1.0], [Vector2(48, 47), 21, 15.0, 1.0],
	[Vector2(70, 38), 16, 8.0, 0.6], [Vector2(14, -37), 14, 11.0, 1.0], [Vector2(-18, -34), 14, 11.0, 1.0], [Vector2(33, 24), 9, 3.0, 0.0], [Vector2(-46, 18), 11, 4.0, 0.0], [Vector2(28, 76), 13, 6.5, 0.6], [Vector2(-82, -14), 13, 5.0, 0.0],
	[Vector2(-60, -14), 14, -4.5, 0.0], [Vector2(44, -20), 13, -4.0, 0.0], [Vector2(-40, 34), 12, -3.0, 0.0]]
const STEEP := 1.75       # rise over run that boots cannot grip, about 60 degrees
const RIVER := [Vector2(-8, 60), Vector2(-24, 73), Vector2(-46, 69), Vector2(-62, 76), Vector2(-76, 84)]
## Level ground: middle, height, flat out to, blended by.
const LEVEL := [[Vector2(-21, 24), 2.8, 5, 12], [Vector2(-46, -24), 4.4, 5, 13], [Vector2(-28, 48), 2.6, 5, 12], [Vector2(40, 26), 4.2, 5, 13]]

class Prop:
	var kind: String
	var pos: Vector3
	var r: float
	var hp := 0.0
	var maxhp := 0.0
	var node: Node3D
	var dead := 0.0       # seconds until regrowth
	var shake := 0.0
	var push := Vector3.RIGHT  # which way the last hit came from
	var skill := ""
	var lvl := 1
	var item := ""
	var xp := 0
	var id := ""
	var solid := true
	var tall := 99.0      # what a flyer or a good jump can clear; 99 for walls
	var size := 1.0

var hs := PackedFloat32Array()
var props: Array[Prop] = []
var grid := {}            # Vector2i(cell of 5m) -> props touching it
var map_tex: ImageTexture
var gate: Prop
var gate_blocks: Array[Prop] = []
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var fire: OmniLight3D
var motes: CPUParticles3D
var dun: Dungeon          # the dungeon being explored, if any

func setup() -> void:
	rng.seed = 1234
	noise.seed = 42
	noise.frequency = 0.022
	hs.resize(N * N)
	for j in N:
		for i in N:
			hs[j * N + i] = _raw(i * CELL - HALF, j * CELL - HALF)
	_terrain()
	_water()
	_village()
	_scatter()
	_grass()
	_air()

func _raw(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var road := path_dist(p)
	var n := noise.get_noise_2d(x, z)
	var h := 3.4 + noise.get_noise_2d(x * 0.5 + 700, z * 0.5) * 5.0 + n * 1.6
	var q := smoothstep(34, 20, p.distance_to(Vector2(58, 0)))
	h = lerpf(h, 3.0 + roundf((noise.get_noise_2d(x * 1.6 + 300, z * 1.6) + 0.35) * 4.6) * 1.5 * smoothstep(1.5, 7, road), q)      # quarry terraces, with the road cut through them
	var up := 0.0
	var crag := 0.0
	for k in HILLS:
		var t: float = p.distance_to(k[0]) / k[1] + noise.get_noise_2d(x * 1.7 + 50, z * 1.7) * 0.2
		var g: float = pow(1 - minf(t * t, 1), 2)
		up += k[2] * g
		crag = maxf(crag, k[3] * smoothstep(0.02, 0.2, g))
	# cliffs: the slope gathers into 5 m steps, except along the noise's own valleys, which stay as ramps to the top
	var step_ := up / 5.0
	var cliff := (floorf(step_) + smoothstep(0.62, 0.9, step_ - floorf(step_))) * 5.0
	crag *= smoothstep(84, 66, p.length())      # a cliff right behind a beach would shut you in with the sea
	up = lerpf(up, cliff, crag * smoothstep(-0.10, 0.06, noise.get_noise_2d(x * 1.3 - 200, z * 1.3 + 90)))
	h += up * smoothstep(2.5, 9, road)
	h = lerpf(h, 2.6, smoothstep(26, 15, p.length()))
	h = lerpf(h, 6.5, smoothstep(36, 19, p.distance_to(ARENA)))
	h = maxf(h, 1.0)
	# a stream you can wade, down a soft valley to the sea
	var wet := 99.0
	for k in RIVER.size() - 1: wet = minf(wet, p.distance_to(Geometry2D.get_closest_point_to_segment(p, RIVER[k], RIVER[k + 1])))
	wet += n * 2.5
	h = lerpf(h, minf(h, 1.4 + wet * 0.35), smoothstep(16, 7, wet))
	h = lerpf(h, -0.4, smoothstep(4.2, 2.2, wet))
	h = lerpf(h, -2.6, smoothstep(17, 11, p.distance_to(LAKE) + noise.get_noise_2d(x * 3, z * 3) * 3))
	# bays and headlands
	var bay := maxf(0, noise.get_noise_2d(x * 0.7 - 400, z * 0.7) + 0.06) * 42 * smoothstep(25, 40, p.distance_to(ARENA))
	h = lerpf(h, -5.0, smoothstep(88, 99, p.length() + noise.get_noise_2d(x * 2, z * 2) * 5 + bay))
	for g in Data.GUARDIANS.values(): h = lerpf(h, 2.8, smoothstep(14, 9, p.distance_to(g.pos)))
	for k in LEVEL: h = lerpf(h, k[1], smoothstep(k[3], k[2], p.distance_to(k[0])))
	return h

## Exact height of the terrain triangle under (x, z).
func height(x: float, z: float) -> float:
	if x > 200: return 0.0      # dungeon floor
	var fx := clampf((x + HALF) / CELL, 0, N - 1.001)
	var fz := clampf((z + HALF) / CELL, 0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var a := hs[j * N + i]
	var b := hs[j * N + i + 1]
	var c := hs[(j + 1) * N + i]
	var d := hs[(j + 1) * N + i + 1]
	if fx + fz < 1: return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1 - fx) + (b - d) * (1 - fz)

func path_dist(p: Vector2) -> float:
	var best := 99999.0
	for s in PATHS:
		for k in s.size() - 1: best = minf(best, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, s[k], s[k + 1])))
	return sqrt(best)

func tile(x: float, z: float, h: float) -> String:
	var p := Vector2(x, z)
	if h < 0.0: return "bed"
	if h < 1.15: return "sand"
	if p.distance_to(ARENA) < 27 + noise.get_noise_2d(x * 3, z * 3) * 8: return "ash"
	if path_dist(p) < 1.9 + noise.get_noise_2d(x * 5, z * 5) or p.length() < 9: return "dirt"
	if p.distance_to(Vector2(58, 0)) < 29 + noise.get_noise_2d(x * 3, z * 3) * 10: return "rock"
	if p.distance_to(Vector2(-58, 2)) < 31 + noise.get_noise_2d(x * 3, z * 3) * 10: return "forest"
	return "grass"

## Ground cover at a point: grass, forest, dirt, sand, rock, ash. The shader turns these into ragged seams.
func _cover(x: float, z: float, h: float) -> PackedFloat32Array:
	var p := Vector2(x, z)
	var n3 := noise.get_noise_2d(x * 3, z * 3)
	var sand := smoothstep(1.5, 0.95, h + n3 * 0.5)
	var ash := smoothstep(29, 25, p.distance_to(ARENA) - n3 * 8)
	var dirt := maxf(smoothstep(2.7, 1.2, path_dist(p) - noise.get_noise_2d(x * 5, z * 5) * 1.6), smoothstep(10.5, 7.5, p.length() - n3 * 3))
	var rock := smoothstep(31, 27, p.distance_to(Vector2(58, 0)) - n3 * 10)
	var wood := smoothstep(34, 28, p.distance_to(Vector2(-58, 2)) - n3 * 10)
	var out := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	var left := 1.0
	for q in [[3, sand], [5, ash], [2, dirt], [4, rock], [1, wood], [0, 1.0]]:
		out[q[0]] = left * q[1]
		left *= 1.0 - q[1]
	return out

func _terrain() -> void:
	var img := Image.create(100, 100, false, Image.FORMAT_RGB8)
	for j in 100:
		for i in 100:
			var x := i * 2.0 - HALF + 1
			var z := j * 2.0 - HALF + 1
			var h := height(x, z)
			img.set_pixel(i, j, Color("2f9fc4") if h < 0 else (Data.TILES[tile(x, z, h)] as Color).darkened(clampf((height(x - 1, z) - height(x + 1, z)) * 0.12, -0.2, 0.3)))
	map_tex = ImageTexture.create_from_image(img)
	var mat := Art.shader("terrain")
	mat.set_shader_parameter("mats", Art.mats)
	var cols := PackedColorArray()
	var u2s := PackedVector2Array()
	cols.resize(N * N)
	u2s.resize(N * N)
	for j in N:
		for i in N:
			var w := _cover(i - HALF, j - HALF, hs[j * N + i])
			cols[j * N + i] = Color(w[0], w[1], w[2], w[3])
			u2s[j * N + i] = Vector2(w[4], w[5])
	const T := 40       # tiles of 40 m, so what is behind the camera costs nothing
	for cj in 5:
		for ci in 5:
			var vs := PackedVector3Array()
			var ns := PackedVector3Array()
			var cs := PackedColorArray()
			var us := PackedVector2Array()
			var ix := PackedInt32Array()
			for j in range(cj * T, cj * T + T + 1):
				for i in range(ci * T, ci * T + T + 1):
					var q := j * N + i
					vs.append(Vector3(i - HALF, hs[q], j - HALF))
					ns.append(Vector3(hs[j * N + maxi(i - 1, 0)] - hs[j * N + mini(i + 1, N - 1)], 2, hs[maxi(j - 1, 0) * N + i] - hs[mini(j + 1, N - 1) * N + i]).normalized())
					cs.append(cols[q])
					us.append(u2s[q])
			for j in T:
				for i in T:
					var q := j * (T + 1) + i
					ix.append_array([q, q + 1, q + T + 1, q + 1, q + T + 2, q + T + 1])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = vs
			arr[Mesh.ARRAY_NORMAL] = ns
			arr[Mesh.ARRAY_COLOR] = cs
			arr[Mesh.ARRAY_TEX_UV2] = us
			arr[Mesh.ARRAY_INDEX] = ix
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.mesh = m
			add_child(mi)

func _water() -> void:
	var mi := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(1400, 1400)
	mi.mesh = pl
	mi.material_override = Art.shader("water")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# rock stacks out at sea give the horizon some depth
	for i in 16:
		var a := i * TAU / 16 + rng.randf() * 0.3
		var d := rng.randf_range(135, 260)
		var st := Art.prop("stack", i % 2)
		st.position = Vector3(cos(a) * d, -4, sin(a) * d)
		st.rotation.y = rng.randf() * TAU
		st.scale = Vector3(1, rng.randf_range(0.5, 1.25), 1) * rng.randf_range(0.7, 1.6)
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st)

## Specks fade out near the lens, where one would be a big square.
func _soften(m: StandardMaterial3D) -> void:
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 3.0
	m.distance_fade_max_distance = 6.0

## Things that drift: pollen that follows you, fire and smoke in the village.
func _air() -> void:
	motes = CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := Art.glow(Color("fff2b8"), 1.6)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	_soften(m)
	q.material = m
	motes.mesh = q
	motes.amount = 70
	motes.lifetime = 7
	motes.preprocess = 7
	motes.local_coords = false
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(14, 3.5, 14)
	motes.gravity = Vector3(0.12, 0.03, 0.05)
	motes.direction = Vector3(1, 0.2, 0.4)
	motes.spread = 60
	motes.initial_velocity_min = 0.1
	motes.initial_velocity_max = 0.5
	var c := Curve.new()
	for k in [[0, 0], [0.2, 1], [0.8, 1], [1, 0]]: c.add_point(Vector2(k[0], k[1]))
	motes.scale_amount_curve = c
	add_child(motes)
	var at := Vector3(0, height(0, 7), 7)
	for i in 3:
		var f := Art.flame([1.5, 1.05, 0.95][i])
		f.position = at + Vector3([0, 0.28, -0.26][i], 0.2, [0, 0.12, -0.1][i])
		add_child(f)
	fire = OmniLight3D.new()
	fire.light_color = Color("ff9a45")
	fire.omni_range = 9
	fire.position = at + Vector3(0, 1.2, 0)
	add_child(fire)
	var em := CPUParticles3D.new()
	var eq := QuadMesh.new()
	eq.size = Vector2(0.07, 0.07)
	var emat := Art.glow(Color("ff9a3a"), 3.0)
	_soften(emat)
	emat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	eq.material = emat
	em.mesh = eq
	em.amount = 14
	em.lifetime = 1.8
	em.gravity = Vector3(0.4, 1.2, 0)
	em.direction = Vector3.UP
	em.spread = 25
	em.initial_velocity_min = 0.8
	em.initial_velocity_max = 2.0
	em.scale_amount_curve = c
	em.position = at + Vector3(0, 0.6, 0)
	add_child(em)

func add_prop(kind: String, x: float, z: float, r: float, rot := 0.0, sc := 1.0, variant := 0) -> Prop:
	var p := Prop.new()
	p.kind = kind
	p.pos = Vector3(x, height(x, z), z)
	if kind in ["tree", "oak", "stone", "copper", "iron", "gold"]:      # on a slope, sink to the downhill side so no roots hang in the air
		for a in 4: p.pos.y = minf(p.pos.y, height(x + cos(a * PI / 2) * r, z + sin(a * PI / 2) * r))
	p.r = r
	p.size = sc
	p.tall = {"pot": 0.9, "chest": 1.0, "fence": 1.2, "stone": 1.6, "copper": 1.6, "iron": 1.6, "gold": 1.6, "campfire": 1.0, "anvil": 1.2, "board": 2.6, "stall": 3.2, "lamp": 3.4, "house": 5.6, "dome": 4.4, "ship": 3.4, "mast": 3.6, "tree": 4.2, "oak": 5.0}.get(kind, 99.0) * sc
	if kind != "block":
		p.node = Art.prop(kind, variant)
		p.node.position = p.pos
		p.node.rotation.y = rot
		p.node.scale = Vector3.ONE * sc
		add_child(p.node)
	match kind:
		"tree": _res(p, 14, "Woodcutting", 1, "log", 20)
		"oak": _res(p, 34, "Woodcutting", 3, "oak", 45)
		"copper": _res(p, 18, "Mining", 1, "copper", 22)
		"iron": _res(p, 40, "Mining", 3, "iron", 50)
		"gold": _res(p, 70, "Mining", 6, "gold", 90)
		"pot": _res(p, 1, "", 1, "coin", 0)
	props.append(p)
	for cx in range(floori((x - r - 1) / 5), floori((x + r + 1) / 5) + 1):
		for cz in range(floori((z - r - 1) / 5), floori((z + r + 1) / 5) + 1):
			grid.get_or_add(Vector2i(cx, cz), []).append(p)
	return p

func _res(p: Prop, hp: float, skill: String, lvl: int, item: String, xp: int) -> void:
	p.hp = hp
	p.maxhp = hp
	p.skill = skill
	p.lvl = lvl
	p.item = item
	p.xp = xp

func _village() -> void:
	var i := 0
	for h in [Vector2(-13, -9), Vector2(13, -10), Vector2(-14, 9), Vector2(14, 10)]:
		add_prop("house" if i % 2 == 0 else "dome", h.x * 1.1, h.y * 1.1, 4.0, atan2(-h.x, -h.y), 1.28, i / 2)
		i += 1
	add_prop("campfire", 0, 7, 0.9)
	add_prop("ship", -21, 24, 4.0, 2.5)
	for m in [[-19.5, -3.5], [18.5, 2.5], [8.5, 16.5], [-6.5, -15.5]]: add_prop("mast", m[0], m[1], 0.5)
	add_prop("board", 5.6, -8.6, 1.0, -0.3)
	for d: Dictionary in Dungeon.ALL.values(): add_prop("arch", d.pos.x, d.pos.y, 2.2, atan2(-d.pos.x, -d.pos.y))
	add_prop("anvil", 8.6, -3.2, 0.7, 0.4)
	add_prop("stall", -8.5, -2.5, 1.6, PI / 2)
	for p in [Vector2(-9.5, -9), Vector2(-9, -10.2), Vector2(9.5, -11), Vector2(10, 7), Vector2(-10.5, 7.4), Vector2(9, 8), Vector2(-8, 1.6), Vector2(17, -7)]:
		add_prop("pot", p.x, p.y, 0.45)
	for g: String in Data.GUARDIANS:
		var c: Vector2 = Data.GUARDIANS[g].pos
		for s in [-1, 1]:
			var side: Vector2 = c - c.normalized() * 10.5 + c.normalized().orthogonal() * 3.6 * s
			add_prop("totem", side.x, side.y, 0.7, atan2(-c.x, -c.y))
	for l in [[3.2, -13.0, 0.0], [-3.2, 13.5, PI], [-15.5, 3.4, PI / 2], [15.5, -1.6, -PI / 2], [-4.6, -4.6, 0.6], [5.2, 4.4, 3.6]]:
		add_prop("lamp", l[0], l[1], 0.2, l[2])
	for h in [Vector2(-13, -9), Vector2(13, -10), Vector2(-14, 9), Vector2(14, 10)]:       # a low fence behind each cottage
		var o: Vector2 = h.normalized()
		for k in [-2, -1, 0, 1, 2]:
			var f: Vector2 = h * 1.1 + o * 5.6 + o.orthogonal() * k * 2.0
			add_prop("fence", f.x, f.y, 0.7, atan2(o.x, o.y))
	# boss arena: ring of boulders with one gated gap
	for k in 26:
		var a := PI / 2 + (k + 0.5) * TAU / 26
		if absf(angle_difference(a, PI / 2)) < 0.22: continue
		add_prop("boulder", ARENA.x + cos(a) * 18.5, ARENA.y + sin(a) * 18.5, 2.3, a, 1.0, k % 3)
	gate = add_prop("gate", 0, ARENA.y + 18.5, 0.1)
	for k in 7:
		gate_blocks.append(add_prop("block", -3.6 + k * 1.2, ARENA.y + 18.5, 0.8))
	# chests off the beaten track
	i = 0
	for c in [Vector2(-36, -43), Vector2(-60, 34), Vector2(36, -46), Vector2(-30, 62), Vector2(48, 44), Vector2(80, -20), Vector2(-74, -22), Vector2(30, 76)]:
		var pr := add_prop("chest", c.x, c.y, 0.8, atan2(-c.x, -c.y))
		pr.id = "chest%d" % i
		i += 1

func open_gate() -> void:
	gate.solid = false
	for b in gate_blocks: b.solid = false
	create_tween().tween_property(gate.node, "position:y", gate.pos.y - 6.0, 2.0)

func _free_spot(p: Vector2, r: float) -> bool:
	var h := height(p.x, p.y)
	if h < 1.0 or p.length() < 19 or path_dist(p) < 3 or p.distance_to(ARENA) < 24: return false
	for g in Data.GUARDIANS.values():
		if p.distance_to(g.pos) < 12: return false
	for q in props:
		if Vector2(q.pos.x, q.pos.z).distance_to(p) < q.r + r + 1.3: return false
	return true

func _scatter() -> void:
	# kind, centre, spread, count, collision radius
	for s in [["tree", Vector2(0, 0), 32, 26, 0.55], ["tree", Vector2(-50, 2), 28, 62, 0.55], ["oak", Vector2(-62, -2), 24, 26, 0.75], ["copper", Vector2(46, 2), 20, 14, 1.1], ["copper", Vector2(24, -4), 7, 2, 1.1],
			["iron", Vector2(58, 0), 24, 13, 1.1], ["gold", Vector2(66, -10), 20, 6, 1.1], ["stone", Vector2(58, 0), 28, 16, 1.4], ["tree", Vector2(0, 0), 84, 75, 0.55], ["stone", Vector2(0, 0), 84, 14, 1.4]]:
		var made := 0
		for attempt in 600:
			if made >= s[3]: break
			var p: Vector2 = s[1] + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * s[2]
			if not _free_spot(p, s[4]): continue
			if s[0] == "tree" and tile(p.x, p.y, height(p.x, p.y)) == "rock": continue
			add_prop(s[0], p.x, p.y, s[4], rng.randf() * TAU, rng.randf_range(0.85, 1.25) * (1.45 if s[0] in ["tree", "oak"] else 1.0), rng.randi() % 3)
			made += 1

func _grass() -> void:
	var kinds := {     # mesh, share of spots
		"grass": Art.tuft(6, 0.46, 0.105, 1), "tall": Art.tuft(8, 0.74, 0.10, 2), "fern": Art.tuft(11, 0.75, 0.12, 3), "flower": Art.flower()}
	var chunks := {}
	for k in 90000:
		var p := Vector2(rng.randf_range(-92, 92), rng.randf_range(-92, 92))
		var h := height(p.x, p.y)
		if h < 1.15: continue
		var w := _cover(p.x, p.y, h)
		if rng.randf() > w[0] + w[1] * 0.9: continue
		if absf(height(p.x + 0.5, p.y) - height(p.x - 0.5, p.y)) + absf(height(p.x, p.y + 0.5) - height(p.x, p.y - 0.5)) > 1.15: continue
		var lush := noise.get_noise_2d(p.x * 2.2 + 500, p.y * 2.2)
		var col := Color("6fae42").lerp(Color("9cc04a"), clampf(lush * 1.6 + 0.4, 0, 1)).lerp(Color("5aa05a"), w[1] / (w[0] + w[1]))
		var kind := "grass"
		var r := rng.randf()
		if w[1] > 0.5 and r < 0.12: kind = "fern"
		elif lush > 0.12 and r < 0.35: kind = "tall"
		elif lush < 0.05 and r > 0.955:
			kind = "flower"
			col = [Color("ff7fae"), Color("ffe066"), Color("ffffff"), Color("a98bff"), Color("ff8a5c")][clampi(int((noise.get_noise_2d(p.x + 90, p.y) + 0.5) * 5 + rng.randf()), 0, 4)]
		var key := [floori(p.x / 16), floori(p.y / 16), kind]
		chunks.get_or_add(key, []).append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3)), Vector3(p.x, h - 0.03, p.y)), col.darkened(rng.randf() * 0.14)])
	var mat := Art.shader("grass")
	for key: Array in chunks:
		var spots: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = kinds[key[2]]
		mm.instance_count = spots.size()
		var mid := Vector3(key[0] * 16 + 8, 0, key[1] * 16 + 8)
		for k in spots.size():
			mm.set_instance_transform(k, spots[k][0].translated(-mid))
			mm.set_instance_color(k, spots[k][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.position = mid
		mi.visibility_range_end = 50      # blades have shrunk away by 38 m, and a chunk corner is 11.3 m from its middle
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

## Does a pistol bolt end here: ground, wall, or something solid in the way?
func shot_stops(p: Vector3) -> bool:
	if dun and p.x > 200: return dun.solid(dun.at(p.x, p.z))
	if p.y < height(p.x, p.z): return true
	for q: Prop in grid.get(Vector2i(floori(p.x / 5), floori(p.z / 5)), []):
		if q.solid and q.dead <= 0 and p.y < q.pos.y + q.tall and Vector2(p.x - q.pos.x, p.z - q.pos.z).length() < q.r: return true
	return false

## Which way is down, and how steep: rise over run.
func slope(x: float, z: float) -> Vector2:
	if x > 200: return Vector2.ZERO
	var fx := clampf((x + HALF) / CELL, 0, N - 1.001)
	var fz := clampf((z + HALF) / CELL, 0, N - 1.001)
	var i := int(fz) * N + int(fx)
	if fx - int(fx) + fz - int(fz) < 1: return Vector2(hs[i] - hs[i + 1], hs[i] - hs[i + N]) / CELL      # the very triangle underfoot: flat ground beside a cliff is flat
	return Vector2(hs[i + N] - hs[i + N + 1], hs[i + 1] - hs[i + N + 1]) / CELL

## A cliff face. Banks, beaches and the outer rim never count, or you could be shut in with the sea.
func cliff(x: float, z: float) -> bool: return height(x, z) > 4.0 and Vector2(x, z).length() < 68 and slope(x, z).length() > STEEP

## Is this a step up something too steep to stand on?
func _sheer(from: Vector3, x: float, z: float) -> bool:
	var h := height(x, z)
	return h > from.y + 0.001 and h > height(from.x, from.z) and cliff(x, z)

## Pushes a circle out of solid props and keeps it out of deep water and off the map.
func move(from: Vector3, to: Vector3, r: float, swim := false, climb := false) -> Vector3:
	if dun and from.x > 200: return dun.move(from, to, r)
	for p: Prop in grid.get(Vector2i(floori(to.x / 5), floori(to.z / 5)), []):
		if not p.solid or p.dead > 0 or to.y > p.pos.y + p.tall: continue
		var d := Vector2(to.x - p.pos.x, to.z - p.pos.z)
		var m := r + p.r
		if d.length_squared() < m * m:
			var l := d.length()
			d = d / l if l > 0.01 else Vector2.RIGHT
			var out := minf(m - l, maxf(0.35, Vector2(to.x - from.x, to.z - from.z).length() * 1.5))      # coming down on top of something slides you off
			to.x += d.x * out
			to.z += d.y * out
	var floor_h := -9.0 if swim else -0.55
	if Vector2(to.x, to.z).length() > 95: floor_h = 99.0
	if height(to.x, to.z) < floor_h or (not climb and _sheer(from, to.x, to.z)):
		if height(to.x, from.z) >= floor_h and not _sheer(from, to.x, from.z): to.z = from.z
		elif height(from.x, to.z) >= floor_h and not _sheer(from, from.x, to.z): to.x = from.x
		else: to = Vector3(from.x, to.y, from.z)
	return to

func tick(dt: float, player: Vector3) -> void:
	motes.position = player + Vector3(0, 2.5, 0)
	fire.light_energy = 2.2 + sin(Game.I.clock * 11) * 0.3 + sin(Game.I.clock * 23.7) * 0.25
	for p in props:
		if p.dead > 0:
			p.dead -= dt
			if p.dead <= 0:
				if p.pos.distance_to(player) < p.r + 1.5:
					p.dead = 1.0      # don't regrow on top of the player
				else:
					p.hp = p.maxhp
					p.node.visible = true
					p.node.scale = Vector3.ONE * 0.1
					create_tween().tween_property(p.node, "scale", Vector3.ONE * p.size, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		elif p.shake > 0:
			p.shake = maxf(0, p.shake - dt * 1.8)
			var sway := sin(p.shake * 26) * p.shake * p.shake * 0.11
			p.node.rotation = Vector3(sway * p.push.z, p.node.rotation.y, -sway * p.push.x)
