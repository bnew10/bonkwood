class_name Player extends Node3D

const SPEED := 7.6
const GRAV := 26.0

var model: Node3D
var parts := {}           # sculpted pieces, posed every frame by _animate
var weapon: MeshInstance3D
var weapon_tier := -1
var facing := Vector3(0, 0, 1)
var vel := Vector3.ZERO
var vy := 0.0
var air := 0.0            # height above ground
var phase := 0.0
var swing := 0.0          # time left in current swing
var swing_len := 0.3
var combo := 0
var combo_t := 0.0
var queued := false
var struck := false
var roll := 0.0
var roll_cd := 0.0
var safe := 0.0           # invulnerability
var dead := 0.0
var kb := Vector3.ZERO
var slash: MeshInstance3D
var slash_t := 9.0

# Pose: every entry chases a target, so any action blends into any other. Hands are in chest space, feet in model space.
enum {HIP, HIPROT, CHEST, HEAD, HANDL, HANDR, AIM, FOOTL, FOOTR, TOES}
var pose := PackedVector3Array()
var sq := 0.0             # squash spring: value and velocity
var sqv := 0.0
var wob := Vector2.ZERO   # the head lags behind the body
var wobv := Vector2.ZERO
var old_vel := Vector3.ZERO
var lean := Vector3.ZERO
var step_side := 0
var lit := false
# Build: the poses are written for a small body and stretched to this one
const HAND := Vector3(0.82, 1.15, 1.2)
const FOOT := Vector3(0.72, 1.1, 1.2)
const LEGS := 0.33       # how much higher the hips ride


# Jetpack. Dead until the first power cell; each cell adds flying time. Fuel comes back on the ground.
const TANK := [0.0, 1.8, 3.2, INF]
const CEILING := 13.0
var fuel := 0.0
var thrust := false       # the button is held
var flying := false
var aloft := false        # has flown since last touching the ground: may cross deep water
var sliding := false      # on a cliff face, with no grip
var pinned := 0.0         # how long something has held the slide up, such as a tree at the foot
var loose := 0.0          # time left to scramble out of that
var dry := Vector3.ZERO   # last safe footing
var jets: Node3D
var roar: AudioStreamPlayer

func tank() -> float:
	return TANK[Game.I.cells()]

func setup() -> void:
	model = Node3D.new()
	add_child(model)
	parts = Art.hero()
	for n in parts.values(): model.add_child(n)
	jets = Node3D.new()
	for x in [-0.105, 0.105]:
		var f := Art.flame(0.5, Color("1f7dff"))
		f.position = Vector3(x, -0.06, -0.25)
		f.set_instance_shader_parameter("up", -1.0)
		jets.add_child(f)
	pick = Art.pick()
	pick.visible = false
	model.add_child(pick)
	jets.visible = false
	parts.chest.add_child(jets)
	roar = AudioStreamPlayer.new()
	roar.stream = load("res://audio/jet.wav")
	roar.volume_db = -60
	add_child(roar)
	pose = PackedVector3Array([Vector3(0, 0.62, 0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(0.45, -0.1, 0.1), Vector3(-0.45, 0, 0.2), Vector3(0, 0.8, -0.6), Vector3(0.18, 0, 0), Vector3(-0.18, 0, 0), Vector3.ZERO])
	slash = MeshInstance3D.new()
	slash.mesh = _arc_mesh()
	slash.material_override = Art.shader("slash")
	slash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	slash.visible = false
	add_child(slash)

func _arc_mesh() -> ArrayMesh:
	var vs := PackedVector3Array()
	var us := PackedVector2Array()
	for i in 24:
		for q in [[0, 1], [1, 1], [0, 0], [0, 0], [1, 1], [1, 0]]:
			var k: float = (i + q[0]) / 24.0
			var a := lerpf(-2.1, 1.9, k)
			var r := lerpf(1.15, 2.75, q[1])
			vs.append(Vector3(sin(a) * r, 0, cos(a) * r))
			us.append(Vector2(k, q[1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = us
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# Sidearm: a charge of shots that trickles back whenever you stop firing.
var gun := false
var ammo := 8.0
var shot_cd := 0.0
var slope := Vector2.ZERO  # ground under each foot, relative to the body
var shot_t := 9.0         # since the last shot
var pistol: MeshInstance3D

# Mining: the pick comes out while the button is held beside a rock, and goes away after. The hero circles the rock and cannot walk off.
var rock: World.Prop
var pick: MeshInstance3D
var beat := 0.0           # 0..1 through one swing of the pick
var blows := 0            # every fourth one is a somersault that counts double
var cheer := 0.0          # twirling the pick after a rock breaks

func mine(p: World.Prop) -> void:
	rock = p
	beat = 0
	blows = 0
	struck = false
	swing = 0
	queued = false
	cheer = 0
	_hands()

func rest() -> void:
	rock = null
	cheer = 0
	struck = false
	vel = Vector3.ZERO
	_hands()

## Shows whichever thing is being held.
func _hands() -> void:
	pick.visible = rock != null or cheer > 0
	if weapon: weapon.visible = not gun and not pick.visible
	if pistol: pistol.visible = gun and not pick.visible

func _mine(dt: float, wish: Vector3) -> void:
	var g := Game.I
	var out := ((position - rock.pos) * Vector3(1, 0, 1)).normalized()
	var side := Vector3(-out.z, 0, out.x)
	var gap := Vector2(position.x - rock.pos.x, position.z - rock.pos.z).length() - rock.r - 0.85
	vel = side * wish.dot(side) * 3.2 - out * clampf(gap * 8, -4, 4)
	var to: Vector3 = g.world.move(position, position + vel * dt, 0.45)
	to.y = g.world.height(to.x, to.z)
	position = to
	facing = -out
	air = 0
	vy = 0
	var big := blows % 4 == 3
	beat += dt / (0.62 / (1 + 0.03 * (g.lv("Mining") - 1)) * (1.35 if big else 1.0))
	if not struck and beat >= 0.6:
		struck = true
		sqv -= 5.0 if big else 2.5
		g.dust(position, 8 if big else 2, 2.6 if big else 1.2)
		g.mine_blow(rock, blows)
		if rock.dead > 0:
			rock = null
			cheer = 0.95
	if beat >= 1:
		beat = 0
		blows += 1
		struck = false

func swap_weapon() -> void:
	if dead > 0 or swing > 0: return
	gun = not gun
	_hands()
	Game.I.sfx("select", 0.8 if gun else 1.1)

func shoot() -> void:
	if dead > 0 or roll > 0 or shot_cd > 0: return
	if ammo < 1:
		Game.I.sfx("blip", 0.5)
		shot_cd = 0.35
		return
	ammo -= 1
	shot_cd = 0.22
	shot_t = 0
	Game.I.fire_pistol()

func clip() -> float:
	return Data.PISTOLS[Game.I.S.pistol].clip

func set_pistol(tier: int) -> void:
	if pistol: pistol.queue_free()
	pistol = Art.pistol(tier)
	model.add_child(pistol)
	_hands()
	ammo = clip()

func set_weapon(tier: int) -> void:
	if tier == weapon_tier: return
	weapon_tier = tier
	if weapon: weapon.queue_free()
	weapon = Art.weapon(tier)
	model.add_child(weapon)
	_hands()

func tick(dt: float, wish: Vector3) -> void:
	var g := Game.I
	safe = maxf(0, safe - dt)
	roll_cd = maxf(0, roll_cd - dt)
	combo_t -= dt
	shot_cd -= dt
	shot_t += dt
	if shot_t > 0.7: ammo = minf(clip(), ammo + dt * clip() * 0.6)
	if dead > 0:
		dead -= dt
		_animate(dt)
		if dead <= 0: g.respawn()
		return
	if combo_t < 0: combo = 0
	if rock:
		_mine(dt, wish)
		_animate(dt)
		return
	if cheer > 0:
		cheer = 0.0 if wish.length() > 0.2 or swing > 0 or roll > 0 or shot_t < 0.1 else cheer - dt
		_hands()
	var target := wish * SPEED * (1.25 if aloft else 1.0) * (0.45 if g.aiming else 1.0)
	if g.fishing: target = Vector3.ZERO
	if roll > 0:
		roll -= dt
		target = facing * 14.0
		vel = target
	elif swing > 0:
		target *= 0.35
	if wish.length() > 0.1 and roll <= 0 and swing <= 0 and shot_t > 0.4 and not g.fishing:
		var a := lerp_angle(atan2(facing.x, facing.z), atan2(wish.x, wish.z), minf(1, 14 * dt))
		facing = Vector3(sin(a), 0, cos(a))
	if g.lock and roll <= 0 and swing <= 0: facing = (g.lock.position - position) * Vector3(1, 0, 1)
	if g.aiming: facing = Vector3(-sin(g.yaw), 0, -cos(g.yaw))
	facing = facing.normalized() if facing.length() > 0.01 else Vector3.BACK
	vel = vel.lerp(target, minf(1, 13 * dt))
	kb = kb.lerp(Vector3.ZERO, minf(1, 7 * dt))
	var fall: Vector2 = g.world.slope(position.x, position.z)
	sliding = air < 0.05 and g.world.cliff(position.x, position.z)
	if sliding: vel += Vector3(fall.x, 0, fall.y).normalized() * 60 * dt      # landed on a cliff face: down you go
	flying = thrust and fuel > 0 and air > 0.25 and (flying or vy < 4.5) and roll <= 0 and g.world.dun == null
	if flying:
		fuel -= dt
		aloft = true
		vy = minf(vy + (GRAV + 34) * dt, 5.5 * clampf((CEILING - air) * 0.6, 0, 1))
		if int(g.clock * 30) % 2 == 0: g.fx.puff(position + facing * -0.3 + Vector3(0, 0.7, 0), Vector3(randf_range(-0.7, 0.7), -5, randf_range(-0.7, 0.7)), 0.22, 0.4, Color("e8f4ff"))
	elif air < 0.05: fuel = minf(tank(), fuel + dt * 2.2)
	if tank() == INF: fuel = INF
	var to: Vector3 = g.world.move(position, position + (vel + kb) * dt, 0.45, aloft, loose > 0)
	loose -= dt
	pinned = pinned + dt if sliding and Vector2(to.x - position.x, to.z - position.z).length() < dt else 0.0
	if pinned > 0.35: loose = 1.0
	var ground: float = g.world.height(to.x, to.z)
	vy -= GRAV * dt
	to.y = position.y + vy * dt
	if to.y <= ground or (air <= 0.01 and vy <= 0 and to.y - ground < 0.6):
		if vy < -8:
			sqv += vy * 0.42
			g.dust(Vector3(to.x, ground + 0.1, to.z), 9, 3.2)
		to.y = ground
		vy = 0
		aloft = false
	if aloft and ground < -0.55 and to.y < -0.1:      # out of fuel over deep water: back to shore, damp but unharmed
		g.sfx("splash")
		g.burst(Vector3(to.x, 0.2, to.z), Color("bfeaff"), 22, 6)
		to = dry
		ground = to.y
		vel = Vector3.ZERO
		vy = 0
		aloft = false
	air = to.y - ground
	if air < 0.05 and ground > -0.3: dry = to
	position = to
	if swing > 0: _swing(dt)
	elif queued:
		queued = false
		attack()
	_animate(dt)

func jump() -> void:
	if air < 0.05 and roll <= 0 and dead <= 0 and (not sliding or loose > 0):
		vy = 10.5
		position.y += 0.02
		air = 0.02
		sqv += 4.5
		Game.I.dust(position, 5, 2.0)
		Game.I.sfx("jump")

func do_roll(wish: Vector3) -> void:
	if roll > 0 or roll_cd > 0 or dead > 0 or air > 0.5: return
	if wish.length() > 0.1: facing = wish.normalized()
	roll = 0.36
	roll_cd = 0.55
	safe = maxf(safe, 0.42)
	swing = 0
	slash_t = 9
	Game.I.dust(position, 7, 2.6)
	Game.I.sfx("roll")

func attack() -> void:
	if dead > 0 or roll > 0: return
	if swing > 0:
		queued = swing < swing_len * 0.75
		return
	combo = combo % 3 + 1
	swing_len = 0.42 if combo == 3 else 0.28
	swing = swing_len
	struck = false
	slash_t = -0.17 * swing_len
	var aim: Vector3 = Game.I.aim_assist(position, facing)
	if aim != Vector3.ZERO: facing = aim
	kb += facing * (5.0 if combo == 3 else 3.0)
	Game.I.sfx("swing", [1.2, 1.35, 0.85][combo - 1], -4)

func _swing(dt: float) -> void:
	swing -= dt
	if not struck and swing < swing_len * 0.6:
		struck = true
		Game.I.player_strike(combo)
	if swing <= 0:
		combo_t = 0.45
		if combo == 3: combo = 0

func hurt(h: int, from: Vector3) -> bool:
	if safe > 0 or dead > 0: return false
	safe = 1.1
	kb = from * 13
	Game.I.player_hurt(h)
	return true

func _to(i: int, v: Vector3, k: float) -> void:
	pose[i] = pose[i].lerp(v, k)

func _animate(dt: float) -> void:
	var sp := Vector2(vel.x, vel.z).length()
	var run := smoothstep(0.3, 6.5, sp)
	var t := Game.I.clock
	phase += dt * (1.6 + sp * 1.85)
	var s := sin(phase)
	var c := cos(phase)
	var yaw := atan2(facing.x, facing.z)
	var turn := angle_difference(model.rotation.y, yaw)
	model.rotation.y = lerp_angle(model.rotation.y, yaw, 1 - exp(-18 * dt))
	# lean into acceleration, bank into turns
	var acc := (vel - old_vel) / maxf(dt, 0.001)
	old_vel = vel
	var la := Basis(Vector3.UP, model.rotation.y).inverse() * acc
	lean = lean.lerp(Vector3(clampf(la.z * 0.006, -0.35, 0.35), 0, clampf(-la.x * 0.005 - turn * run * 0.35, -0.4, 0.4)), 1 - exp(-9 * dt))
	sqv += (-sq * 320 - sqv * 17) * dt
	sq = clampf(sq + sqv * dt, -0.42, 0.35)
	wobv += (-wob * 210 - wobv * 9 + Vector2(-la.z, la.x) * 0.32 + Vector2(sqv, 0) * 4) * dt
	wob = (wob + wobv * dt).limit_length(0.4)
	# --- walking and standing ---
	var k := 1 - exp(-20 * dt)
	var bob := absf(c) * 0.17 * run
	var breathe := sin(t * 2.1) * (1 - run)
	var hip := Vector3(s * 0.035 * run, 0.61 + bob + breathe * 0.012, 0)
	var hiprot := Vector3(run * 0.3, c * 0.34 * run, s * 0.08 * run) + lean
	var chest := Vector3(run * 0.1 + breathe * 0.02, -c * 0.6 * run + sin(t * 0.7) * 0.05 * (1 - run), -s * 0.09 * run)
	var look := Vector3(-run * 0.34, c * 0.3 * run + sin(t * 0.43) * smoothstep(0.2, 0.9, sin(t * 0.31)) * 0.6 * (1 - run), 0)
	var handl := Vector3(0.46, -0.16 + absf(c) * 0.1 * run, 0.1 + breathe * 0.02 - c * 0.5 * run)
	var handr := Vector3(-0.43, 0.02 + s * 0.05 * run, 0.26 + c * 0.08 * run + breathe * 0.02)
	var aim := Vector3(-0.18, 0.75 + s * 0.12 * run, -0.62)
	var feet := []
	var toes := Vector3.ZERO
	for i in 2:
		var ph := phase + i * PI
		feet.append(Vector3(0.17 - i * 0.34, maxf(0, sin(ph)) * 0.42 * run, -cos(ph) * 0.6 * run + 0.02))
		toes[i] = cos(ph - 0.3) * (0.95 if cos(ph - 0.3) > 0 else 0.4) * run
	var side := int(phase / PI) % 2
	if side != step_side and run > 0.5 and air < 0.05 and roll <= 0:
		step_side = side
		Game.I.dust(position - facing * 0.2, 2, 1.0)
	if swing <= 0 and not Game.I.fishing and Game.I.lock:      # guard up while locked on
		chest.y -= 0.35 * (1 - run)
		handr = Vector3(-0.42, 0.02, 0.36)
		aim = Vector3(0.1, 0.8, 0.5)
	if air > 0.12:
		var fall := clampf(-vy / 9.0, -1, 1)
		hiprot = Vector3(0.12 - fall * 0.1, 0, 0) + lean
		chest = Vector3(-0.08 - fall * 0.12, 0, 0)
		look = Vector3(0.25 * fall, 0, 0)
		feet = [Vector3(0.18, 0.3 - fall * 0.16, 0.3), Vector3(-0.18, 0.18 - fall * 0.1, -0.34)]
		toes = Vector3(0.1, 0.9, 0)
		handl = Vector3(0.62, 0.3 + fall * 0.3 + sin(t * 24) * 0.05 * maxf(fall, 0), 0.05)
		aim = Vector3(-0.5, 0.8, -0.2)
		handr = Vector3(-0.6, 0.2 + fall * 0.2, 0.15)
	if Game.I.fishing:
		handr = Vector3(-0.16, 0.0, 0.46)
		handl = Vector3(0.08, -0.08, 0.36)
		aim = Vector3(0, 0.45, 0.9)
	if flying:
		var sway := sin(t * 5) * 0.06
		hiprot = Vector3(0.12 + run * 0.6, 0, sway) + lean
		chest = Vector3(-0.05, 0, 0)
		look = Vector3(-run * 0.5, 0, 0)
		feet = [Vector3(0.18, 0.12 + sway, -0.12 - run * 0.4), Vector3(-0.18, 0.2 - sway, -0.2 - run * 0.4)]
		toes = Vector3(0.8, 0.8, 0)
		handl = Vector3(0.6, -0.1, -0.1)
		handr = Vector3(-0.6, -0.05, -0.05)
	if gun and swing <= 0 and roll <= 0 and dead <= 0 and not Game.I.fishing:
		if shot_t < 0.6 or Game.I.lock:      # arm out, kicking up with each shot
			var kick := exp(-shot_t * 14)
			chest = Vector3(0.02, 0.35 + c * 0.1 * run, 0)
			look = Vector3(-run * 0.2, -0.35, 0)
			handr = Vector3(-0.2, 0.36 + kick * 0.1, 0.62 - kick * 0.16)
			aim = Vector3(-0.12, 0.02 + kick * 0.55, 1)
			k = 1 - exp(-45 * dt)
		else: aim = Vector3(-0.1, -0.75, 0.55)
	jets.visible = flying
	if flying: jets.scale = Vector3(1, randf_range(0.8, 1.35), 1)
	if flying and not roar.playing: roar.play()
	roar.volume_db = move_toward(roar.volume_db, -9.0 if flying else -60.0, dt * (400 if flying else 160))
	if roar.volume_db <= -59: roar.stop()
	model.position = Vector3.ZERO
	var spin := 0.0
	if rock:      # a hop with every swing of the pick, and a backflip into every fourth
		k = 1 - exp(-45 * dt)
		var big := blows % 4 == 3
		var up := smoothstep(0.0, 0.46, beat)
		var hit := pow(clampf((beat - 0.48) / 0.12, 0, 1), 2)
		var back := smoothstep(0.76, 1.0, beat)
		var b := lerpf(lerpf(lerpf(0.8, -1.2, up), 1.95, hit), 0.8, back)
		var hop := sin(clampf(beat / 0.6, 0, 1) * PI)
		chest = Vector3(lerpf(lerpf(lerpf(0.15, -0.5, up), 0.7, hit), 0.15, back), sin(phase) * 0.05, 0)
		hiprot = Vector3(chest.x * 0.4, 0, 0)
		look = Vector3(-chest.x * 0.7, 0, sin(beat * TAU) * 0.16)
		aim = Vector3(0, cos(b), sin(b))
		handr = Vector3(-0.07, 0.28 + cos(b * 0.75) * 0.42, 0.18 + sin(b * 0.75) * 0.46)
		handl = handr + aim * 0.2 + Vector3(0.1, 0, 0)
		model.position.y = hop * (1.0 if big else 0.24)
		if big and beat < 0.6:
			spin = -TAU * smoothstep(0.06, 0.52, beat)
			feet = [Vector3(0.36, 0.35 * hop, 0.1), Vector3(-0.36, 0.35 * hop, 0.1)]
		elif run < 0.2: feet = [Vector3(0.24, 0.16 * hop, 0.12), Vector3(-0.24, 0.3 * hop, -0.22)]
	elif cheer > 0:
		k = 1 - exp(-50 * dt)
		var a := cheer * 20
		model.position.y = absf(sin(cheer / 0.95 * TAU)) * 0.4
		chest = Vector3(-0.15, 0, 0)
		look = Vector3(-0.3, 0, sin(cheer * 14) * 0.2)
		aim = Vector3(0, cos(a), sin(a))
		handr = Vector3(-0.42, 0.75, 0.25)
		handl = Vector3(0.5, 0.85, 0.05)
	if swing > 0:
		k = 1 - exp(-48 * dt)
		var p := 1.0 - swing / swing_len
		var e := 1 - pow(1 - clampf((p - 0.2) / 0.42, 0, 1), 2.6)
		var over := sin(clampf((p - 0.5) / 0.5, 0, 1) * PI) * 0.12
		if combo == 3:
			var b := lerpf(-2.5, 1.75, e) + over
			chest = Vector3(lerpf(-0.55, 0.75, e), 0, 0)
			hiprot = Vector3(lerpf(-0.25, 0.4, e), 0, 0)
			look = Vector3(lerpf(0.3, -0.5, e), 0, 0)
			aim = Vector3(0, cos(b), sin(b))
			handr = Vector3(-0.06, 0.3 + cos(b * 0.75) * 0.45, 0.16 + sin(b * 0.75) * 0.5)
			handl = handr + aim * 0.22 + Vector3(0.08, 0, 0)
			model.position.y = sin(clampf(p / 0.6, 0, 1) * PI) * 0.75
			feet = [Vector3(0.24, 0, 0.42 * e - 0.1), Vector3(-0.24, 0, -0.42)]
			hip.y -= 0.16 * e
		else:
			var sg := 1.0 if combo == 1 else -1.0
			var a := (lerpf(-2.0, 1.75, e) + over) * sg
			var ax := (lerpf(-2.9, 2.35, e) + over * 2) * sg
			chest = Vector3(0.18, lerpf(-0.75, 0.7, e) * sg, 0.1 * sg)
			hiprot = Vector3(0.12, lerpf(-0.4, 0.45, e) * sg, 0) + lean
			look = Vector3(-0.15, -chest.y * 0.85, 0)
			handr = Vector3(sin(a) * 0.52 - 0.08, 0.2 - 0.12 * sg * (e - 0.5), cos(a) * 0.4 + 0.16)
			aim = Vector3(sin(ax), 0.12 - 0.3 * sg * (e - 0.5), cos(ax))
			handl = Vector3(0.5, 0.05, -0.3 * sg * (e * 2 - 1))
			feet = [Vector3(0.22, 0, 0.32 * sg * (e * 2 - 1)), Vector3(-0.22, 0, -0.32 * sg * (e * 2 - 1))]
			hip.y -= 0.09
	if roll > 0:
		k = 1 - exp(-40 * dt)
		var q := 1 - roll / 0.36
		spin = (1 - pow(1 - q, 1.5)) * TAU
		hip = Vector3(0, 0.52, 0)
		hiprot = Vector3(0.5, 0, 0)
		chest = Vector3(0.75, 0, 0)
		look = Vector3(0.6, 0, 0)
		feet = [Vector3(0.16, 0.24, 0.3), Vector3(-0.16, 0.24, 0.3)]
		handl = Vector3(0.24, -0.12, 0.42)
		handr = Vector3(-0.24, -0.12, 0.42)
		aim = Vector3(0.9, 0.2, 0.3)
	if dead > 0:
		var q := clampf((2.6 - dead) / 0.5, 0, 1)
		spin = -(PI / 2) * (q * q) * (1 - 0.12 * sin(clampf((2.6 - dead - 0.5) * 6, 0, PI)))
		handl = Vector3(0.75, 0.3, -0.1)
		handr = Vector3(-0.75, 0.25, -0.1)
		feet = [Vector3(0.32, 0.05, 0.1), Vector3(-0.32, 0.05, 0.1)]
		aim = Vector3(-0.9, 0.5, 0)
	_to(HIP, hip, k)
	_to(HIPROT, hiprot, k)
	_to(CHEST, chest, k)
	_to(HEAD, look, 1 - exp(-12 * dt))
	_to(HANDL, handl, k)
	_to(HANDR, handr, k)
	_to(AIM, aim, k)
	_to(FOOTL, feet[0], 1 - exp(-30 * dt))
	_to(FOOTR, feet[1], 1 - exp(-30 * dt))
	_to(TOES, toes, k)
	# feet find the slope: each one takes the height of the ground under it, and the hips sink so the lower one reaches
	var lift := Vector2.ZERO
	if air < 0.05 and roll <= 0 and dead <= 0 and position.x < 200:
		for i in 2:
			var under := position + Basis(Vector3.UP, model.rotation.y) * (pose[FOOTL + i] * FOOT)
			lift[i] = clampf(Game.I.world.height(under.x, under.z) - position.y, -0.4, 0.4)
	slope = slope.lerp(lift, 1 - exp(-18 * dt))
	# --- put the pieces where the pose says ---
	var body := Transform3D(Basis.from_euler(pose[HIPROT]), pose[HIP] + Vector3(0, (LEGS if roll <= 0 else 0.1) + minf(0, minf(slope.x, slope.y)) * 0.8, 0))
	var ribs := body * Transform3D(Basis.from_euler(pose[CHEST]), Vector3(0, 0.12, 0))
	parts.hips.transform = body
	parts.chest.transform = ribs
	parts.head.transform = ribs * Transform3D(Basis.from_euler(pose[HEAD] + Vector3(wob.x, 0, wob.y)), Vector3(0, 0.575, 0.0))
	for i in 2:
		var q := "L" if i == 0 else "R"
		var x := 1.0 - i * 2.0
		var hand := ribs * (pose[HANDL + i] * HAND)
		_limb(parts["arm" + q], parts["hand" + q], ribs * Vector3(x * 0.27, 0.43, 0), hand, 0.35, 0.35, ribs.basis * Vector3(x * 0.7, -0.4, -0.8))
		var foot := pose[FOOTL + i] * FOOT + Vector3(0, 0.11 + slope[i], 0)
		_limb(parts["leg" + q], parts["shin" + q], body * Vector3(x * 0.1, -0.04, 0), foot, 0.42, 0.41, Vector3(x * 0.15, 0, 1))
		parts["foot" + q].transform = Transform3D(Basis.from_euler(Vector3(pose[TOES][i], x * 0.14, 0)), parts["shin" + q].transform * Vector3(0, -0.41, 0))
	var grip: Vector3 = parts.handR.transform * Vector3(0, -0.35, 0.02)
	var fwd := (ribs.basis * pose[AIM]).normalized()
	var ref := ribs.basis.x if absf(fwd.dot(ribs.basis.x)) < 0.9 else ribs.basis.y
	var rx := ref.cross(fwd).normalized()
	if weapon: weapon.transform = Transform3D(Basis(rx, fwd.cross(rx), fwd), grip)
	# these two have a right way up, whichever way they swing
	var flat := (ribs.basis.x - fwd * fwd.dot(ribs.basis.x)).normalized()
	pick.transform = Transform3D(Basis(flat, fwd.cross(flat), fwd), grip)
	if pistol: pistol.transform = pick.transform
	model.rotation.x = spin
	if roll > 0 or dead > 0 or spin != 0:       # tumble about the belly, not the feet
		var piv := 0.7 if roll > 0 else (0.18 if dead > 0 else 1.0)
		var off := Vector3(0, piv, 0) - Basis.from_euler(Vector3(spin, model.rotation.y, 0)) * Vector3(0, piv, 0)
		model.position += off
	model.scale = Vector3(1 - sq * 0.55, 1 + sq, 1 - sq * 0.55)
	# hurt or guarded: a soft pulse instead of blinking in and out
	var fl := (0.5 + 0.5 * sin(t * 26)) * 0.09 if safe > 0 and roll <= 0 and dead <= 0 else 0.0
	if fl > 0 or lit:
		for n: MeshInstance3D in parts.values(): n.set_instance_shader_parameter("flash", fl)
		lit = fl > 0
	_slash(dt)

## Two-bone reach: bends towards pole. Pieces hang along their -Y.
func _limb(up: Node3D, low: Node3D, a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> void:
	var d := b - a
	var l := clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	d = d.normalized() if d.length() > 0.001 else Vector3.DOWN
	pole = (pole - d * pole.dot(d)).normalized()
	var m := (l1 * l1 - l2 * l2 + l * l) / (2 * l)
	var j := a + d * m + pole * sqrt(maxf(0, l1 * l1 - m * m))
	up.transform = Transform3D(_hang(j - a, pole), a)
	low.transform = Transform3D(_hang(a + d * l - j, pole), j)

func _hang(d: Vector3, z: Vector3) -> Basis:
	var y := -d.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, x.cross(y))

func _slash(dt: float) -> void:
	slash_t += dt
	var go := slash_t / 0.13
	slash.visible = go > 0 and go < 1.9 and swing_len > 0
	if not slash.visible: return
	slash.material_override.set_shader_parameter("go", minf(go, 1.0) + maxf(0, go - 1.0) * 0.66)
	slash.material_override.set_shader_parameter("tint", Art.BEAM[maxi(weapon_tier, 0)])
	var yaw := atan2(facing.x, facing.z)
	var last := combo if combo > 0 else 3
	match last:
		1: slash.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, 0.16)
		2: slash.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI - 0.16)
		3: slash.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -PI / 2) * Basis(Vector3.UP, -0.5)
	slash.position = Vector3(0, 0.95 if last < 3 else 1.1, 0)
	slash.scale = Vector3.ONE * (0.85 + minf(go, 1) * 0.12 + (0.12 if last == 3 else 0.0) + weapon_tier * 0.03)
