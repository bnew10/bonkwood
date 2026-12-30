class_name Fx extends MultiMeshInstance3D
## Dust and smoke: one ring buffer of little puffs, drawn in a single call.

const MAX := 220
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var age := PackedFloat32Array()
var life := PackedFloat32Array()
var big := PackedFloat32Array()
var next := 0

func setup() -> void:
	pos.resize(MAX); vel.resize(MAX); age.resize(MAX); life.resize(MAX); big.resize(MAX)
	age.fill(9)
	life.fill(1)
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 9
	ball.rings = 5
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = ball
	multimesh.instance_count = MAX
	material_override = Art.shader("puff")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1000, -50, -1000), Vector3(2000, 200, 2000))
	for i in MAX: multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -40, 0)))

func puff(p: Vector3, v: Vector3, size: float, secs: float, col: Color) -> void:
	pos[next] = p
	vel[next] = v
	age[next] = 0
	life[next] = secs
	big[next] = size
	multimesh.set_instance_color(next, col)
	next = (next + 1) % MAX

func tick(dt: float) -> void:
	for i in MAX:
		if age[i] > life[i]: continue
		age[i] += dt
		var k := minf(1, age[i] / life[i])
		vel[i] *= exp(-4.5 * dt)
		vel[i].y += 0.9 * dt
		pos[i] += vel[i] * dt
		var s := big[i] * (0.45 + 0.75 * (1 - pow(1 - k, 3))) if k < 1 else 0.0001
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.3).scaled(Vector3(s, s * 0.85, s)), pos[i]))
		multimesh.set_instance_custom_data(i, Color(k, 0, 0))
