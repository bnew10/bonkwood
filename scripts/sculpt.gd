class_name Sculpt
## Turns a list of simple parts into one continuous body: parts of a similar colour melt together, distinct colours
## stay crisp where they meet, and soft shadowing is baked into the vertices. Slow, so tools/bake.gd runs it ahead of time.

const KINDS := {"ball": 0, "box": 1, "cyl": 2, "taper": 3, "cone": 4, "pyr": 5}
const TOP := {2: 1.0, 3: 0.64, 4: 0.0, 5: 0.0}

var p_kind := PackedInt32Array()
var p_inv: Array[Transform3D] = []
var p_half := PackedVector3Array()
var p_col := PackedColorArray()
var p_box: Array[AABB] = []
var melt := 0.07
var rough: FastNoiseLite       # displacement for rocks
var rough_amt := 0.0

func add(parts: Array) -> void:
	for p in parts:
		var size: Vector3 = p[2] if p[2] is Vector3 else Vector3.ONE * p[2]
		var rot: Vector3 = p[4] if p.size() > 4 else Vector3.ZERO
		var tf := Transform3D(Basis.from_euler(rot * PI / 180.0), p[1])
		p_kind.append(KINDS[p[0]])
		p_inv.append(tf.affine_inverse())
		p_half.append(size * 0.5)
		p_col.append(p[3])
		p_box.append(tf * AABB(-size * 0.5, size))

func dist(i: int, w: Vector3) -> float:
	var q := p_inv[i] * w
	var h := p_half[i]
	var k := p_kind[i]
	if k == 0:
		var a := (q / h).length()
		var b := (q / (h * h)).length()
		return a * (a - 1.0) / b if b > 0.0001 else -minf(h.x, minf(h.y, h.z))
	if k == 1:
		var r := minf(h.x, minf(h.y, h.z)) * 0.35
		var d := q.abs() - h + Vector3(r, r, r)
		return d.max(Vector3.ZERO).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0) - r
	var m := minf(h.x, h.z)
	var rr := minf(m, h.y) * 0.22
	var t := clampf((q.y + h.y) / (2.0 * h.y), 0, 1)
	var rad: float = lerpf(1.0, TOP[k], t)
	var slope: float = (1.0 - TOP[k]) * m / (2.0 * h.y)
	var dr: float = (Vector2(q.x / h.x, q.z / h.z).length() - rad) * m / sqrt(1.0 + slope * slope) + rr
	var dy := absf(q.y) - h.y + rr
	return Vector2(maxf(dr, 0), maxf(dy, 0)).length() + minf(maxf(dr, dy), 0) - rr

func field(ids: PackedInt32Array, w: Vector3, k: float) -> float:
	var d := 1e3
	for i in ids:
		var e := dist(i, w)
		var h := maxf(k - absf(d - e), 0) / k
		d = minf(d, e) - h * h * k * 0.25
	if rough_amt > 0: d += rough.get_noise_3dv(w) * rough_amt
	return d

func groups() -> Array[PackedInt32Array]:
	var n := p_kind.size()
	var tag := PackedInt32Array(range(n))
	for i in n:
		for j in range(i + 1, n):
			var a := p_col[i]
			var b := p_col[j]
			var near := Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.42 and absf(a.h - b.h) < 0.12
			if near and p_box[i].grow(melt * 0.5).intersects(p_box[j]):
				var from := tag[j]
				for q in n: if tag[q] == from: tag[q] = tag[i]
	var out := {}
	for i in n:
		if not out.has(tag[i]): out[tag[i]] = PackedInt32Array()
		var g: PackedInt32Array = out[tag[i]]
		g.append(i)
		out[tag[i]] = g
	var list: Array[PackedInt32Array] = []
	for g in out.values(): list.append(g)
	return list

## Surface nets over each group. detail = cells along the longest side.
func mesh(detail: int, layer: int, density: float, facet := false) -> Array:
	var all := PackedInt32Array(range(p_kind.size()))
	var whole := p_box[0]
	for b in p_box: whole = whole.merge(b)
	var scale_ := maxf(whole.size.x, maxf(whole.size.y, whole.size.z))
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for g in groups():
		var box := p_box[g[0]]
		var thin := 1e3
		for i in g:
			box = box.merge(p_box[i])
			thin = minf(thin, minf(p_half[i].x, minf(p_half[i].y, p_half[i].z)))
		box = box.grow(melt + rough_amt)
		var long := maxf(box.size.x, maxf(box.size.y, box.size.z))
		var cell := maxf(long / detail, minf(scale_ / detail, maxf(thin * 0.7, long / (detail * 1.6)))) if not facet else long / detail
		var k := minf(melt, thin * 2.2)
		var nx := int(box.size.x / cell) + 3
		var ny := int(box.size.y / cell) + 3
		var nz := int(box.size.z / cell) + 3
		var o := box.position - Vector3.ONE * cell
		var f := PackedFloat32Array()
		f.resize(nx * ny * nz)
		var q := 0
		for z in nz:
			for y in ny:
				for x in nx:
					f[q] = field(g, o + Vector3(x, y, z) * cell, k)
					q += 1
		var at := {}
		var steps := [1, nx, nx * ny]
		for z in nz - 1:
			for y in ny - 1:
				for x in nx - 1:
					var b := x + y * nx + z * nx * ny
					var mask := 0
					for c in 8:
						if f[b + (c & 1) + ((c >> 1) & 1) * nx + (c >> 2) * nx * ny] < 0: mask |= 1 << c
					if mask == 0 or mask == 255: continue
					var sum := Vector3.ZERO
					var cnt := 0
					for c in 8:
						for ax in 3:
							var c2 := c | (1 << ax)
							if c2 == c or ((mask >> c) & 1) == ((mask >> c2) & 1): continue
							var fa := f[b + (c & 1) + ((c >> 1) & 1) * nx + (c >> 2) * nx * ny]
							var fb := f[b + (c2 & 1) + ((c2 >> 1) & 1) * nx + (c2 >> 2) * nx * ny]
							var pt := Vector3(c & 1, (c >> 1) & 1, c >> 2)
							pt[ax] += fa / (fa - fb)
							sum += pt
							cnt += 1
					at[b] = V.size()
					var w := o + (Vector3(x, y, z) + sum / cnt) * cell
					V.append(w)
					var e := cell * 0.5
					N.append(Vector3(field(g, w + Vector3(e, 0, 0), k) - field(g, w - Vector3(e, 0, 0), k), field(g, w + Vector3(0, e, 0), k) - field(g, w - Vector3(0, e, 0), k), field(g, w + Vector3(0, 0, e), k) - field(g, w - Vector3(0, 0, e), k)).normalized())
		for b: int in at:
			var x := b % nx
			var y := (b / nx) % ny
			var z := b / (nx * ny)
			var inside := f[b] < 0
			for ax in 3:
				if inside == (f[b + steps[ax]] < 0): continue
				var u: int = steps[(ax + 1) % 3]
				var v: int = steps[(ax + 2) % 3]
				if [x, y, z][(ax + 1) % 3] == 0 or [x, y, z][(ax + 2) % 3] == 0: continue
				if not (at.has(b - u) and at.has(b - v) and at.has(b - u - v)): continue
				var a0: int = at[b]
				var a1: int = at[b - u]
				var a2: int = at[b - u - v]
				var a3: int = at[b - v]
				if inside: I.append_array([a0, a2, a1, a0, a3, a2])
				else: I.append_array([a0, a1, a2, a0, a2, a3])
	# colour, occlusion and a painterly light-to-dark sweep
	for i in V.size():
		var w := V[i]
		var col := Color(0, 0, 0)
		var tot := 0.0
		var dmin := 1e3
		for j in p_kind.size(): dmin = minf(dmin, absf(dist(j, w)))
		for j in p_kind.size():
			var wt := exp(-(absf(dist(j, w)) - dmin) / (scale_ * 0.012))
			col += p_col[j] * wt
			tot += wt
		col /= tot
		var occ := 0.0
		for s in [0.03, 0.08, 0.17]:
			var r: float = scale_ * s
			occ += maxf(0, r - field(all, w + N[i] * r, 0.001)) / r
		var h := (w.y - whole.position.y) / maxf(whole.size.y, 0.01)
		var lit := col.lerp(Color(col.r * 0.62, col.g * 0.58, col.b * 0.78), 0.55 * (1.0 - smoothstep(0.0, 0.65, h)))
		lit = lit.lerp(col.lightened(0.18), smoothstep(0.6, 1.0, h) * maxf(N[i].y, 0))
		C.append(Color(lit, clampf(1.0 - occ * 0.42, 0.25, 1)))
		U.append(Vector2(layer, density))
	if facet:
		var fv := PackedVector3Array()
		var fn := PackedVector3Array()
		var fc := PackedColorArray()
		var fu := PackedVector2Array()
		for t in range(0, I.size(), 3):
			var n := (V[I[t + 2]] - V[I[t]]).cross(V[I[t + 1]] - V[I[t]]).normalized()
			for s in 3:
				fv.append(V[I[t + s]])
				fn.append(n.lerp(N[I[t + s]], 0.25).normalized())
				fc.append(C[I[t + s]])
				fu.append(U[I[t + s]])
		V = fv; N = fn; C = fc; U = fu
		I = PackedInt32Array(range(V.size()))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_TEX_UV] = U       # unused by the shader in this mode
	arr[Mesh.ARRAY_TEX_UV2] = U
	arr[Mesh.ARRAY_INDEX] = I
	return arr
