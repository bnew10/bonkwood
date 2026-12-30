class_name Art
## Every model in the game. Creatures and rocks are sculpted (see Sculpt) and baked to assets/ by tools/bake.gd;
## buildings and tools are assembled from bevelled, textured pieces; trees are bark plus leaf cards.

const L := {"grass": 0, "forest": 1, "dirt": 2, "sand": 3, "canyon": 4, "ash": 5, "skin": 6, "bark": 7, "plank": 8, "shingle": 9, "brick": 10,
	"plaster": 11, "flag": 12, "rock": 13, "cloth": 14, "glow": 15, "gem": 16, "metal": 17, "core": 18, "trunk": 19}
## sculpt styles: [detail, layer, texture density, faceted, melt, roughness]
const STYLES := {"skin": [30, 6, 0.8, false, 0.12, 0.0], "small": [22, 6, 0.8, false, 0.06, 0.0], "lean": [32, 6, 0.8, false, 0.012, 0.0], "rock": [15, 13, 0.34, true, 0.3, 0.32], "sea": [34, 13, 0.12, true, 1.2, 1.4], "canyon": [15, 4, 0.34, true, 0.3, 0.32], "metal": [36, 17, 0.8, false, 0.05, 0.0], "clay": [30, 14, 0.8, false, 0.05, 0.0]}

static var mats: Texture2DArray
static var mat: ShaderMaterial
static var eye_mat: ShaderMaterial
static var leaf_mat: ShaderMaterial
static var eye_mesh: SphereMesh
static var cache := {}
static var baking := false
static var jobs := []        # filled while baking: [key, parts, style]

static func shader(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % n)
	return m

static func setup() -> void:
	var strip: Image = (load("res://textures/materials.png") as Texture2D).get_image()
	if strip.is_compressed(): strip.decompress()
	strip.convert(Image.FORMAT_RGBA8)
	var slices: Array[Image] = []
	for i in strip.get_height() / 64:
		var im := strip.get_region(Rect2i(0, i * 64, 64, 64))
		im.generate_mipmaps()
		slices.append(im)
	mats = Texture2DArray.new()
	mats.create_from_images(slices)
	mat = shader("surface")
	mat.set_shader_parameter("mats", mats)
	eye_mat = shader("eye")
	leaf_mat = shader("foliage")
	leaf_mat.set_shader_parameter("leaves", load("res://textures/leaves.png"))
	eye_mesh = SphereMesh.new()
	eye_mesh.radius = 0.5
	eye_mesh.height = 1.0
	eye_mesh.radial_segments = 20
	eye_mesh.rings = 10

## Unlit colour. power above 1 blooms.
static func glow(c: Color, power := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * power, c.g * power, c.b * power, c.a)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if c.a < 1: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func dress(m: ArrayMesh) -> ArrayMesh:
	for i in m.get_surface_count(): m.surface_set_material(i, leaf_mat if m.surface_get_name(i) == "leaf" else mat)
	return m

## Sculpted model. parts: [shape, position, size, colour, (rotation in degrees)]; "eye" parts become living eyes.
static func node(parts: Array, key: String, style := "skin") -> MeshInstance3D:
	var solid := parts.filter(func(p): return p[0] != "eye")
	var mi := MeshInstance3D.new()
	if baking: jobs.append([key, solid, style])
	else:
		if not cache.has(key): cache[key] = dress(load("res://assets/%s.res" % key))
		mi.mesh = cache[key]
	for p in parts:
		if p[0] != "eye": continue
		var e := MeshInstance3D.new()
		e.mesh = eye_mesh
		e.material_override = eye_mat
		e.position = p[1] * Vector3(1, 1, 1.09)
		e.scale = p[2]
		e.rotation.y = signf(p[1].x) * 0.18
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.set_instance_shader_parameter("iris", p[3])
		e.set_instance_shader_parameter("lid", solid[0][3].darkened(0.12))
		e.set_instance_shader_parameter("side", signf(p[1].x))
		e.set_instance_shader_parameter("seed", fmod(absf(hash(key)) * 0.000137, 1.0))
		mi.add_child(e)
	return mi

static func sculpt_arrays(parts: Array, style: String) -> Array:
	var st: Array = STYLES[style]
	var s := Sculpt.new()
	s.add(parts)
	s.melt = st[4]
	if st[5] > 0:
		s.rough = FastNoiseLite.new()
		s.rough.frequency = 0.45
		s.rough.fractal_octaves = 2
		s.rough_amt = st[5]
	return s.mesh(st[0], st[1], st[2], st[3])

static func eyes(y: float, z: float, gap: float, s: float, iris := Color("6b3f1e")) -> Array:
	var out := []
	for sx in [-1, 1]: out.append(["eye", Vector3(sx * gap, y, z), Vector3(s, s * 1.12, s * 0.8), iris])
	return out

static func crown(y: float, s: float) -> Array:
	var gold := Color("ffc52e")
	var out := [["cyl", Vector3(0, y, 0), Vector3(s, s * 0.35, s), gold]]
	for i in 6:
		var a := i * TAU / 6
		out.append(["cone", Vector3(cos(a) * s * 0.42, y + s * 0.34, sin(a) * s * 0.42), Vector3(s * 0.28, s * 0.5, s * 0.28), gold])
		out.append(["ball", Vector3(cos(a) * s * 0.44, y + s * 0.6, sin(a) * s * 0.44), s * 0.13, Color("ff4a5e")])
	return out

# --- assembled models -----------------------------------------------------

class Build:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var t := PackedFloat32Array()
	var idx := PackedInt32Array()
	func vert(p: Vector3, nn: Vector3, uu: Vector2, tan: Vector3, bin: Vector3, col: Color, layer: float) -> int:
		v.append(p); n.append(nn); u.append(uu); c.append(col); u2.append(Vector2(layer, 0))
		t.append_array([tan.x, tan.y, tan.z, 1.0 if nn.cross(tan).dot(bin) > 0 else -1.0])
		return v.size() - 1
	func tri(a: int, b: int, d: int) -> void:
		var want := n[a] + n[b] + n[d]
		if (v[d] - v[a]).cross(v[b] - v[a]).dot(want) < 0: idx.append_array([a, d, b])
		else: idx.append_array([a, b, d])
	func arrays() -> Array:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_TEX_UV] = u
		arr[Mesh.ARRAY_TEX_UV2] = u2; arr[Mesh.ARRAY_TANGENT] = t; arr[Mesh.ARRAY_INDEX] = idx
		return arr

## parts: [shape, position, size, colour, rotation, layer name]. Shapes: box cyl taper cone pyr ball prism gem.
static func assemble(parts: Array, density := 0.5) -> Build:
	var b := Build.new()
	var ground := 1e3
	for p in parts: ground = minf(ground, p[1].y - (p[2].y if p[2] is Vector3 else p[2]) * 0.5)
	for p in parts:
		var size: Vector3 = p[2] if p[2] is Vector3 else Vector3.ONE * p[2]
		var rot: Vector3 = p[4] if p.size() > 4 and p[4] is Vector3 else Vector3.ZERO
		var layer: float = L[p[5]] if p.size() > 5 else L.skin
		var bas := Basis.from_euler(rot * PI / 180.0)
		var h := size * 0.5
		var off := Vector2(p[1].x * 0.37 + p[1].z * 0.21, p[1].y * 0.13)
		var put := func(q: Vector3, nn: Vector3, uv: Vector2, tan: Vector3, bin: Vector3) -> int:
			var w: Vector3 = bas * q + p[1]
			var ao := lerpf(0.55, 1.0, smoothstep(0.0, 0.9, w.y - ground))
			return b.vert(w, bas * nn, uv * density + off, bas * tan, bas * bin, Color(p[3].r, p[3].g, p[3].b, ao), layer)
		match p[0]:
			"box":
				var bev := minf(minf(h.x, minf(h.y, h.z)) * 0.35, 0.07)
				var id := {}
				for sx in [-1, 1]:
					for sy in [-1, 1]:
						for sz in [-1, 1]:
							var s := Vector3(sx, sy, sz)
							for ax in 3:
								var q := s * (h - Vector3.ONE * bev)
								q[ax] = s[ax] * h[ax]
								var nn := Vector3.ZERO
								nn[ax] = s[ax]
								var tn := Vector3(0, 0, 1) if ax == 0 else Vector3(1, 0, 0)
								var bn := Vector3(0, 0, 1) if ax == 1 else Vector3(0, -1, 0)
								id[[sx, sy, sz, ax]] = put.call(q, nn, Vector2(q.dot(tn), q.dot(bn)), tn, bn)
				for ax in 3:
					var a1 := (ax + 1) % 3
					var a2 := (ax + 2) % 3
					for s in [-1, 1]:
						var k := func(i: int, j: int, f: int) -> int:
							var o := [0, 0, 0]
							o[ax] = s; o[a1] = i; o[a2] = j
							return id[[o[0], o[1], o[2], f]]
						b.tri(k.call(-1, -1, ax), k.call(1, -1, ax), k.call(1, 1, ax))
						b.tri(k.call(-1, -1, ax), k.call(1, 1, ax), k.call(-1, 1, ax))
						for i in [-1, 1]:      # chamfer towards the next axis
							b.tri(k.call(i, -1, ax), k.call(i, 1, ax), k.call(i, 1, a1))
							b.tri(k.call(i, -1, ax), k.call(i, 1, a1), k.call(i, -1, a1))
				for sx in [-1, 1]:
					for sy in [-1, 1]:
						for sz in [-1, 1]: b.tri(id[[sx, sy, sz, 0]], id[[sx, sy, sz, 1]], id[[sx, sy, sz, 2]])
			"prism":      # triangular gable: width x, height y, depth z
				for s in [-1, 1]:
					var f := Vector3(0, 0, s)
					var ids := []
					for q in [Vector3(-h.x, -h.y, h.z * s), Vector3(h.x, -h.y, h.z * s), Vector3(0, h.y, h.z * s)]: ids.append(put.call(q, f, Vector2(q.x, -q.y), Vector3(1, 0, 0), Vector3(0, -1, 0)))
					b.tri(ids[0], ids[1], ids[2])
			"ball", "blob":
				var g := []
				var A := 14 if p[0] == "ball" else 8
				var R := 8 if p[0] == "ball" else 5
				for r in R + 1:
					for s in A + 1:
						var th := PI * r / R
						var ph := TAU * s / A
						var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
						g.append(put.call(d * h, (d / h).normalized(), Vector2(ph * h.x, th * h.y), Vector3(-sin(ph), 0, cos(ph)), Vector3(0, -1, 0)))
				var Q := A + 1
				for r in R:
					for s in A:
						b.tri(g[r * Q + s], g[r * Q + s + 1], g[(r + 1) * Q + s + 1])
						b.tri(g[r * Q + s], g[(r + 1) * Q + s + 1], g[(r + 1) * Q + s])
			_:
				var sides: int = {"pyr": 4, "gem": 5}.get(p[0], 14 if density > 0.4 else 8)
				var top: float = {"cyl": 1.0, "taper": 0.64}.get(p[0], 0.0)
				var hard: bool = p[0] in ["pyr", "gem"]
				var rings := [[-h.y, 1.0], [h.y, top]] if p[0] != "gem" else [[-h.y, 0.75], [h.y * 0.35, 1.0], [h.y, 0.0]]
				for k in rings.size() - 1:
					for s in sides:
						var ids := []
						for q in [[k, s], [k, s + 1], [k + 1, s + 1], [k + 1, s]]:
							var a: float = TAU * (q[1] + (0.5 if p[0] == "pyr" else 0.0)) / sides
							var na: float = TAU * (s + 0.5 + (0.5 if p[0] == "pyr" else 0.0)) / sides if hard else a
							var rr: float = rings[q[0]][1]
							var slope: float = (rings[k][1] - rings[k + 1][1]) * h.x / (rings[k + 1][0] - rings[k][0])
							var nn := Vector3(cos(na), slope, sin(na)).normalized()
							ids.append(put.call(Vector3(cos(a) * h.x * rr, rings[q[0]][0], sin(a) * h.z * rr), nn, Vector2(TAU * q[1] / sides * h.x, -rings[q[0]][0]), Vector3(-sin(na), 0, cos(na)), Vector3(0, -1, 0)))
						b.tri(ids[0], ids[1], ids[2])
						b.tri(ids[0], ids[2], ids[3])
				for cap in [rings[0], rings[-1]]:
					if cap[1] <= 0: continue
					var up := Vector3(0, signf(cap[0]), 0)
					var mid: int = put.call(Vector3(0, cap[0], 0), up, Vector2.ZERO, Vector3(1, 0, 0), Vector3(0, 0, 1))
					var rim := []
					for s in sides + 1:
						var a := TAU * s / sides
						var q := Vector3(cos(a) * h.x * cap[1], cap[0], sin(a) * h.z * cap[1])
						rim.append(put.call(q, up, Vector2(q.x, q.z), Vector3(1, 0, 0), Vector3(0, 0, 1)))
					for s in sides: b.tri(mid, rim[s], rim[s + 1])
	return b

static func build(parts: Array, density := 0.5) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, assemble(parts, density).arrays())
	return dress(m)

static func made(parts: Array, key := "", density := 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if key == "": mi.mesh = build(parts, density)
	else:
		if not cache.has(key): cache[key] = build(parts, density)
		mi.mesh = cache[key]
	return mi

# --- trees ----------------------------------------------------------------

## Leaf cards scattered over blobs [centre, radii]; normals fan out from the crown so it shades as one soft volume.
static func canopy(blobs: Array, count: int, size: float, col: Color, half: int, sway: float, rng: RandomNumberGenerator) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var lo := 1e3
	var hi := -1e3
	var mid := Vector3.ZERO
	for b in blobs:
		lo = minf(lo, b[0].y - b[1].y)
		hi = maxf(hi, b[0].y + b[1].y)
		mid += b[0] / blobs.size()
	for b in blobs:
		for i in count:
			var y := 1.0 - 2.0 * (i + 0.5) / count
			var a := i * 2.39996 + rng.randf() * 0.5
			var d := Vector3(sqrt(1 - y * y) * cos(a), y, sqrt(1 - y * y) * sin(a))
			var p: Vector3 = b[0] + d * b[1] * rng.randf_range(0.82, 1.04)
			var buried := false
			for o in blobs: if o != b and ((p - o[0]) / o[1]).length() < 0.72: buried = true
			if buried: continue
			var nn: Vector3 = (d * 0.6 + (p - mid).normalized() * 0.6 + Vector3(0, 0.25, 0)).normalized()
			var face := (d + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.6), rng.randf_range(-0.5, 0.5))).normalized()
			var t := face.cross(Vector3.UP if absf(face.y) < 0.95 else Vector3.RIGHT).normalized().rotated(face, rng.randf() * TAU)
			var bi := face.cross(t)
			var s := size * rng.randf_range(0.75, 1.25)
			var k := clampf((p.y - lo) / (hi - lo), 0, 1)
			var tint := col.lerp(Color(col.r * 0.55, col.g * 0.62, col.b * 0.85), 1.0 - k).lerp(Color(minf(1, col.r * 1.35 + 0.08), minf(1, col.g * 1.12 + 0.03), col.b * 0.8), k * k * 0.6).darkened(rng.randf() * 0.12)
			tint.a = lerpf(0.5, 1.0, k)
			for q in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
				v.append(p + (t * q[0] + bi * q[1]) * s * 0.5)
				n.append(nn)
				c.append(tint)
				u.append(Vector2((q[0] * 0.5 + 0.5) * 0.5 + half * 0.5, q[1] * 0.5 + 0.5))
				u2.append(Vector2(sway * (0.4 + k), 0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_TEX_UV] = u; arr[Mesh.ARRAY_TEX_UV2] = u2
	return arr

static func tree(kind: String, vr: int) -> ArrayMesh:
	var key := "%s_%d" % [kind, vr]
	if cache.has(key): return cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var trunk := []
	var blobs := []
	var arr: Array
	var bark := Color("8a5f45")
	if kind == "tree":
		var lean := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
		trunk = [["taper", Vector3(0, 0.7, 0), Vector3(0.62, 1.7, 0.62), bark, Vector3(lean.z * 14, 0, -lean.x * 14), "trunk"], ["taper", lean * 0.6 + Vector3(0, 1.9, 0), Vector3(0.42, 1.5, 0.42), bark, Vector3(lean.z * 22, 0, -lean.x * 22), "trunk"]]
		for i in 5: trunk.append(["cone", Vector3(cos(i * TAU / 5) * 0.32, 0.12, sin(i * TAU / 5) * 0.32), Vector3(0.3, 0.75, 0.3), bark.darkened(0.1), Vector3(sin(i * TAU / 5) * 58, 0, -cos(i * TAU / 5) * 58), "trunk"])
		blobs = [[lean + Vector3(0, 3.0, 0), Vector3(1.55, 1.15, 1.5)]]
		for i in 4:
			var a := i * TAU / 4 + rng.randf()
			blobs.append([lean + Vector3(cos(a) * 1.05, 2.75 + rng.randf() * 1.3, sin(a) * 1.05), Vector3.ONE * rng.randf_range(0.8, 1.05) * Vector3(1, 0.85, 1)])
		var g: Color = [Color("6fae35"), Color("93b52f"), Color("4f9e48")][vr % 3]
		arr = canopy(blobs, 44, 1.2, g, 0, 1.0, rng)
		for b in blobs: trunk.append(["blob", b[0], b[1] * 1.6, g.darkened(0.45), Vector3.ZERO, "core"])
	else:
		trunk = [["taper", Vector3(0, 1.6, 0), Vector3(0.95, 3.6, 0.95), Color("6d4a3c"), Vector3.ZERO, "trunk"]]
		for i in 6: trunk.append(["cone", Vector3(cos(i * TAU / 6) * 0.45, 0.15, sin(i * TAU / 6) * 0.45), Vector3(0.36, 1.0, 0.36), Color("5d3e34"), Vector3(sin(i * TAU / 6) * 60, 0, -cos(i * TAU / 6) * 60), "trunk"])
		var g2: Color = [Color("2f7d58"), Color("3b8a4c"), Color("28706a")][vr % 3]
		for i in 6:
			var r := 2.15 - i * 0.33
			blobs.append([Vector3(rng.randf_range(-0.1, 0.1), 2.1 + i * 0.92, rng.randf_range(-0.1, 0.1)), Vector3(r, 0.62, r)])
			trunk.append(["cone", Vector3(0, 2.2 + i * 0.92, 0), Vector3(r * 1.55, 1.25, r * 1.55), g2.darkened(0.45), Vector3.ZERO, "core"])
		arr = canopy(blobs, 34, 1.3, g2, 1, 0.7, rng)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, assemble(trunk, 0.4).arrays())
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_name(1, "leaf")
	cache[key] = dress(m)
	return m

static func tuft(blades: int, tall: float, wide: float, seed_: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	for i in blades:
		var a := rng.randf() * TAU
		var o := Vector3(cos(a), 0, sin(a)) * sqrt(rng.randf()) * 0.34
		var f := Vector3(cos(a * 3), 0, sin(a * 3))
		var s := f.cross(Vector3.UP) * wide * rng.randf_range(0.7, 1.2)
		var h := tall * rng.randf_range(0.55, 1.1)
		var m := o + f * h * 0.12 + Vector3(0, h * 0.55, 0)
		var tip := o + f * h * 0.38 + Vector3(0, h, 0)
		for q in [[o - s, 0], [o + s, 0], [m + s * 0.75, 0.55], [o - s, 0], [m + s * 0.75, 0.55], [m - s * 0.75, 0.55], [m - s * 0.75, 0.55], [m + s * 0.75, 0.55], [tip, 1]]:
			v.append(q[0])
			u.append(Vector2(0, q[1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = u
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Root > "body" (squash-and-stretch pivot) > mesh and limbs. Everything faces +Z.
## Glowing alien markings: place (mirrored when off centre), size, colour.
const MARKS := {
	"Blobbo": [[Vector3(0.05, 1.62, 0), Vector3(0.2, 0.2, 0.2), Color("d8ff7a")], [Vector3(0.42, 0.62, 0.26), Vector3(0.12, 0.14, 0.1), Color("d8ff7a")]],
	"Shroomp": [[Vector3(0.4, 1.46, 0.28), Vector3(0.24, 0.14, 0.24), Color("7affd8")], [Vector3(0, 1.68, 0.08), Vector3(0.3, 0.12, 0.3), Color("7affd8")], [Vector3(0.6, 1.18, 0.1), Vector3(0.14, 0.18, 0.2), Color("7affd8")]],
	"Flapbat": [[Vector3(0, 0.98, 0.3), Vector3(0.12, 0.16, 0.1), Color("ff6ad8")], [Vector3(0.25, 1.5, 0), Vector3(0.1, 0.12, 0.1), Color("ff6ad8")]],
	"Quacko": [[Vector3(0, 2.0, 0.17), Vector3(0.16, 0.16, 0.16), Color("6fe0ff")], [Vector3(0.38, 0.66, -0.1), Vector3(0.08, 0.12, 0.4), Color("6fe0ff")]],
	"Axolol": [[Vector3(0.78, 0.56, 0.04), Vector3(0.12, 0.12, 0.12), Color("ffb0ff")], [Vector3(0.74, 0.86, 0.04), Vector3(0.12, 0.12, 0.12), Color("ffb0ff")], [Vector3(0, 0.98, 0.2), Vector3(0.14, 0.08, 0.2), Color("ffb0ff")]],
	"Rokko": [[Vector3(0, 0.74, 0.46), Vector3(0.24, 0.24, 0.12), Color("ffb13a")], [Vector3(0.42, 1.2, 0.34), Vector3(0.1, 0.22, 0.1), Color("ffb13a")]],
	"Cindercub": [[Vector3(0, 1.9, 0.18), Vector3(0.14, 0.24, 0.14), Color("ffd24a")], [Vector3(0.3, 0.7, 0.02), Vector3(0.1, 0.12, 0.34), Color("ffb13a")], [Vector3(0, 1.3, -0.98), Vector3(0.18, 0.26, 0.18), Color("ffd24a")]],
	"Boneboi": [[Vector3(0.17, 1.51, 0.44), Vector3(0.12, 0.13, 0.08), Color("ff3a3a")], [Vector3(0, 0.86, 0.1), Vector3(0.18, 0.18, 0.12), Color("ff3a3a")]],
	"Zappit": [[Vector3(0.33, 2.34, 0.09), Vector3(0.14, 0.18, 0.12), Color("5ab8ff")], [Vector3(0, 0.66, -0.68), Vector3(0.28, 0.32, 0.28), Color("5ab8ff")]],
	"Snowl": [[Vector3(0, 1.36, 0.3), Vector3(0.12, 0.18, 0.08), Color("9ae8ff")], [Vector3(0.28, 1.7, 0), Vector3(0.09, 0.1, 0.09), Color("9ae8ff")]],
	"Cactoad": [[Vector3(0, 1.42, -0.09), Vector3(0.22, 0.18, 0.22), Color("ffe14a")], [Vector3(0.46, 0.76, 0.26), Vector3(0.1, 0.1, 0.1), Color("ff7ac8")]],
	"Magmole": [[Vector3(0, 1.22, 0.06), Vector3(0.14, 0.14, 0.7), Color("ff7a1f")], [Vector3(0.3, 1.08, 0.04), Vector3(0.1, 0.12, 0.5), Color("ff7a1f")]],
	"Gloomp": [[Vector3(0, 0.72, 0.36), Vector3(0.2, 0.26, 0.14), Color("d8b0ff")], [Vector3(0, 1.66, 0), Vector3(0.12, 0.2, 0.12), Color("d8b0ff")]],
	"King Bonk": [[Vector3(0, 0.98, 0.52), Vector3(0.24, 0.26, 0.12), Color("ff4ad0")], [Vector3(0.62, 1.42, 0.12), Vector3(0.12, 0.14, 0.2), Color("ff4ad0")]],
}

static func critter(sp: String, crowned := false) -> Node3D:
	var c: Color = Data.SPECIES[sp].col
	var dk := c.darkened(0.3)
	var lt := c.lightened(0.45)
	var body := []
	var limbs := []   # [pivot, parts]
	var top := 1.1
	match sp:
		"Blobbo":
			body = [["ball", Vector3(0, 0.45, 0), Vector3(1.25, 1.0, 1.15), c], ["ball", Vector3(0, 0.2, 0), Vector3(1.4, 0.45, 1.3), dk],
				["cone", Vector3(0.05, 1.1, 0), Vector3(0.16, 0.4, 0.16), Color("3c8a2e")], ["ball", Vector3(0.2, 1.3, 0), Vector3(0.45, 0.12, 0.25), Color("9cf56b"), Vector3(0, 0, 20)],
				["box", Vector3(0, 0.34, 0.56), Vector3(0.3, 0.08, 0.1), Color("1a1423")]] + eyes(0.62, 0.42, 0.24, 0.36)
			top = 1.0
		"Shroomp":
			body = [["taper", Vector3(0, 0.4, 0), Vector3(0.85, 0.8, 0.8), Color("ffe9c9")], ["ball", Vector3(0, 0.95, 0), Vector3(1.6, 0.95, 1.6), c],
				["ball", Vector3(0.45, 1.22, 0.3), Vector3(0.36, 0.2, 0.36), Color.WHITE], ["ball", Vector3(-0.4, 1.25, 0.35), Vector3(0.3, 0.2, 0.3), Color.WHITE],
				["ball", Vector3(0.05, 1.38, -0.2), Vector3(0.42, 0.2, 0.42), Color.WHITE], ["box", Vector3(0, 0.3, 0.38), Vector3(0.24, 0.1, 0.1), Color("5a2030")]] + eyes(0.52, 0.32, 0.18, 0.28)
			limbs = [[Vector3(-0.25, 0.15, 0), [["ball", Vector3(0, -0.05, 0.06), Vector3(0.32, 0.22, 0.42), dk]]], [Vector3(0.25, 0.15, 0), [["ball", Vector3(0, -0.05, 0.06), Vector3(0.32, 0.22, 0.42), dk]]]]
			top = 1.4
		"Flapbat":
			body = [["ball", Vector3(0, 0.5, 0), Vector3(0.95, 0.9, 0.85), c], ["cone", Vector3(-0.28, 1.05, 0), Vector3(0.3, 0.5, 0.2), dk, Vector3(0, 0, 14)], ["cone", Vector3(0.28, 1.05, 0), Vector3(0.3, 0.5, 0.2), dk, Vector3(0, 0, -14)],
				["cone", Vector3(-0.1, 0.24, 0.4), Vector3(0.09, 0.16, 0.09), Color.WHITE, Vector3(180, 0, 0)], ["cone", Vector3(0.1, 0.24, 0.4), Vector3(0.09, 0.16, 0.09), Color.WHITE, Vector3(180, 0, 0)]] + eyes(0.6, 0.34, 0.2, 0.34)
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.4, 0.6, 0), [["box", Vector3(s * 0.45, 0, 0), Vector3(0.9, 0.06, 0.55), dk], ["box", Vector3(s * 0.95, 0, -0.05), Vector3(0.4, 0.05, 0.3), c]]])
			top = 1.0
		"Quacko":
			var o := Color("ff8a1f")
			body = [["ball", Vector3(0, 0.5, -0.1), Vector3(0.95, 0.8, 1.2), c], ["ball", Vector3(0, 1.1, 0.25), Vector3(0.75, 0.75, 0.75), c], ["cone", Vector3(0, 0.75, -0.75), Vector3(0.35, 0.4, 0.2), dk, Vector3(-50, 0, 0)],
				["box", Vector3(0, 1.0, 0.72), Vector3(0.42, 0.1, 0.4), o], ["box", Vector3(0, 0.92, 0.66), Vector3(0.34, 0.07, 0.3), o.darkened(0.25)], ["cone", Vector3(0, 1.55, 0.2), Vector3(0.14, 0.3, 0.14), c]] + eyes(1.22, 0.5, 0.2, 0.28)
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.22, 0.2, 0), [["box", Vector3(0, -0.15, 0.1), Vector3(0.26, 0.08, 0.4), o]]])
			top = 1.4
		"Axolol":
			body = [["ball", Vector3(0, 0.45, 0.15), Vector3(1.15, 0.8, 0.95), c], ["ball", Vector3(0, 0.35, -0.45), Vector3(0.7, 0.5, 1.1), lt], ["box", Vector3(0, 0.45, -1.0), Vector3(0.08, 0.45, 0.6), c],
				["box", Vector3(0, 0.28, 0.6), Vector3(0.4, 0.06, 0.08), Color("a03060")]] + eyes(0.6, 0.48, 0.34, 0.26)
			for s in [-1, 1]:
				for k in 3:
					body.append(["cone", Vector3(s * 0.68, 0.5 + k * 0.2, 0.05), Vector3(0.18, 0.55, 0.12), Color("ff3f8e"), Vector3(0, 0, s * (-100 + k * 25))])
				limbs.append([Vector3(s * 0.4, 0.2, 0), [["ball", Vector3(0, -0.08, 0.05), Vector3(0.28, 0.24, 0.36), dk]]])
			top = 1.1
		"Rokko":
			body = [["ball", Vector3(0, 0.8, 0), Vector3(1.4, 1.1, 1.1), c], ["box", Vector3(0.1, 1.25, -0.1), Vector3(0.8, 0.5, 0.7), dk, Vector3(10, 20, 8)], ["ball", Vector3(-0.3, 1.45, 0), Vector3(0.6, 0.25, 0.5), Color("6fb04a")],
				["box", Vector3(0, 1.08, 0.5), Vector3(0.85, 0.12, 0.2), dk, Vector3(0, 0, 4)]] + eyes(0.9, 0.46, 0.24, 0.26)
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.35, 0.35, 0), [["box", Vector3(0, -0.15, 0), Vector3(0.36, 0.4, 0.42), dk]]])
				limbs.append([Vector3(s * 0.75, 0.95, 0), [["box", Vector3(s * 0.12, -0.45, 0.05), Vector3(0.45, 0.65, 0.5), c.darkened(0.12), Vector3(0, 10, s * 8)]]])
			top = 1.6
		"Cindercub":
			var y := Color("ffd23e")
			body = [["ball", Vector3(0, 0.5, -0.15), Vector3(0.8, 0.7, 1.05), c], ["ball", Vector3(0, 0.95, 0.3), Vector3(0.95, 0.8, 0.8), c], ["ball", Vector3(0, 0.8, 0.66), Vector3(0.42, 0.32, 0.35), Color("fff0d8")],
				["ball", Vector3(0, 0.88, 0.82), Vector3(0.16, 0.12, 0.12), Color("1a1423")], ["cone", Vector3(0, 0.8, -0.8), Vector3(0.45, 0.9, 0.45), y, Vector3(-35, 0, 0)], ["cone", Vector3(0, 0.72, -0.72), Vector3(0.6, 0.7, 0.55), Color("ff3b1f"), Vector3(-35, 0, 0)],
				["cone", Vector3(-0.34, 1.4, 0.2), Vector3(0.32, 0.42, 0.2), dk], ["cone", Vector3(0.34, 1.4, 0.2), Vector3(0.32, 0.42, 0.2), dk], ["cone", Vector3(0, 1.5, 0.2), Vector3(0.3, 0.55, 0.3), y]] + eyes(1.05, 0.58, 0.22, 0.26)
			for q in [Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1)]:
				limbs.append([Vector3(q.x * 0.26, 0.3, q.y * 0.3 - 0.1), [["box", Vector3(0, -0.15, 0), Vector3(0.22, 0.32, 0.26), dk]]])
			top = 1.4
		"Boneboi":
			var k := Color("1a1423")
			body = [["ball", Vector3(0, 1.3, 0.05), Vector3(0.9, 0.85, 0.85), c], ["box", Vector3(0, 0.95, 0.15), Vector3(0.5, 0.22, 0.5), c], ["ball", Vector3(-0.2, 1.3, 0.4), Vector3(0.28, 0.32, 0.2), k], ["ball", Vector3(0.2, 1.3, 0.4), Vector3(0.28, 0.32, 0.2), k],
				["ball", Vector3(-0.18, 1.3, 0.5), Vector3(0.1, 0.12, 0.08), Color("ff4040")], ["ball", Vector3(0.18, 1.3, 0.5), Vector3(0.1, 0.12, 0.08), Color("ff4040")], ["box", Vector3(0, 0.6, 0), Vector3(0.12, 0.6, 0.12), c],
				["box", Vector3(0, 0.75, 0), Vector3(0.6, 0.09, 0.3), c], ["box", Vector3(0, 0.58, 0), Vector3(0.5, 0.09, 0.28), c], ["box", Vector3(0, 0.36, 0), Vector3(0.42, 0.12, 0.26), c]]
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.16, 0.34, 0), [["box", Vector3(0, -0.17, 0), Vector3(0.12, 0.34, 0.12), c]]])
				limbs.append([Vector3(s * 0.34, 0.78, 0), [["box", Vector3(0, -0.22, 0), Vector3(0.11, 0.48, 0.11), c]]])
			top = 1.65
		"Zappit":
			body = [["ball", Vector3(0, 0.45, -0.1), Vector3(0.8, 0.75, 0.9), c], ["ball", Vector3(0, 0.95, 0.2), Vector3(0.8, 0.7, 0.7), c], ["ball", Vector3(0, 0.55, -0.62), Vector3(0.35, 0.35, 0.35), Color.WHITE], ["ball", Vector3(0, 0.82, 0.52), Vector3(0.14, 0.1, 0.1), Color("ff7ab8")]] + eyes(1.0, 0.46, 0.2, 0.26)
			for s in [-1, 1]:
				body += [["box", Vector3(s * 0.2, 1.45, 0.1), Vector3(0.16, 0.5, 0.1), c, Vector3(0, 0, s * -14)], ["box", Vector3(s * 0.34, 1.85, 0.1), Vector3(0.18, 0.45, 0.1), Color("3a8bff"), Vector3(0, 0, s * 22)], ["ball", Vector3(s * 0.32, 0.8, 0.42), Vector3(0.18, 0.14, 0.1), Color("ff9a4a")]]
				limbs.append([Vector3(s * 0.24, 0.25, 0), [["ball", Vector3(0, -0.12, 0.12), Vector3(0.24, 0.22, 0.5), dk]]])
			top = 1.5
		"Snowl":
			body = [["ball", Vector3(0, 0.65, 0), Vector3(1.05, 1.2, 0.95), c], ["ball", Vector3(0, 0.55, 0.22), Vector3(0.75, 0.8, 0.65), Color.WHITE], ["cone", Vector3(0, 0.8, 0.56), Vector3(0.2, 0.3, 0.2), Color("ffa53d"), Vector3(110, 0, 0)], ["cone", Vector3(-0.32, 1.28, 0), Vector3(0.25, 0.4, 0.2), Color("8fc8f0"), Vector3(0, 0, 18)], ["cone", Vector3(0.32, 1.28, 0), Vector3(0.25, 0.4, 0.2), Color("8fc8f0"), Vector3(0, 0, -18)]] + eyes(0.95, 0.4, 0.22, 0.36)
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.48, 0.8, 0), [["box", Vector3(s * 0.35, -0.05, 0), Vector3(0.75, 0.08, 0.6), Color("8fc8f0")]]])
			top = 1.3
		"Cactoad":
			body = [["ball", Vector3(0, 0.5, 0), Vector3(1.35, 0.95, 1.15), c], ["ball", Vector3(0, 0.35, 0.2), Vector3(1.0, 0.6, 0.95), Color("c8f0a0")], ["box", Vector3(0, 0.46, 0.6), Vector3(0.75, 0.06, 0.1), Color("1f5a38")], ["ball", Vector3(0, 1.08, -0.1), Vector3(0.45, 0.25, 0.45), Color("ff5fa8")], ["ball", Vector3(0, 1.18, -0.1), Vector3(0.2, 0.16, 0.2), Color("ffe14a")]] + eyes(0.92, 0.3, 0.36, 0.36)
			for k in 9:
				var a := k * TAU / 9
				body.append(["cone", Vector3(cos(a) * 0.66, 0.65, sin(a) * 0.56), Vector3(0.09, 0.28, 0.09), Color("fff4d0"), Vector3(sin(a) * 80, 0, -cos(a) * 80)])
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.52, 0.22, 0.1), [["ball", Vector3(0, -0.1, 0.1), Vector3(0.34, 0.24, 0.52), dk]]])
			top = 1.2
		"Magmole":
			var lava := Color("ff7a1f")
			body = [["ball", Vector3(0, 0.55, -0.1), Vector3(1.15, 1.0, 1.35), c], ["ball", Vector3(0, 0.5, 0.6), Vector3(0.6, 0.5, 0.6), c.lightened(0.15)], ["ball", Vector3(0, 0.55, 0.92), Vector3(0.26, 0.22, 0.22), Color("ff8a9a")], ["box", Vector3(0, 1.0, -0.2), Vector3(0.16, 0.16, 0.9), lava], ["box", Vector3(0.35, 0.9, -0.15), Vector3(0.12, 0.14, 0.6), lava, Vector3(0, 25, 0)], ["box", Vector3(-0.35, 0.9, -0.15), Vector3(0.12, 0.14, 0.6), lava, Vector3(0, -25, 0)]] + eyes(0.85, 0.52, 0.22, 0.2)
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.58, 0.3, 0.3), [["box", Vector3(s * 0.08, -0.12, 0.12), Vector3(0.36, 0.16, 0.5), lava]]])
			top = 1.1
		"Gloomp":
			body = [["ball", Vector3(0, 0.85, 0), Vector3(1.05, 1.1, 1.0), c], ["cyl", Vector3(0, 0.5, 0), Vector3(1.0, 0.6, 0.95), c], ["ball", Vector3(0, 0.62, 0.45), Vector3(0.28, 0.32, 0.16), Color("2a1838")]] + eyes(1.0, 0.4, 0.22, 0.32)
			for k in 6: body.append(["cone", Vector3(cos(k * TAU / 6) * 0.34, 0.1, sin(k * TAU / 6) * 0.32), Vector3(0.36, 0.45, 0.36), c.darkened(0.12), Vector3(180, 0, 0)])
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.5, 0.75, 0.1), [["ball", Vector3(s * 0.14, 0, 0.1), Vector3(0.34, 0.24, 0.24), c]]])
			top = 1.4
		"King Bonk":
			var skin := Color("c9a3ff")
			body = [["ball", Vector3(0, 0.8, 0), Vector3(1.35, 1.15, 1.0), c], ["ball", Vector3(0, 0.72, 0.22), Vector3(0.9, 0.8, 0.75), skin], ["ball", Vector3(0, 1.4, 0.22), Vector3(0.85, 0.75, 0.75), c], ["ball", Vector3(0, 1.25, 0.48), Vector3(0.6, 0.42, 0.4), skin],
				["box", Vector3(0, 1.17, 0.66), Vector3(0.36, 0.1, 0.08), Color("2a1030")], ["box", Vector3(-0.1, 1.2, 0.69), Vector3(0.07, 0.08, 0.05), Color.WHITE], ["box", Vector3(0.12, 1.2, 0.69), Vector3(0.07, 0.08, 0.05), Color.WHITE],
				["box", Vector3(-0.19, 1.66, 0.52), Vector3(0.3, 0.08, 0.14), dk, Vector3(0, 0, -22)], ["box", Vector3(0.19, 1.66, 0.52), Vector3(0.3, 0.08, 0.14), dk, Vector3(0, 0, 22)], ["box", Vector3(0, 0.75, -0.5), Vector3(1.1, 1.2, 0.08), Color("d8203a"), Vector3(12, 0, 0)]] + eyes(1.5, 0.5, 0.18, 0.22)
			for s in [-1, 1]:
				limbs.append([Vector3(s * 0.35, 0.35, 0), [["box", Vector3(0, -0.17, 0.05), Vector3(0.38, 0.36, 0.5), dk]]])
				limbs.append([Vector3(s * 0.7, 1.1, 0), [["taper", Vector3(s * 0.12, -0.35, 0.1), Vector3(0.42, 0.8, 0.42), c, Vector3(180, 0, 0)], ["ball", Vector3(s * 0.14, -0.78, 0.14), Vector3(0.5, 0.45, 0.5), skin]]])
			top = 1.75
	if crowned or sp == "King Bonk":
		body += crown(top + 0.08, 0.62)
	# leaner than they were drawn: narrower and taller, eyes kept round
	var slim := Vector3(0.86, 1.16, 0.88)
	for q in [body] + limbs.map(func(l): return l[1]):
		for part in q:
			part[1] *= slim
			var sz: Vector3 = part[2] if part[2] is Vector3 else Vector3.ONE * part[2]
			part[2] = sz * (Vector3.ONE * 0.9 if part[0] == "eye" else (slim if part.size() < 5 else Vector3(0.92, 1.0, 0.92)))
	for l in limbs: l[0] *= slim
	var root := Node3D.new()
	var piv := Node3D.new()
	piv.name = "body"
	root.add_child(piv)
	var shell := node(body, sp + ("_crown" if crowned else ""))
	piv.add_child(shell)
	if not baking and MARKS.has(sp):
		var marks := []
		for m in MARKS[sp]:
			for x in ([1, -1] if m[0].x != 0 else [1]): marks.append(["ball", m[0] * Vector3(x, 1, 1), m[1], m[2], Vector3.ZERO, "glow"])
		shell.add_child(made(marks, "marks_" + sp))
	for i in limbs.size():
		var l := node(limbs[i][1], sp + "_l%d" % i)
		l.position = limbs[i][0]
		l.name = "limb%d" % i
		piv.add_child(l)
	return root


## The bounty hunter, as loose pieces that Player poses. Limb pieces hang down -Y from their joint.
static func hero() -> Dictionary:
	var plate := Color("4f8f8b")
	var edge := Color("7fb8ae")
	var rust := Color("e0592a")
	var suit := Color("5c5348")
	var hide := Color("5a3a28")
	var steel := Color("aab4c4")
	var dark := Color("191722")
	var o := {}
	o.head = node([["ball", Vector3(0, 0.245, -0.01), Vector3(0.43, 0.45, 0.47), plate], ["taper", Vector3(0, 0.12, 0.015), Vector3(0.38, 0.24, 0.42), plate], ["ball", Vector3(0, 0.285, -0.01), Vector3(0.07, 0.41, 0.49), rust], ["box", Vector3(0, 0.235, 0.17), Vector3(0.34, 0.085, 0.13), dark], ["box", Vector3(0, 0.3, 0.19), Vector3(0.37, 0.035, 0.11), edge, Vector3(-12, 0, 0)],
		["box", Vector3(0, 0.1, 0.175), Vector3(0.23, 0.14, 0.11), plate.darkened(0.2), Vector3(14, 0, 0)], ["box", Vector3(0, 0.125, 0.235), Vector3(0.15, 0.016, 0.02), dark], ["box", Vector3(0, 0.09, 0.228), Vector3(0.12, 0.016, 0.02), dark],
		["cyl", Vector3(0.215, 0.215, 0), Vector3(0.13, 0.06, 0.13), steel, Vector3(0, 0, 90)], ["cyl", Vector3(-0.215, 0.215, 0), Vector3(0.13, 0.06, 0.13), steel, Vector3(0, 0, 90)], ["cyl", Vector3(0.24, 0.38, -0.02), Vector3(0.022, 0.32, 0.022), steel], ["ball", Vector3(0.24, 0.55, -0.02), Vector3(0.05, 0.05, 0.05), rust]], "hero_head", "lean")
	if not baking: o.head.add_child(made([["box", Vector3(0, 0.235, 0.238), Vector3(0.27, 0.024, 0.016), Color("ffb13a"), Vector3.ZERO, "glow"]], "hero_visor"))
	var torso := [["cyl", Vector3(0, 0.07, 0), Vector3(0.33, 0.3, 0.25), suit], ["ball", Vector3(0, 0.33, -0.01), Vector3(0.56, 0.44, 0.35), suit], ["cyl", Vector3(0, 0.55, 0), Vector3(0.16, 0.16, 0.16), dark], ["cyl", Vector3(0, 0.515, 0), Vector3(0.3, 0.08, 0.27), rust], ["ball", Vector3(0.04, 0.46, 0.13), Vector3(0.2, 0.12, 0.1), rust],
		["box", Vector3(0, 0.15, 0.135), Vector3(0.18, 0.12, 0.04), plate.darkened(0.15)], ["cyl", Vector3(0, -0.03, 0), Vector3(0.38, 0.08, 0.3), hide], ["box", Vector3(0, -0.03, 0.155), Vector3(0.09, 0.075, 0.03), steel], ["box", Vector3(-0.13, -0.04, 0.14), Vector3(0.08, 0.1, 0.06), hide.lightened(0.15)], ["box", Vector3(0.13, -0.04, 0.14), Vector3(0.08, 0.1, 0.06), hide.lightened(0.15)],
		["ball", Vector3(-0.29, 0.44, 0), Vector3(0.24, 0.2, 0.27), rust], ["ball", Vector3(0.29, 0.44, 0), Vector3(0.24, 0.2, 0.27), plate], ["box", Vector3(0, 0.3, -0.21), Vector3(0.14, 0.18, 0.1), plate]]
	for x in [-1.0, 1.0]: torso += [["box", Vector3(x * 0.115, 0.36, 0.145), Vector3(0.2, 0.19, 0.06), plate, Vector3(-10, x * 16, 0)], ["cyl", Vector3(x * 0.105, 0.29, -0.25), Vector3(0.17, 0.34, 0.17), steel], ["ball", Vector3(x * 0.105, 0.47, -0.25), Vector3(0.17, 0.2, 0.17), rust], ["cyl", Vector3(x * 0.105, 0.2, -0.25), Vector3(0.18, 0.04, 0.18), plate], ["taper", Vector3(x * 0.105, 0.08, -0.25), Vector3(0.15, 0.1, 0.15), dark]]
	o.chest = node(torso, "hero_chest", "lean")
	o.hips = node([["ball", Vector3(0, 0, 0), Vector3(0.37, 0.25, 0.3), suit], ["box", Vector3(0, -0.07, 0.13), Vector3(0.14, 0.17, 0.05), plate], ["box", Vector3(-0.1, -0.11, -0.12), Vector3(0.17, 0.26, 0.04), rust.darkened(0.25), Vector3(6, 14, 0)], ["box", Vector3(0.1, -0.11, -0.12), Vector3(0.17, 0.26, 0.04), rust.darkened(0.25), Vector3(6, -14, 0)]], "hero_hips", "lean")
	for s in ["L", "R"]:
		o["arm" + s] = node([["cyl", Vector3(0, -0.17, 0), Vector3(0.14, 0.38, 0.15), suit]], "hero_arm", "lean")
		o["hand" + s] = node([["cyl", Vector3(0, -0.1, 0), Vector3(0.125, 0.26, 0.13), suit], ["cyl", Vector3(0, -0.17, 0), Vector3(0.18, 0.2, 0.18), plate], ["cyl", Vector3(0, -0.08, 0), Vector3(0.19, 0.03, 0.19), edge], ["ball", Vector3(0, -0.35, 0.01), Vector3(0.16, 0.18, 0.18), hide], ["ball", Vector3(0, -0.32, 0.08), Vector3(0.07, 0.12, 0.07), hide]], "hero_hand", "lean")
		o["leg" + s] = node([["cyl", Vector3(0, -0.2, 0), Vector3(0.2, 0.46, 0.21), suit], ["box", Vector3(0, -0.2, 0.095), Vector3(0.14, 0.24, 0.04), plate]], "hero_leg", "lean")
		o["shin" + s] = node([["cyl", Vector3(0, -0.2, 0), Vector3(0.155, 0.42, 0.165), suit], ["box", Vector3(0, -0.21, 0.08), Vector3(0.13, 0.26, 0.04), plate], ["ball", Vector3(0, -0.01, 0.075), Vector3(0.13, 0.12, 0.09), rust], ["cyl", Vector3(0, -0.36, 0), Vector3(0.19, 0.1, 0.2), hide]], "hero_shin", "lean")
		o["foot" + s] = node([["ball", Vector3(0, -0.01, 0.0), Vector3(0.18, 0.2, 0.21), hide], ["ball", Vector3(0, -0.04, 0.1), Vector3(0.18, 0.14, 0.32), hide], ["ball", Vector3(0, -0.085, 0.08), Vector3(0.195, 0.07, 0.36), dark]], "hero_foot", "lean")
	return o

## A flickering pixel flame on a camera-facing card.
static func flame(size: float, tint := Color("ff8a2a")) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size * 1.5)
	q.center_offset = Vector3(0, size * 0.62, 0)
	mi.mesh = q
	if not cache.has("flame"): cache["flame"] = shader("flame")
	mi.material_override = cache["flame"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("tint", tint)
	return mi

## Held in the right hand, extends along +Z.
## Energy bonkers: a metal grip, and a blade or hammerhead of light.
const BEAM := [Color("9dff6a"), Color("4db8ff"), Color("ff7a3a"), Color("b48aff"), Color("ffc93a")]
static func weapon(tier: int) -> MeshInstance3D:
	var c: Color = BEAM[tier]
	var hot := c.darkened(0.12)
	var steel := Color("aab4c4")
	var dark := Color("2a2833")
	var up := Vector3(90, 0, 0)
	var p := [["cyl", Vector3(0, 0, 0.02), Vector3(0.1, 0.44, 0.1), dark, up, "metal"], ["cyl", Vector3(0, 0, -0.2), Vector3(0.13, 0.07, 0.13), steel, up, "metal"], ["cyl", Vector3(0, 0, 0.06), Vector3(0.12, 0.03, 0.12), steel, up, "metal"], ["cyl", Vector3(0, 0, 0.14), Vector3(0.12, 0.03, 0.12), steel, up, "metal"], ["cyl", Vector3(0, 0, 0.25), Vector3(0.15, 0.1, 0.15), steel, up, "metal"], ["box", Vector3(0, 0.075, 0.1), Vector3(0.04, 0.03, 0.07), Color("ff4b3e"), Vector3.ZERO, "glow"]]
	match tier:
		0: p += [["cyl", Vector3(0, 0, 0.72), Vector3(0.055, 0.86, 0.055), hot, up, "glow"], ["cyl", Vector3(0, 0, 0.55), Vector3(0.09, 0.04, 0.09), steel, up, "metal"]]
		1: p += [["cyl", Vector3(0, 0, 0.85), Vector3(0.095, 1.12, 0.095), hot, up, "glow"], ["ball", Vector3(0, 0, 1.41), 0.095, hot, Vector3.ZERO, "glow"]]
		_:
			var w: float = [0.34, 0.42, 0.54][tier - 2]
			p += [["cyl", Vector3(0, 0, 0.7), Vector3(0.075, 0.95, 0.075), steel, up, "metal"], ["box", Vector3(0, 0, 1.22), Vector3(w * 0.7, w * 1.5, w * 0.7), hot, Vector3.ZERO, "glow"], ["box", Vector3(0, 0, 1.22), Vector3(w * 0.84, w * 0.26, w * 0.84), dark, Vector3.ZERO, "metal"]]
			for q in [-1, 1]:
				p += [["box", Vector3(0, q * w * 0.86, 1.22), Vector3(w * 0.96, w * 0.3, w * 0.96), steel, Vector3.ZERO, "metal"], ["box", Vector3(0, q * w * 1.04, 1.22), Vector3(w * 0.6, w * 0.08, w * 0.6), c, Vector3.ZERO, "glow"]]
				if tier > 2: p.append(["pyr", Vector3(q * w * 0.62, 0, 1.22), Vector3(w * 0.3, w * 0.7, w * 0.3), c, Vector3(0, 0, -90 * q), "glow"])
			if tier == 4: p.append(["pyr", Vector3(0, 0, 1.22 + w * 0.75), Vector3(w * 0.5, w * 0.8, w * 0.5), c, Vector3(90, 0, 0), "glow"])
	return made(p, "weapon%d" % tier, 0.9)

## Villagers: space travellers who stayed. Built to the hero's scale.
## The mining pick: a tool, not a weapon. +Z runs along the handle, the points are at +-Y.
static func pick() -> MeshInstance3D:
	var steel := Color("aab4c4")
	var up := Vector3(90, 0, 0)
	return made([["cyl", Vector3(0, 0, 0.27), Vector3(0.055, 0.92, 0.055), Color("8a5a34"), up], ["cyl", Vector3(0, 0, 0.02), Vector3(0.075, 0.2, 0.075), Color("3a2c3a"), up], ["cyl", Vector3(0, 0, 0.56), Vector3(0.08, 0.04, 0.08), Color("ffb23e"), up, "glow"],
		["box", Vector3(0, 0, 0.7), Vector3(0.13, 0.2, 0.16), Color("e0662e"), Vector3.ZERO, "metal"], ["cone", Vector3(0, 0.29, 0.67), Vector3(0.13, 0.46, 0.13), steel, Vector3(-10, 0, 0), "metal"], ["cone", Vector3(0, -0.29, 0.67), Vector3(0.13, 0.46, 0.13), steel, Vector3(190, 0, 0), "metal"]], "pick", 0.9)

## The sidearm. Each upgrade adds to it: a second coil, a scope, a flared golden muzzle.
static func pistol(tier: int) -> MeshInstance3D:
	var c: Color = Data.PISTOLS[tier].col
	var steel := Color("aab4c4") if tier < 3 else Color("ffc52e")
	var dark := Color("2a2833")
	var up := Vector3(90, 0, 0)
	var p := [["box", Vector3(0, -0.05, 0), Vector3(0.075, 0.24, 0.1), Color("5a3a28"), Vector3(-14, 0, 0)], ["box", Vector3(0, 0.1, 0.13), Vector3(0.095, 0.13, 0.4), dark, Vector3.ZERO, "metal"], ["cyl", Vector3(0, 0.12, 0.42), Vector3(0.07, 0.3, 0.07), steel, up, "metal"], ["cyl", Vector3(0, 0.12, 0.56), Vector3(0.11, 0.06, 0.11), dark, up, "metal"], ["cyl", Vector3(0, 0.12, 0.595), Vector3(0.06, 0.02, 0.06), c, up, "glow"],
		["cyl", Vector3(0, 0.21, 0.14), Vector3(0.06, 0.24, 0.06), steel, up, "metal"], ["box", Vector3(0.05, 0.1, 0.14), Vector3(0.012, 0.04, 0.24), c, Vector3.ZERO, "glow"], ["box", Vector3(-0.05, 0.1, 0.14), Vector3(0.012, 0.04, 0.24), c, Vector3.ZERO, "glow"]]
	if tier > 0: p.append(["cyl", Vector3(0, 0.21, 0.3), Vector3(0.085, 0.05, 0.085), c, up, "glow"])
	if tier > 1: p += [["cyl", Vector3(0, 0.29, 0.1), Vector3(0.05, 0.22, 0.05), dark, up, "metal"], ["cyl", Vector3(0, 0.29, 0.215), Vector3(0.04, 0.015, 0.04), c, up, "glow"]]
	if tier > 2: p.append(["taper", Vector3(0, 0.12, 0.6), Vector3(0.2, 0.12, 0.2), Color("ffc52e"), Vector3(-90, 0, 0), "metal"])
	return made(p, "pistol%d" % tier, 0.9)

static func person(robe: Color, hat: String) -> Node3D:
	var dk := robe.darkened(0.3)
	var hide := Color("5a3a28")
	var steel := Color("aab4c4")
	var dark := Color("191722")
	var p := []
	var lights := []
	match hat:
		"wizard":      # an old hermit in a cowl, with a staff
			var skin := Color("d99a72")
			var white := Color("efece4")
			p = [["taper", Vector3(0, 0.5, 0), Vector3(0.74, 1.02, 0.62), robe], ["ball", Vector3(0, 1.16, 0), Vector3(0.62, 0.62, 0.42), robe], ["cyl", Vector3(0, 0.86, 0), Vector3(0.5, 0.1, 0.42), hide], ["box", Vector3(0, 0.46, 0.27), Vector3(0.2, 0.8, 0.08), dk, Vector3(-7, 0, 0)],
				["ball", Vector3(0, 1.66, 0.03), Vector3(0.36, 0.42, 0.38), skin], ["ball", Vector3(0, 1.72, -0.07), Vector3(0.5, 0.52, 0.46), dk], ["ball", Vector3(0, 1.86, 0.1), Vector3(0.36, 0.2, 0.32), dk], ["ball", Vector3(-0.2, 1.64, 0.1), Vector3(0.12, 0.4, 0.26), dk], ["ball", Vector3(0.2, 1.64, 0.1), Vector3(0.12, 0.4, 0.26), dk],
				["ball", Vector3(0, 1.64, 0.235), Vector3(0.07, 0.09, 0.08), skin.darkened(0.1)], ["cone", Vector3(0, 1.36, 0.2), Vector3(0.28, 0.5, 0.16), white, Vector3(170, 0, 0)], ["ball", Vector3(0, 1.56, 0.2), Vector3(0.24, 0.07, 0.09), white], ["ball", Vector3(-0.08, 1.755, 0.2), Vector3(0.12, 0.035, 0.06), white, Vector3(0, 0, -10)], ["ball", Vector3(0.08, 1.755, 0.2), Vector3(0.12, 0.035, 0.06), white, Vector3(0, 0, 10)],
				["cyl", Vector3(-0.32, 1.1, 0.12), Vector3(0.19, 0.52, 0.2), robe, Vector3(-40, 0, -10)], ["cyl", Vector3(0.32, 1.1, 0.12), Vector3(0.19, 0.52, 0.2), robe, Vector3(-40, 0, 10)], ["ball", Vector3(-0.36, 0.93, 0.33), 0.13, skin], ["ball", Vector3(0.36, 0.93, 0.33), 0.13, skin], ["cyl", Vector3(0.38, 0.98, 0.36), Vector3(0.05, 1.96, 0.05), hide]] + eyes(1.695, 0.165, 0.075, 0.085, Color("4a8fc8"))
			lights = [["gem", Vector3(0.38, 2.08, 0.36), Vector3(0.13, 0.26, 0.13), Color("b48aff"), Vector3.ZERO, "glow"]]
		"smith":      # a big green mechanic with goggles pushed up
			var skin := Color("7fa35a")
			p = [["ball", Vector3(0, 1.18, 0), Vector3(0.86, 0.72, 0.58), robe], ["cyl", Vector3(0, 0.86, 0), Vector3(0.62, 0.36, 0.48), robe], ["box", Vector3(0, 0.88, 0.24), Vector3(0.46, 0.74, 0.07), hide], ["cyl", Vector3(0, 0.78, 0), Vector3(0.66, 0.09, 0.52), dark], ["cyl", Vector3(-0.17, 0.4, 0), Vector3(0.25, 0.68, 0.27), dk], ["cyl", Vector3(0.17, 0.4, 0), Vector3(0.25, 0.68, 0.27), dk], ["ball", Vector3(-0.18, 0.09, 0.06), Vector3(0.26, 0.2, 0.42), dark], ["ball", Vector3(0.18, 0.09, 0.06), Vector3(0.26, 0.2, 0.42), dark],
				["ball", Vector3(0, 1.7, 0.04), Vector3(0.46, 0.44, 0.44), skin], ["ball", Vector3(0, 1.57, 0.12), Vector3(0.46, 0.24, 0.36), skin], ["ball", Vector3(0, 1.64, 0.28), Vector3(0.13, 0.1, 0.1), skin.darkened(0.12)], ["cone", Vector3(-0.1, 1.6, 0.27), Vector3(0.05, 0.12, 0.05), Color("f3ecd8")], ["cone", Vector3(0.1, 1.6, 0.27), Vector3(0.05, 0.12, 0.05), Color("f3ecd8")], ["cone", Vector3(-0.3, 1.74, 0), Vector3(0.12, 0.26, 0.09), skin, Vector3(0, 0, 80)], ["cone", Vector3(0.3, 1.74, 0), Vector3(0.12, 0.26, 0.09), skin, Vector3(0, 0, -80)],
				["cyl", Vector3(0, 1.86, 0.03), Vector3(0.45, 0.07, 0.44), hide], ["cyl", Vector3(-0.1, 1.88, 0.22), Vector3(0.15, 0.08, 0.15), steel, Vector3(80, 0, 0)], ["cyl", Vector3(0.1, 1.88, 0.22), Vector3(0.15, 0.08, 0.15), steel, Vector3(80, 0, 0)],
				["cyl", Vector3(-0.47, 1.12, 0.08), Vector3(0.23, 0.56, 0.24), skin, Vector3(-22, 0, -10)], ["cyl", Vector3(0.47, 1.12, 0.08), Vector3(0.23, 0.56, 0.24), skin, Vector3(-22, 0, 10)], ["ball", Vector3(-0.52, 0.84, 0.22), 0.23, hide], ["ball", Vector3(0.52, 0.84, 0.22), 0.23, hide], ["cyl", Vector3(0.52, 0.86, 0.42), Vector3(0.07, 0.5, 0.07), steel, Vector3(80, 0, 0)]] + eyes(1.75, 0.2, 0.095, 0.1, Color("ffb13a"))
			lights = [["ball", Vector3(-0.1, 1.895, 0.262), Vector3(0.1, 0.1, 0.03), Color("6fe0ff"), Vector3.ZERO, "glow"], ["ball", Vector3(0.1, 1.895, 0.262), Vector3(0.1, 0.1, 0.03), Color("6fe0ff"), Vector3.ZERO, "glow"], ["ball", Vector3(0.52, 0.9, 0.68), Vector3(0.09, 0.09, 0.09), Color("ff8a3a"), Vector3.ZERO, "glow"]]
		_:      # a slim blue trader with a wide hat and feelers
			var skin := Color("5f9fd0")
			var straw := Color("e0b866")
			p = [["ball", Vector3(0, 1.16, 0), Vector3(0.48, 0.56, 0.34), robe], ["taper", Vector3(0, 0.72, 0), Vector3(0.6, 0.66, 0.5), robe], ["cyl", Vector3(0, 0.98, 0), Vector3(0.4, 0.08, 0.33), hide], ["cyl", Vector3(-0.1, 0.26, 0), Vector3(0.14, 0.5, 0.15), dark], ["cyl", Vector3(0.1, 0.26, 0), Vector3(0.14, 0.5, 0.15), dark], ["ball", Vector3(-0.1, 0.06, 0.05), Vector3(0.15, 0.13, 0.3), hide], ["ball", Vector3(0.1, 0.06, 0.05), Vector3(0.15, 0.13, 0.3), hide], ["box", Vector3(0.04, 1.12, 0.165), Vector3(0.06, 0.62, 0.05), hide, Vector3(0, 0, 36)], ["box", Vector3(-0.27, 0.8, 0.06), Vector3(0.12, 0.24, 0.24), hide],
				["cyl", Vector3(0, 1.46, 0), Vector3(0.12, 0.14, 0.12), skin], ["ball", Vector3(0, 1.67, 0.02), Vector3(0.36, 0.44, 0.36), skin], ["ball", Vector3(0, 1.57, 0.19), Vector3(0.1, 0.03, 0.05), Color("2a3f6a")], ["cyl", Vector3(0, 1.83, 0), Vector3(0.88, 0.045, 0.86), straw], ["ball", Vector3(0, 1.88, 0), Vector3(0.4, 0.26, 0.4), straw], ["cyl", Vector3(0, 1.86, 0), Vector3(0.41, 0.06, 0.41), Color("e0592a")],
				["cyl", Vector3(-0.15, 2.05, 0.08), Vector3(0.03, 0.34, 0.03), skin, Vector3(14, 0, 14)], ["cyl", Vector3(0.15, 2.05, 0.08), Vector3(0.03, 0.34, 0.03), skin, Vector3(14, 0, -14)], ["cyl", Vector3(-0.28, 1.14, 0.1), Vector3(0.13, 0.5, 0.13), robe, Vector3(-36, 0, -12)], ["cyl", Vector3(0.28, 1.14, 0.1), Vector3(0.13, 0.5, 0.13), robe, Vector3(-36, 0, 12)], ["ball", Vector3(-0.33, 0.95, 0.27), 0.12, skin], ["ball", Vector3(0.33, 0.95, 0.27), 0.12, skin]] + eyes(1.69, 0.165, 0.085, 0.12, Color("ffd24a"))
			lights = [["ball", Vector3(-0.19, 2.22, 0.12), 0.075, Color("ffd24a"), Vector3.ZERO, "glow"], ["ball", Vector3(0.19, 2.22, 0.12), 0.075, Color("ffd24a"), Vector3.ZERO, "glow"]]
	var n := node(p, "person_" + hat, "lean")
	if not baking: n.add_child(made(lights, "person_lights_" + hat))
	return n

static func rock(r: Vector3, col: Color, extra := []) -> Array:
	return [["ball", Vector3(0, r.y * 0.35, 0), r * 2.0, col], ["box", Vector3(r.x * 0.5, r.y * 0.25, r.z * 0.3), r * 1.15, col.lightened(0.05), Vector3(12, 35, 8)], ["box", Vector3(-r.x * 0.45, r.y * 0.3, -r.z * 0.3), r * 1.1, col.darkened(0.05), Vector3(-8, 70, 10)]] + extra

## Unit ring wall: UV.x runs round it, UV.y up from the ground.
static func hoop() -> ArrayMesh:
	if cache.has("hoop"): return cache.hoop
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	for i in 64:
		for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var a: float = (i + q[0]) * TAU / 64
			v.append(Vector3(cos(a), q[1], sin(a)))
			u.append(Vector2((i + q[0]) / 64.0, q[1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = u
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	cache.hoop = m
	return m

## Stem and five petals, shaded by the grass shader: green low down, instance colour up top.
static func flower() -> ArrayMesh:
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	for t in [[Vector3(-0.015, 0, 0), Vector3(0.015, 0, 0), Vector3(0, 0.52, 0)], [Vector3(0, 0.1, 0), Vector3(0.12, 0.26, 0.03), Vector3(0.02, 0.2, 0)]]:
		for q in t:
			v.append(q); u.append(Vector2(0, q.y)); c.append(Color(0.35, 0.75, 0.35))
	for i in 5:
		var a := i * TAU / 5
		var b := TAU / 12
		for q in [Vector3(0, 0.5, 0), Vector3(cos(a - b) * 0.14, 0.55, sin(a - b) * 0.14), Vector3(cos(a + b) * 0.14, 0.55, sin(a + b) * 0.14), Vector3(cos(a - b) * 0.14, 0.55, sin(a - b) * 0.14), Vector3(cos(a) * 0.2, 0.52, sin(a) * 0.2), Vector3(cos(a + b) * 0.14, 0.55, sin(a + b) * 0.14)]:
			v.append(q); u.append(Vector2(0, 0.62)); c.append(Color.WHITE)
		v.append_array([Vector3(0, 0.6, 0), Vector3(cos(a) * 0.05, 0.56, sin(a) * 0.05), Vector3(cos(a + TAU / 5) * 0.05, 0.56, sin(a + TAU / 5) * 0.05)])
		for k in 3: u.append(Vector2(0, 0.8)); c.append(Color(1, 0.85, 0.3))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = u; arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

static func prop(kind: String, v: int) -> MeshInstance3D:
	var key := "%s_%d" % [kind, v]
	var mi := MeshInstance3D.new()
	var st := Color("b9b2bd")
	var wd := Color("9c6b45")
	var wd2 := Color("7a4f35")
	match kind:
		"tree", "oak":
			mi.mesh = tree(kind, v) if not baking else null
			return mi
		"ship":      # the hero's ride, grounded
			var hull := Color("d8d2c4")
			var rust := Color("e0592a")
			var teal := Color("4f8f8b")
			var parts := [["ball", Vector3(0, 1.9, 0), Vector3(2.3, 1.5, 6.4), hull], ["ball", Vector3(0, 2.45, 1.3), Vector3(1.25, 0.95, 2.0), Color("1d3a4a")], ["box", Vector3(0, 1.75, -0.6), Vector3(6.4, 0.2, 2.2), hull.darkened(0.12)], ["ball", Vector3(0, 2.3, -1.6), Vector3(0.5, 1.2, 3.0), rust], ["box", Vector3(0, 3.0, -2.5), Vector3(0.14, 1.5, 1.1), teal, Vector3(-28, 0, 0)]]
			for x in [-1.0, 1.0]: parts += [["cyl", Vector3(x * 1.45, 1.75, -1.5), Vector3(0.95, 3.0, 0.95), teal, Vector3(90, 0, 0)], ["cyl", Vector3(x * 1.45, 1.75, -0.1), Vector3(1.04, 0.3, 1.04), rust, Vector3(90, 0, 0)], ["box", Vector3(x * 3.1, 1.85, -0.5), Vector3(0.2, 0.9, 2.8), rust], ["cyl", Vector3(x * 3.1, 1.85, 1.2), Vector3(0.16, 1.4, 0.16), Color("6a6678"), Vector3(90, 0, 0)], ["cyl", Vector3(x * 1.0, 0.6, -1.4), Vector3(0.18, 1.3, 0.18), Color("6a6678")], ["cyl", Vector3(x * 1.0, 0.06, -1.4), Vector3(0.7, 0.14, 0.7), Color("6a6678")]]
			parts += [["cyl", Vector3(0, 0.6, 1.8), Vector3(0.18, 1.4, 0.18), Color("6a6678")], ["cyl", Vector3(0, 0.06, 1.8), Vector3(0.7, 0.14, 0.7), Color("6a6678")]]
			mi = node(parts, key, "lean")
			if not baking: mi.add_child(made([["cyl", Vector3(1.45, 1.75, -3.02), Vector3(0.7, 0.06, 0.7), Color("5ac8ff"), Vector3(90, 0, 0), "glow"], ["cyl", Vector3(-1.45, 1.75, -3.02), Vector3(0.7, 0.06, 0.7), Color("5ac8ff"), Vector3(90, 0, 0), "glow"]], "ship_lights"))
			return mi
		"stone": return node(rock(Vector3(1.3, 1.1 + v * 0.25, 1.15), Color("e8d8c8")), key, "canyon")
		"boulder": return node(rock(Vector3(2.4, 2.6, 2.3), Color("8a78a8"), [["cone", Vector3(0.3, 3.2, 0), Vector3(2.8, 5.2 + v, 2.6), Color("7a689a"), Vector3(6, v * 70, -8)], ["cone", Vector3(-1.2, 2.2, 0.8), Vector3(1.4, 3.4, 1.4), Color("7a689a"), Vector3(-8, 0, 16)]]), key, "rock")
		"stack": return node([["box", Vector3(0, 6, 0), Vector3(17, 26, 14), Color("b79a8c"), Vector3(4, 20 + v * 50, -5)], ["box", Vector3(5, 1, 4), Vector3(13, 17, 12), Color("a98b80"), Vector3(-6, 55, 8)], ["box", Vector3(-6, 3, -3), Vector3(10, 24, 11), Color("ad9086"), Vector3(5, 10, 9)], ["cone", Vector3(1, 21, -1), Vector3(13, 22, 11), Color("b79a8c"), Vector3(5, 0, -9)],
			["ball", Vector3(1, 19, 1), Vector3(17, 5, 14), Color("6c9a4c")], ["ball", Vector3(6.5, 9.5, 4), Vector3(12, 4, 11), Color("5f8f48")], ["ball", Vector3(-7, 15, -3), Vector3(9, 3.5, 10), Color("6c9a4c")]], key, "sea")
		"copper", "iron", "gold":
			mi = node(rock(Vector3(1.15, 1.0, 1.0), Color("a49cb0")), "ore_%d" % v, "rock")
			if baking: return mi
			var o: Color = {"copper": Color("ff8a4a"), "iron": Color("bcd4f5"), "gold": Color("ffc21f")}[kind]
			var g := []
			for q in [[Vector3(0.05, 1.25, 0.25), 0.62, Vector3(10, 0, 8)], [Vector3(-0.72, 0.85, 0.35), 0.5, Vector3(12, 0, 48)], [Vector3(0.62, 0.95, 0.55), 0.5, Vector3(40, 0, -35)], [Vector3(-0.35, 0.9, -0.7), 0.5, Vector3(-50, 0, 20)], [Vector3(0.8, 0.8, -0.35), 0.44, Vector3(-20, 0, -58)], [Vector3(-0.15, 0.62, 0.98), 0.46, Vector3(72, 0, 5)], [Vector3(0.28, 1.12, 0.42), 0.4, Vector3(35, 20, -12)]]:
				g.append(["gem", q[0], Vector3(q[1] * 0.55, q[1] * 1.5, q[1] * 0.55), o, q[2], "gem"])
			mi.add_child(made(g, "gems_" + kind))
			return mi
		"pot": return node([["ball", Vector3(0, 0.42, 0), Vector3(0.88, 0.86, 0.88), Color("d9834f")], ["cyl", Vector3(0, 0.84, 0), Vector3(0.46, 0.2, 0.46), Color("c9733f")], ["cyl", Vector3(0, 0.95, 0), Vector3(0.62, 0.1, 0.62), Color("e59a63")], ["cyl", Vector3(0, 0.5, 0), Vector3(0.93, 0.1, 0.93), Color("f3e3c0")], ["cyl", Vector3(0, 0.06, 0), Vector3(0.5, 0.12, 0.5), Color("b9632f")]], "pot", "clay")
	if cache.has(key):
		mi.mesh = cache[key]
		return mi
	if baking: return mi
	var p := []
	match kind:
		"dome":      # a settler's dome: plaster shell, round windows, a dish on top
			var shell: Color = [Color("ecdcc0"), Color("d8c8b0")][v % 2]
			var band: Color = [Color("e0592a"), Color("2f8f9a")][v % 2]
			var glass := Color("7fe6ff")
			p = [["cyl", Vector3(0, 0.25, 0), Vector3(5.5, 0.7, 5.5), Color("a59eac"), Vector3.ZERO, "brick"], ["cyl", Vector3(0, 1.35, 0), Vector3(5.0, 1.9, 5.0), shell, Vector3.ZERO, "plaster"], ["ball", Vector3(0, 2.3, 0), Vector3(5.0, 3.4, 5.0), shell, Vector3.ZERO, "plaster"], ["cyl", Vector3(0, 2.3, 0), Vector3(5.12, 0.22, 5.12), band, Vector3.ZERO, "metal"],
				["cyl", Vector3(0, 1.3, 2.45), Vector3(1.9, 2.0, 0.9), shell.darkened(0.1), Vector3.ZERO, "plaster"], ["box", Vector3(0, 1.2, 2.88), Vector3(1.05, 1.75, 0.14), Color("4a4656"), Vector3.ZERO, "metal"], ["box", Vector3(0, 1.2, 2.96), Vector3(0.05, 1.6, 0.04), glass, Vector3.ZERO, "glow"], ["cyl", Vector3(0, 2.36, 2.45), Vector3(2.0, 0.14, 1.0), band, Vector3.ZERO, "metal"], ["box", Vector3(0, 0.16, 3.3), Vector3(1.8, 0.32, 0.9), st, Vector3.ZERO, "flag"],
				["cyl", Vector3(1.0, 4.1, -0.4), Vector3(0.12, 1.5, 0.12), Color("8a8694"), Vector3.ZERO, "metal"], ["cone", Vector3(1.0, 4.95, -0.2), Vector3(1.3, 0.5, 1.3), Color("c8ccd8"), Vector3(125, 20, 0), "metal"], ["ball", Vector3(1.05, 5.1, 0.2), 0.14, Color("ff4b3e"), Vector3.ZERO, "glow"], ["cyl", Vector3(-1.3, 3.7, -0.6), Vector3(0.5, 1.0, 0.5), Color("8a8694"), Vector3.ZERO, "metal"], ["cyl", Vector3(-1.3, 4.25, -0.6), Vector3(0.66, 0.14, 0.66), band, Vector3.ZERO, "metal"]]
			for a in [-1.25, 1.25, 2.4, -2.4]:
				var d := Vector3(sin(a), 0, cos(a))
				p += [["cyl", d * 2.42 + Vector3(0, 1.6, 0), Vector3(1.0, 0.3, 1.0), Color("6a6678"), Vector3(90, rad_to_deg(a), 0), "metal"], ["cyl", d * 2.5 + Vector3(0, 1.6, 0), Vector3(0.76, 0.26, 0.76), Color("ffcf7a"), Vector3(90, rad_to_deg(a), 0), "glow"]]
		"mast":      # moisture mast
			p = [["cyl", Vector3(0, 0.15, 0), Vector3(1.0, 0.3, 1.0), Color("6a6678"), Vector3.ZERO, "metal"], ["cyl", Vector3(0, 1.8, 0), Vector3(0.24, 3.4, 0.24), Color("c8c0b0"), Vector3.ZERO, "metal"], ["cyl", Vector3(0, 1.2, 0), Vector3(0.6, 0.7, 0.6), Color("d8ccb4"), Vector3.ZERO, "metal"], ["cyl", Vector3(0, 2.5, 0), Vector3(0.46, 0.5, 0.46), Color("d8ccb4"), Vector3.ZERO, "metal"], ["cyl", Vector3(0, 1.62, 0), Vector3(0.62, 0.06, 0.62), Color("6fe0ff"), Vector3.ZERO, "glow"], ["ball", Vector3(0, 3.6, 0), 0.18, Color("6fe0ff"), Vector3.ZERO, "glow"]]
			for k in 3: p.append(["box", Vector3(cos(k * 2.1) * 0.34, 3.0, sin(k * 2.1) * 0.34), Vector3(0.5, 0.06, 0.12), Color("8a8694"), Vector3(0, -rad_to_deg(k * 2.1), 0), "metal"])
		"house":
			var wall: Color = [Color("f3e2c4"), Color("e9d3b8"), Color("dfe3e6")][v % 3]
			var rf: Color = [Color("c8503f"), Color("3f78b8"), Color("d88a35"), Color("8757b0")][v % 4]
			var beam := Color("6e4a36")
			p = [["box", Vector3(0, 0.3, 0), Vector3(5.0, 0.9, 4.6), Color("a59eac"), Vector3.ZERO, "brick"], ["box", Vector3(0, 1.65, 0), Vector3(4.6, 2.2, 4.2), wall, Vector3.ZERO, "plaster"], ["prism", Vector3(0, 3.75, 0), Vector3(4.6, 2.0, 4.2), wall, Vector3.ZERO, "plaster"]]
			for s in [-1, 1]:
				p.append(["box", Vector3(s * 1.42, 3.76, 0), Vector3(5.5, 0.2, 3.7), rf, Vector3(41, 90 * s, 0), "shingle"])
				p.append(["box", Vector3(s * 1.42, 3.58, 2.68), Vector3(0.16, 0.26, 3.75), beam, Vector3(41, 90 * s, 0), "plank"])
				p.append(["box", Vector3(s * 2.2, 1.65, 2.05), Vector3(0.32, 2.3, 0.32), beam, Vector3.ZERO, "plank"])
				p.append(["box", Vector3(s * 2.2, 1.65, -2.05), Vector3(0.32, 2.3, 0.32), beam, Vector3.ZERO, "plank"])
				p.append(["box", Vector3(s * 0.75, 3.35, 2.12), Vector3(0.18, 1.5, 0.14), beam, Vector3(0, 0, s * 38), "plank"])
				p += [["box", Vector3(s * 1.5, 1.75, 2.12), Vector3(0.86, 0.9, 0.1), Color("ffcf7a"), Vector3.ZERO, "glow"], ["box", Vector3(s * 1.5, 1.75, 2.17), Vector3(0.08, 0.95, 0.08), beam, Vector3.ZERO, "plank"], ["box", Vector3(s * 1.5, 1.75, 2.17), Vector3(0.92, 0.08, 0.08), beam, Vector3.ZERO, "plank"], ["box", Vector3(s * 1.5, 2.26, 2.18), Vector3(1.1, 0.14, 0.2), beam, Vector3.ZERO, "plank"], ["box", Vector3(s * 1.5, 1.16, 2.3), Vector3(1.05, 0.24, 0.36), wd2, Vector3.ZERO, "plank"]]
				for k in 2: p.append(["box", Vector3(s * 1.5 + (k * 2 - 1) * 0.66, 1.75, 2.16), Vector3(0.36, 1.0, 0.08), rf.darkened(0.12), Vector3(0, (k * 2 - 1) * -14, 0), "plank"])
				for k in 4: p.append(["ball", Vector3(s * 1.5 - 0.38 + k * 0.25, 1.36, 2.34), 0.26, [Color("ff6f91"), Color("ffd84d"), Color("ffffff"), Color("6fae35")][(k + v) % 4]])
				p.append(["box", Vector3(s * 2.34, 1.75, 0), Vector3(0.1, 0.9, 0.86), Color("ffcf7a"), Vector3.ZERO, "glow"])
				p.append(["box", Vector3(s * 2.36, 1.16, 0), Vector3(0.24, 0.16, 1.15), beam, Vector3.ZERO, "plank"])
			p += [["box", Vector3(0, 2.72, 2.08), Vector3(4.7, 0.28, 0.28), beam, Vector3.ZERO, "plank"], ["box", Vector3(0, 3.6, 2.12), Vector3(0.2, 1.7, 0.14), beam, Vector3.ZERO, "plank"], ["box", Vector3(0, 4.92, 0), Vector3(0.42, 0.26, 5.6), rf.darkened(0.25), Vector3.ZERO, "plank"],
				["box", Vector3(0, 1.45, 2.12), Vector3(1.05, 1.9, 0.12), wd, Vector3.ZERO, "plank"], ["box", Vector3(-0.62, 1.45, 2.16), Vector3(0.2, 2.0, 0.24), beam, Vector3.ZERO, "plank"], ["box", Vector3(0.62, 1.45, 2.16), Vector3(0.2, 2.0, 0.24), beam, Vector3.ZERO, "plank"], ["box", Vector3(0, 2.46, 2.18), Vector3(1.5, 0.22, 0.3), beam, Vector3.ZERO, "plank"], ["ball", Vector3(0.32, 1.45, 2.24), 0.13, Color("ffc52e"), Vector3.ZERO, "metal"],
				["box", Vector3(0, 0.28, 2.75), Vector3(1.6, 0.36, 0.9), st, Vector3.ZERO, "flag"], ["box", Vector3(0, 0.1, 3.3), Vector3(1.9, 0.3, 0.8), st, Vector3.ZERO, "flag"],
				["box", Vector3(1.35, 4.35, -1.0), Vector3(0.8, 2.4, 0.8), Color("b08a80"), Vector3.ZERO, "brick"], ["box", Vector3(1.35, 5.55, -1.0), Vector3(1.05, 0.24, 1.05), st, Vector3.ZERO, "flag"], ["cyl", Vector3(1.35, 5.8, -1.0), Vector3(0.4, 0.4, 0.4), Color("c8704a")],
				["box", Vector3(0.95, 2.55, 2.4), Vector3(0.08, 0.08, 0.6), Color("3a3440"), Vector3.ZERO, "metal"], ["box", Vector3(0.95, 2.28, 2.62), Vector3(0.24, 0.34, 0.24), Color("ffb84a"), Vector3.ZERO, "glow"], ["pyr", Vector3(0.95, 2.52, 2.62), Vector3(0.44, 0.18, 0.44), Color("3a3440"), Vector3.ZERO, "metal"]]
		"chest", "openchest":
			var gold := Color("ffc52e")
			p = [["box", Vector3(0, 0.35, 0), Vector3(1.3, 0.7, 0.86), wd, Vector3.ZERO, "plank"], ["box", Vector3(0, 0.08, 0), Vector3(1.38, 0.14, 0.94), gold, Vector3.ZERO, "metal"], ["box", Vector3(0, 0.68, 0), Vector3(1.38, 0.1, 0.94), gold, Vector3.ZERO, "metal"]]
			for s in [-0.56, 0.56]: p.append(["box", Vector3(s, 0.38, 0), Vector3(0.14, 0.76, 0.95), gold, Vector3.ZERO, "metal"])
			if kind == "chest": p += [["cyl", Vector3(0, 0.72, 0), Vector3(0.86, 1.28, 0.86), wd.lightened(0.08), Vector3(0, 0, 90), "plank"], ["cyl", Vector3(-0.56, 0.72, 0), Vector3(0.95, 0.14, 0.95), gold, Vector3(0, 0, 90), "metal"], ["cyl", Vector3(0.56, 0.72, 0), Vector3(0.95, 0.14, 0.95), gold, Vector3(0, 0, 90), "metal"], ["box", Vector3(0, 0.66, 0.47), Vector3(0.3, 0.38, 0.12), gold, Vector3.ZERO, "metal"], ["gem", Vector3(0, 0.68, 0.55), Vector3(0.13, 0.2, 0.13), Color("ff2f5e"), Vector3.ZERO, "gem"]]
			else: p += [["box", Vector3(0, 0.72, 0), Vector3(1.08, 0.05, 0.66), Color("ffdf7a"), Vector3.ZERO, "glow"], ["box", Vector3(0, 1.1, -0.52), Vector3(1.3, 0.85, 0.2), wd, Vector3(-18, 0, 0), "plank"], ["box", Vector3(0, 1.5, -0.65), Vector3(1.38, 0.12, 0.28), gold, Vector3(-18, 0, 0), "metal"]]
		"campfire":
			for i in 9: p.append(["ball", Vector3(cos(i * TAU / 9) * 0.86, 0.1, sin(i * TAU / 9) * 0.86), Vector3(0.44, 0.36, 0.4), st.darkened(0.1 * (i % 3)), Vector3(0, i * 40, 0), "rock"])
			for i in 5: p.append(["cyl", Vector3(cos(i * TAU / 5) * 0.28, 0.32, sin(i * TAU / 5) * 0.28), Vector3(0.17, 0.95, 0.17), Color("5a3a2c"), Vector3(sin(i * TAU / 5) * -38, 0, cos(i * TAU / 5) * 38), "bark"])
			p.append(["ball", Vector3(0, 0.12, 0), Vector3(0.9, 0.22, 0.9), Color("ff6a1a"), Vector3.ZERO, "glow"])
		"anvil":
			var ir := Color("6d7084")
			p = [["cyl", Vector3(0, 0.32, 0), Vector3(1.0, 0.7, 1.0), wd, Vector3.ZERO, "bark"], ["box", Vector3(0, 0.76, 0), Vector3(0.7, 0.2, 0.5), ir, Vector3.ZERO, "metal"], ["box", Vector3(0, 0.92, 0), Vector3(0.42, 0.3, 0.34), ir, Vector3.ZERO, "metal"], ["box", Vector3(0, 1.14, 0), Vector3(1.1, 0.26, 0.52), ir.lightened(0.1), Vector3.ZERO, "metal"], ["cone", Vector3(0.82, 1.16, 0), Vector3(0.24, 0.6, 0.4), ir.lightened(0.1), Vector3(0, 0, -90), "metal"], ["box", Vector3(-0.2, 1.3, 0.02), Vector3(0.5, 0.07, 0.14), Color("ff8a2a"), Vector3(0, 20, 0), "glow"]]
		"stall":
			p = [["box", Vector3(0, 0.55, 0), Vector3(3.1, 1.0, 0.95), wd, Vector3.ZERO, "plank"], ["box", Vector3(0, 1.1, 0.02), Vector3(3.4, 0.14, 1.2), wd.lightened(0.15), Vector3.ZERO, "plank"]]
			for i in 7:
				var cl := Color("d8473f") if i % 2 else Color("f6ead2")
				p.append(["box", Vector3(-1.56 + i * 0.52, 2.78, 0.1), Vector3(0.52, 0.1, 2.0), cl, Vector3(16, 0, 0), "cloth"])
				p.append(["cyl", Vector3(-1.56 + i * 0.52, 2.38, 1.06), Vector3(0.52, 0.1, 0.44), cl, Vector3(90, 0, 0), "cloth"])
			for s in [-1, 1]: p += [["box", Vector3(s * 1.58, 1.5, -0.72), Vector3(0.17, 3.2, 0.17), wd2, Vector3.ZERO, "plank"], ["box", Vector3(s * 1.58, 1.3, 0.9), Vector3(0.14, 2.6, 0.14), wd2, Vector3.ZERO, "plank"]]
			for i in 3:
				p.append(["box", Vector3(-1.0 + i, 1.28, 0.05), Vector3(0.82, 0.24, 0.8), wd2, Vector3(8, 0, 0), "plank"])
				for k in 6: p.append(["ball", Vector3(-1.24 + i + (k % 3) * 0.24, 1.46, -0.12 + (k / 3) * 0.3), 0.29, [Color("e8433f"), Color("ffb02e"), Color("7ec850")][i]])
		"gate":
			var ir := Color("54506a")
			for i in 7: p += [["cyl", Vector3(-3.6 + i * 1.2, 2.2, 0), Vector3(0.3, 4.4, 0.3), ir, Vector3.ZERO, "metal"], ["cone", Vector3(-3.6 + i * 1.2, 4.75, 0), Vector3(0.5, 0.95, 0.5), Color("ffc52e"), Vector3.ZERO, "metal"]]
			for y in [0.9, 2.3, 3.7]: p.append(["box", Vector3(0, y, 0), Vector3(7.8, 0.3, 0.34), ir.darkened(0.15), Vector3.ZERO, "metal"])
			p += [["cyl", Vector3(0, 2.3, 0.2), Vector3(2.2, 0.3, 2.2), Color("ffc52e"), Vector3(90, 0, 0), "metal"], ["cyl", Vector3(0, 2.3, 0.3), Vector3(1.7, 0.3, 1.7), ir, Vector3(90, 0, 0), "metal"]]
			for i in 3: p.append(["gem", Vector3(sin(i * TAU / 3) * 0.5, 2.3 + cos(i * TAU / 3) * 0.5, 0.45), Vector3(0.3, 0.45, 0.3), [Color("ff4a5e"), Color("4ac8ff"), Color("ffb02e")][i], Vector3(90, 0, 0), "gem"])
		"totem":
			p = [["box", Vector3(0, 0.25, 0), Vector3(1.7, 0.5, 1.7), st, Vector3.ZERO, "flag"], ["box", Vector3(0, 1.2, 0), Vector3(1.1, 1.6, 1.0), st, Vector3.ZERO, "brick"], ["box", Vector3(0, 2.35, 0), Vector3(1.5, 0.9, 1.3), st.lightened(0.1), Vector3.ZERO, "rock"], ["box", Vector3(0, 2.62, 0.62), Vector3(1.3, 0.2, 0.3), st, Vector3.ZERO, "rock"], ["box", Vector3(0, 2.15, 0.7), Vector3(0.26, 0.55, 0.3), st, Vector3.ZERO, "rock"], ["pyr", Vector3(0, 3.1, 0), Vector3(1.9, 0.7, 1.8), Color("ffc52e"), Vector3.ZERO, "metal"]]
			for s in [-1, 1]: p.append(["box", Vector3(s * 0.38, 2.38, 0.62), Vector3(0.3, 0.2, 0.14), Color("6affd8"), Vector3.ZERO, "glow"])
		"arch":
			p = [["box", Vector3(0, 1.6, -0.5), Vector3(2.6, 3.3, 0.3), Color("0c0814")], ["box", Vector3(0, 3.7, 0), Vector3(4.8, 0.75, 1.5), st, Vector3.ZERO, "flag"], ["box", Vector3(0, 4.2, 0), Vector3(3.4, 0.45, 1.3), st.darkened(0.1), Vector3.ZERO, "flag"], ["box", Vector3(0, 0.08, 0.9), Vector3(3.6, 0.24, 1.6), st, Vector3.ZERO, "flag"], ["gem", Vector3(0, 3.7, 0.85), Vector3(0.45, 0.7, 0.45), Color("5fe8ff"), Vector3(90, 0, 0), "gem"]]
			for s in [-1, 1]: p += [["box", Vector3(s * 1.65, 1.65, 0), Vector3(0.95, 3.4, 1.3), st, Vector3.ZERO, "brick"], ["box", Vector3(s * 1.65, 0.2, 0.05), Vector3(1.25, 0.5, 1.6), st.darkened(0.12), Vector3.ZERO, "flag"], ["cyl", Vector3(s * 1.65, 2.2, 0.78), Vector3(0.14, 0.7, 0.14), wd2, Vector3(20, 0, 0), "bark"], ["cone", Vector3(s * 1.65, 2.78, 0.95), Vector3(0.3, 0.6, 0.3), Color("ff9a2e"), Vector3.ZERO, "glow"], ["ball", Vector3(s * 2.6, 0.7, -1.4), Vector3(3.2, 3.6, 3.0), Color("8f98a0"), Vector3(0, 30 * s, 0), "rock"]]
			p.append(["ball", Vector3(0, 1.6, -2.4), Vector3(6.4, 6.4, 3.8), Color("8a949c"), Vector3.ZERO, "rock"])
		"board":
			p = [["box", Vector3(0, 1.55, 0), Vector3(2.4, 1.4, 0.16), wd, Vector3.ZERO, "plank"], ["box", Vector3(0, 2.4, 0.12), Vector3(3.0, 0.12, 0.9), Color("c8503f"), Vector3(24, 0, 0), "shingle"], ["box", Vector3(0, 2.4, -0.32), Vector3(3.0, 0.12, 0.7), Color("c8503f"), Vector3(-32, 0, 0), "shingle"]]
			for s in [-1, 1]: p.append(["box", Vector3(s * 1.15, 1.15, 0), Vector3(0.2, 2.4, 0.22), wd2, Vector3.ZERO, "plank"])
			for q in [[-0.68, 1.68, 5], [0.05, 1.48, -4], [0.74, 1.7, 3]]: p += [["box", Vector3(q[0], q[1], 0.1), Vector3(0.6, 0.75, 0.03), Color("fbf0d4"), Vector3(0, 0, q[2]), "cloth"], ["ball", Vector3(q[0], q[1] + 0.3, 0.13), 0.09, Color("e8433f")]]
			for q in [[-0.68, 1.72], [0.05, 1.52], [0.74, 1.74]]: for k in 3: p.append(["box", Vector3(q[0], q[1] - k * 0.13, 0.12), Vector3(0.4, 0.035, 0.02), Color("8a7a68")])
		"lamp":
			p = [["cyl", Vector3(0, 1.3, 0), Vector3(0.14, 2.7, 0.14), Color("3f3a4c"), Vector3.ZERO, "metal"], ["box", Vector3(0, 0.12, 0), Vector3(0.5, 0.3, 0.5), st, Vector3.ZERO, "flag"], ["box", Vector3(0.3, 2.6, 0), Vector3(0.7, 0.08, 0.08), Color("3f3a4c"), Vector3.ZERO, "metal"], ["box", Vector3(0.55, 2.25, 0), Vector3(0.28, 0.4, 0.28), Color("ffb84a"), Vector3.ZERO, "glow"], ["pyr", Vector3(0.55, 2.54, 0), Vector3(0.56, 0.22, 0.56), Color("3f3a4c"), Vector3.ZERO, "metal"]]
		"fence":
			for s in [-1, 1]: p.append(["box", Vector3(s * 0.95, 0.5, 0), Vector3(0.2, 1.15, 0.2), wd2, Vector3(0, 0, s * 2), "plank"])
			for y in [0.42, 0.82]: p.append(["box", Vector3(0, y, 0), Vector3(2.1, 0.16, 0.1), wd, Vector3(0, 0, 2 if y > 0.5 else -2), "plank"])
	cache[key] = build(p)
	mi.mesh = cache[key]
	return mi

static func orb() -> MeshInstance3D:
	return node([["ball", Vector3(0, 0.05, 0), Vector3(0.56, 0.48, 0.56), Color("e8334f")], ["ball", Vector3(0, -0.06, 0), Vector3(0.55, 0.46, 0.55), Color("f4efe8")], ["cyl", Vector3.ZERO, Vector3(0.6, 0.09, 0.6), Color("2a2038")], ["ball", Vector3(0, 0, 0.28), 0.18, Color("ffc52e")]], "orb", "small")

static func pickup(kind: String) -> MeshInstance3D:
	var c: Color = Data.ITEM_COL.get(kind, Color("ff3b5c"))
	match kind:
		"coin": return made([["cyl", Vector3.ZERO, Vector3(0.48, 0.1, 0.48), Color("ffbf24"), Vector3(90, 0, 0), "metal"], ["cyl", Vector3.ZERO, Vector3(0.34, 0.13, 0.34), Color("ffe07a"), Vector3(90, 0, 0), "metal"]], "pcoin")
		"log", "oak": return made([["cyl", Vector3.ZERO, Vector3(0.34, 0.78, 0.34), c, Vector3(0, 0, 90), "bark"], ["cyl", Vector3.ZERO, Vector3(0.26, 0.8, 0.26), Color("e8c48f"), Vector3(0, 0, 90)]], "p" + kind)
		"heart": return node([["ball", Vector3(-0.13, 0.1, 0), Vector3(0.36, 0.36, 0.26), c], ["ball", Vector3(0.13, 0.1, 0), Vector3(0.36, 0.36, 0.26), c], ["cone", Vector3(0, -0.12, 0), Vector3(0.52, 0.42, 0.24), c, Vector3(180, 0, 0)]], "pheart", "small")
		"orb": return orb()
		"key": return made([["cyl", Vector3(0, 0.3, 0), Vector3(0.45, 0.12, 0.45), Color("ffc52e"), Vector3(90, 0, 0), "metal"], ["cyl", Vector3(0, 0.3, 0), Vector3(0.2, 0.14, 0.2), Color("5a3a18"), Vector3(90, 0, 0)], ["box", Vector3(0, -0.1, 0), Vector3(0.12, 0.7, 0.12), Color("ffc52e"), Vector3.ZERO, "metal"], ["box", Vector3(0.14, -0.35, 0), Vector3(0.24, 0.1, 0.12), Color("ffc52e"), Vector3.ZERO, "metal"]], "pkey")
	return made([["gem", Vector3.ZERO, Vector3(0.36, 0.56, 0.36), c, Vector3(15, 0, 20), "gem"], ["gem", Vector3(0.16, -0.05, 0.06), Vector3(0.24, 0.38, 0.24), c.lightened(0.2), Vector3(-10, 30, -30), "gem"]], "p" + kind)
