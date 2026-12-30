class_name Critter extends Node3D
## Wild critters, guardians, the King, and your companion all share this body and brain.

var sp := ""
var lvl := 1
var hp := 1.0
var maxhp := 1.0
var rank := 0             # 0 wild, 1 guardian, 2 king
var pet := false
var summoned := false     # boss adds: no respawn
var gid := ""
var title := ""
var zone := -1
var home := Vector3.ZERO
var state := "idle"
var t := 0.0
var goal := Vector3.ZERO
var dir := Vector3(0, 0, 1)
var kb := Vector3.ZERO
var hop := 0.0            # extra height while leaping
var phase := 0.0
var speed := 0.0
var flash := 0.0
var ghost := 0.0
var shown := Vector3(-1, 0, 0)
var jel := Vector2.ZERO   # squash and stretch as a real spring: how far, how fast
var tilt := Vector2.ZERO  # pitch and roll, also sprung
var tiltv := Vector2.ZERO
var last_pos := Vector3.ZERO
var last_vel := Vector3.ZERO
var grounded := true
var hit_done := false
var foe: Critter          # who the companion is fighting, or which companion a wild one is fighting
var angry := false
var enraged := false
var moves := 0
var model: Node3D
var body: Node3D
var limbs: Array[Node3D] = []
var meshes: Array[MeshInstance3D] = []
var info: Dictionary
var size := 1.0

static func make(species: String, level: int, rank_ := 0) -> Critter:
	var c := Critter.new()
	c.sp = species
	c.lvl = level
	c.rank = rank_
	c.title = species
	c.info = Data.SPECIES[species]
	c.phase = randf() * TAU
	c.rebuild()
	c.hp = c.maxhp
	return c

func rebuild() -> void:
	if model: model.queue_free()
	model = Art.critter(sp, rank == 1 or (pet and lvl >= 20))
	add_child(model)
	body = model.get_node("body")
	limbs.clear()
	meshes.clear()
	for n in body.get_children():
		meshes.append(n)
		meshes.append_array(n.get_children().filter(func(q): return q is MeshInstance3D))
		if n.name.begins_with("limb"): limbs.append(n)
	size = info.size * (2.4 if rank == 1 else 1.0)
	if pet: size *= 0.85 + (0.25 if lvl >= 10 else 0.0) + (0.25 if lvl >= 20 else 0.0)
	model.scale = Vector3.ONE * size
	maxhp = info.hp + lvl * 4.0
	if rank == 1: maxhp *= 8.0
	if rank == 2: maxhp *= 10.0

func radius() -> float:
	return 0.6 * size

func dmg() -> float:
	return 2.0 + lvl * 1.1

func hearts() -> int:
	return 1 + int(lvl >= 9) + int(rank > 0)

func alive() -> bool:
	return hp > 0 and state != "caught" and state != "dead"

func top() -> Vector3:
	return global_position + Vector3(0, 1.75 * size + hop, 0)

func face(d: Vector3, dt: float, rate := 10.0) -> void:
	if d.length_squared() > 0.001:
		dir = d.normalized()
		model.rotation.y = lerp_angle(model.rotation.y, atan2(d.x, d.z), minf(1, rate * dt))

func flat_to(p: Vector3) -> Vector3:
	return Vector3(p.x - position.x, 0, p.z - position.z)

func step(v: Vector3, dt: float) -> void:
	speed = v.length()
	var w: World = Game.I.world
	var to := w.move(position, position + (v + kb) * dt, minf(radius(), 1.4), info.has("fly") or info.el == "water", pet or info.has("fly"))      # companions scramble up anything, or you would lose them
	kb = kb.lerp(Vector3.ZERO, minf(1, 8 * dt))
	if rank == 2:       # the King never leaves his arena, however hard he charges
		var o := Vector2(to.x - home.x, to.z - home.z).limit_length(14.5)
		to = Vector3(home.x + o.x, 0, home.z + o.y)
	to.y = maxf(w.height(to.x, to.z), -0.35) + info.get("fly", 0.0)
	position = to

func tick(dt: float) -> void:
	t -= dt
	flash = maxf(0, flash - dt)
	var hide := rank > 0 and _blocks_view()
	ghost = move_toward(ghost, 1.0 if hide else 0.0, dt * 5)
	var look := Vector3(minf(1, snappedf(flash * 9, 0.05)), snappedf(ghost, 0.05), 1.0 if (angry or rank == 2) and not pet else 0.0)
	if look != shown:       # only when something changed: this is hundreds of calls otherwise
		shown = look
		for m in meshes:
			m.set_instance_shader_parameter("flash", look.x)
			if m.mesh == Art.eye_mesh: m.set_instance_shader_parameter("mood", look.z)
			m.set_instance_shader_parameter("ghost", look.y)
	if state == "caught": return
	if pet: _pet(dt)
	else: _wild(dt)
	_animate(dt)

func _blocks_view() -> bool:
	var eye := Game.I.cam.position
	var me := Game.I.player.position + Vector3(0, 1, 0)
	var mid := position + Vector3(0, size, 0)
	return Geometry3D.get_closest_point_to_segment(mid, eye, me).distance_to(mid) < size and mid.distance_to(eye) < me.distance_to(eye)

func _animate(dt: float) -> void:
	if dt <= 0: return
	var moved := (position - last_pos) / dt
	if moved.length() > 40: moved = Vector3.ZERO       # teleported
	last_pos = position
	var acc := (moved - last_vel).limit_length(60)
	last_vel = moved
	phase += dt * (4.0 + speed * 1.1)
	var flies := info.has("fly")
	var goal_sq := 0.0
	var bob := 0.0
	var pitch := 0.0
	if state == "wind":        # crouch, shiver, then go
		var k := clampf(1 - t / (0.6 if rank else 0.4), 0, 1)
		goal_sq = -0.34 * smoothstep(0, 0.6, k) + sin(t * 70) * 0.025 * k
		pitch = -0.28 * k
	elif state == "lunge":
		goal_sq = 0.2
		pitch = 0.42
	elif state == "leap":
		goal_sq = 0.24 if t > 0.35 else -0.05
		pitch = -0.35 if t > 0.35 else 0.4
	elif state == "cool":
		goal_sq = sin(phase * 0.8) * 0.05 - 0.04
		pitch = 0.1 + sin(phase * 0.8) * 0.05
	elif speed > 0.3 and not flies:      # hop: squash on the ground, stretch in the air
		var h := fmod(phase, PI) / PI
		var go := smoothstep(0.3, 2.5, speed)      # hops grow from nothing, so starting and stopping never pops
		bob = 4 * h * (1 - h) * (0.16 + minf(speed, 7) * 0.05) * go
		goal_sq = lerpf(-0.17, 0.13, minf(1, 4 * h * (1 - h))) * go
		pitch = lerpf(-0.16, 0.2, h) * go
	else:
		goal_sq = sin(phase * 0.55) * 0.035
	if flies: bob = sin(phase * 0.7) * 0.12
	if not flies and speed > 0.3 and position.x < 200:      # lean with the hill
		var w := Game.I.world
		var ahead := dir * 0.6 * size
		pitch -= atan2(w.height(position.x + ahead.x, position.z + ahead.z) - w.height(position.x - ahead.x, position.z - ahead.z), 1.2 * size) * 0.7
	jel.y += ((goal_sq - jel.x) * 420 - jel.y * 15) * dt
	jel.x = clampf(jel.x + jel.y * dt, -0.5, 0.45)
	var la := Basis(Vector3.UP, model.rotation.y).inverse() * acc
	tiltv += ((Vector2(pitch, 0) - tilt) * 190 - tiltv * 13 + Vector2(la.z, -la.x) * (1.4 if flies else 0.7)) * dt
	tilt = (tilt + tiltv * dt).clamp(Vector2(-0.6, -0.5), Vector2(0.7, 0.5))
	body.scale = Vector3(1 - jel.x * 0.55, 1 + jel.x, 1 - jel.x * 0.55)
	body.rotation = Vector3(tilt.x, sin(phase * 0.5) * 0.1 * minf(1, speed), tilt.y + (sin(phase) * 0.09 if not flies else 0.0) * minf(1, speed / 2))
	body.position.y = bob + hop / size
	if not flies and speed > 3 and rank == 0 and bob < 0.03 and grounded: Game.I.dust(position, 1, 1.0)
	grounded = bob >= 0.03
	for i in limbs.size():
		var sd := 1.0 if i % 2 else -1.0
		if flies: limbs[i].rotation.z = (sin(phase * 3.2) * 0.75 + 0.1) * sd
		elif state == "wind": limbs[i].rotation = Vector3(-2.3 if rank == 2 and i % 2 else -0.5, 0, sd * 0.5)
		elif state in ["lunge", "leap"]: limbs[i].rotation = Vector3(-1.3 if i % 2 else 0.9, 0, sd * 0.3)
		else: limbs[i].rotation = Vector3(sin(phase + PI * (i % 2)) * 0.95 * minf(1, speed / 3), 0, sd * maxf(0, bob) * 1.4)

## Knocked away, spun and popped, while the game logic has already moved on. Frees the critter when done.
func die_show(from: Vector3) -> void:
	for n in meshes: n.set_instance_shader_parameter("flash", 1.0)
	var far := from.normalized() * (3.2 if rank == 0 else 1.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(model, "position", Vector3(far.x, 0, far.z), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(model, "rotation:x", -TAU * (1.0 if rank == 0 else 0.25), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(k: float):
		body.position.y = sin(k * PI) * 1.3 / size
		model.scale = Vector3.ONE * size * (1 + sin(k * PI) * 0.15) * maxf(0.01, 1 - smoothstep(0.72, 1.0, k))
		for n in meshes: n.set_instance_shader_parameter("flash", maxf(0, 1 - k * 5)), 0.0, 1.0, 0.45)
	tw.chain().tween_callback(func():
		Game.I.poof(global_position + model.position + Vector3(0, 0.6 * size, 0), 10 + rank * 14, 2.0 + size)
		queue_free())

func set_state(s: String, time: float) -> void:
	state = s
	t = time

func _wild(dt: float) -> void:
	var g := Game.I
	var pl := g.player
	var to_pl := flat_to(pl.position)
	var tgt := to_pl
	foe = null
	if g.pet and g.pet.alive() and rank < 2 and flat_to(g.pet.position).length() < to_pl.length() - 1.0:
		foe = g.pet
		tgt = flat_to(foe.position)
	var dist := tgt.length()
	var reach := 2.4 + size * 0.9
	match state:
		"idle":
			step(Vector3.ZERO, dt)
			if t < 0:
				goal = home + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
				set_state("wander", 3)
		"wander":
			var d := flat_to(goal)
			face(d, dt, 5)
			step(d.normalized() * info.spd * 0.4, dt)
			if d.length() < 0.5 or t < 0: set_state("idle", randf_range(1, 3.5))
		"chase":
			var stray := flat_to(home).length() > 20
			if rank == 2: stray = home.distance_to(pl.position) > 26
			elif not summoned and Vector2(position.x, position.z).distance_to(World.ARENA) < 20: stray = true
			if stray or pl.dead > 0:
				angry = false
				hp = maxhp
				goal = home
				set_state("wander", 6)
				return
			face(tgt, dt)
			step(tgt.normalized() * info.spd * (1.25 if enraged else 1.0) if dist > reach * 0.8 else Vector3.ZERO, dt)
			if dist < reach and t < 0:
				moves += 1
				set_state("wind", (0.7 if rank else 0.5) * (0.7 if enraged else 1.0))
				if rank: g.sfx("alert", 0.7, -6)
			elif rank == 2 and dist > 7 and t < -1.2:
				moves += 1
				set_state("wind", 0.55)
		"wind":
			face(tgt, dt, 7)
			step(Vector3.ZERO, dt)
			if t < 0:
				hit_done = false
				g.dust(position, 6, 2.5)
				if rank and moves % 2 == 0: set_state("leap", 0.7)
				else: set_state("lunge", 0.55 if rank == 2 else 0.32)
				g.sfx("swing", 0.7 if rank else 1.3, -8)
		"lunge":
			step(dir * (15.0 if rank == 2 else 11.0), dt)
			_try_hit(radius() + 0.75)
			if t < 0: set_state("cool", (1.3 if rank else 1.0) * (0.6 if enraged else 1.0))
		"leap":
			step(tgt.normalized() * minf(dist * 1.5, 7), dt)
			hop = sin(clampf(1 - t / 0.7, 0, 1) * PI) * 4.0
			if t < 0:
				hop = 0
				jel.y -= 9
				g.shake(0.5)
				g.sfx("slam")
				g.burst(position + Vector3(0, 0.3, 0), Color("d8a85c"), 18, 6)
				g.add_ring(position, 9.0 + rank * 2.5, hearts())
				if enraged: g.add_ring(position, 14.0, hearts(), 0.45)
				hit_done = false
				_try_hit(radius() + 0.8)
				set_state("cool", 1.6 * (0.7 if enraged else 1.0))
		"cool":
			step(Vector3.ZERO, dt)
			face(tgt, dt, 3)
			if t < 0: set_state("chase", 0.2)
	if state in ["idle", "wander"] and pl.dead <= 0:
		var see := 8.0 + rank * 4.0
		if rank == 2:       # wakes when you step into the arena, not through the shut gate
			if (pl.position - home).slide(Vector3.UP).length() < 17: provoke()
		elif (info.aggro or rank > 0 or angry) and dist < see and flat_to(home).length() < 18 and (g.world.dun == null or g.world.dun.clear(position, pl.position)): provoke()

func provoke() -> void:
	angry = true
	if state in ["idle", "wander"]:
		set_state("chase", 0.3)
		Game.I.floaty(top(), "!", Color("ff5148"), 42)
		Game.I.sfx("alert", randf_range(0.9, 1.2), -8)
		if rank == 2 and not enraged: Game.I.boss_start(self)

func _try_hit(r: float) -> void:
	if hit_done: return
	var g := Game.I
	if foe:
		if flat_to(foe.position).length() < r + foe.radius():
			hit_done = true
			var e := Data.effect(info.el, foe.info.el)
			foe.hurt(dmg() * 0.7 * e, dir, e)
	elif flat_to(g.player.position).length() < r + 0.4 and g.player.air < 1.6 + size:
		hit_done = g.player.hurt(hearts(), dir)

func hurt(amount: float, from: Vector3, eff := 1.0, by_pet := false) -> void:
	if not alive(): return
	var g := Game.I
	amount = maxf(1, roundf(amount))
	hp -= amount
	flash = 0.13
	jel.y -= 7.0
	var lf := Basis(Vector3.UP, model.rotation.y).inverse() * from
	tiltv += Vector2(lf.z, -lf.x) * (9.0 if rank == 0 else 3.0)
	kb += from * (9.0 if rank == 0 else 1.5)
	var col := Color.WHITE if not by_pet else Color("9ff0ff")
	if pet: col = Color("ff9a9a")
	g.floaty(top(), str(int(amount)), col, 26 + mini(22, int(amount / 2)))
	if eff > 1.1: g.floaty(top() + Vector3(0, 0.6, 0), "SUPER!", Color("ffd23e"), 26)
	g.burst(position + Vector3(0, 0.7 * size, 0), info.col, 7, 5)
	if pet:
		if hp <= 0:
			g.pet_faint()
		return
	provoke()
	if rank == 0 and state in ["wind", "chase"] and not by_pet: set_state("cool", 0.35)
	if rank == 2 and not enraged and hp < maxhp * 0.5 and hp > 0:
		enraged = true
		g.king_rage(self)
	if hp <= 0: g.critter_died(self)

func _pet(dt: float) -> void:
	var g := Game.I
	var to_pl := flat_to(g.player.position)
	if state in ["idle", "chase"]:
		foe = g.pet_target()
	if to_pl.length() > 24:
		position = g.player.position - g.player.facing * 1.6
		set_state("idle", 0)
	match state:
		"lunge":
			step(dir * 12, dt)
			if is_instance_valid(foe) and foe.alive() and not hit_done and flat_to(foe.position).length() < radius() + foe.radius() + 0.7:
				hit_done = true
				var e := Data.effect(info.el, foe.info.el)
				g.sfx("bonk", 1.4, -8)
				foe.hurt(dmg() * (1.0 + g.lv("Taming") * 0.03) * e, dir, e, true)
			if t < 0: set_state("cool", 0.8)
		"cool":
			step(-dir * 2.5, dt)
			if t < 0: set_state("idle", 0)
		"wind":
			step(Vector3.ZERO, dt)
			if is_instance_valid(foe): face(flat_to(foe.position), dt, 20)
			if t < 0:
				hit_done = false
				set_state("lunge", 0.3)
		_:
			if foe:
				var d := flat_to(foe.position)
				face(d, dt)
				if d.length() < 2.2 + foe.radius(): set_state("wind", 0.25)
				else: step(d.normalized() * 8.0, dt)
			else:
				hp = minf(maxhp, hp + dt * maxhp * 0.05)
				# speed grows smoothly with distance, so it settles into your pace; a stop/go line here made it flicker between the two every frame
				var gap := to_pl.length() - 2.0
				var rock: World.Prop = g.player.rock
				if rock:      # watch the mining from behind the rock, clear of the camera
					to_pl = flat_to(rock.pos - Vector3(sin(g.yaw - 0.5), 0, cos(g.yaw - 0.5)) * (rock.r + 1.5))
					gap = to_pl.length() - 0.3
				var pace := lerpf(speed, clampf(gap * 3.0, 0, 11), 1 - exp(-10 * dt))
				if rock and gap < 0.5: face(flat_to(rock.pos), dt)
				elif pace > 0.3: face(to_pl, dt)
				step(to_pl.normalized() * pace, dt)
