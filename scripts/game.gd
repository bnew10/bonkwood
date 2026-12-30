class_name Game extends Node
## Owns the save, the entities and every rule that involves more than one of them.

static var I: Game
const SAVE := "user://save.json"
const FRESH := {"xp": {}, "items": {"orb": 0}, "weapon": 0, "pistol": 0, "hearts": 4, "hp": 8, "quest": 0, "gone": [], "party": [], "active": 0, "time": 0.0, "job": {}, "offers": [], "jobs": 0}

var S := {}
var mode := "title"          # title, play, ui
var world: World
var player: Player
var pet: Critter
var pet_down := 0.0
var critters: Array[Critter] = []
var respawns := []           # [zone, seconds]
var lock: Critter
var last_foe: Critter        # whoever the player hit last: the companion piles on
var ui: UI
var view: SubViewport
var cam: Camera3D
var yaw := PI
var pitch := 0.42
var mouse := Vector2.ZERO
var shaking := 0.0
var freeze := 0.0
var block := 0.0             # swallows the button press that closed a menu
var pickups := []
var orbs := []
var rings := []
var npcs := []
var spots := []
var fishing := {}
var prompt := {}
var boss: Critter
var save_t := 0.0
var clock := 0.0
var sounds := {}
var voices: Array[AudioStreamPlayer] = []
var voice := 0
var decks: Array[AudioStreamPlayer] = []     # two music players, so one can fade under the other
var deck := 0
var tune := ""
var turn := 0
var fader: Tween
var special_cd := 0.0
var bolts := []
var shots := []           # pistol bolts in the air
var sun: DirectionalLight3D
var env: Environment
var lantern: OmniLight3D
var fx: Fx
var focus := Vector3.ZERO     # what the camera is looking at, smoothed
var arm := 7.0                # how far back it sits, smoothed
var talk := 0.0               # 0 play camera, 1 conversation close-up
var talk_to := {}
var lens := CameraAttributesPractical.new()
var aiming := false          # the aim button is held with a ranged weapon out
var scope := 0.0             # 0 behind the hero, 1 looking down the scope
var tilt := 0.0              # up and down, while aiming
var sighted: Critter         # under the crosshair
var zoom := 0.0               # momentary lens kick
var pad := true              # last input came from a gamepad
var ghosts := []             # [action, event] a controller layout may type by itself: every key but letters, and mouse buttons
var ghosts_on := true
var conf := {"camera": 5, "move": 5, "invert": 0}      # settings: stick sensitivities 1 to 10, camera up/down flipped
const SETTINGS := "user://settings.cfg"

func _ready() -> void:
	I = self
	get_tree().auto_accept_quit = false
	_bind()
	Art.setup()
	_audio()
	var box := SubViewportContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/paint.gdshader")
	box.material = paint
	add_child(box)
	view = SubViewport.new()
	view.audio_listener_enable_3d = false
	view.msaa_3d = Viewport.MSAA_2X
	view.scaling_3d_scale = 0.9      # holds 90 fps in the forest on the Deck; the HUD stays full size
	box.add_child(view)
	_light()
	world = World.new()
	view.add_child(world)
	world.setup()
	player = Player.new()
	view.add_child(player)
	player.setup()
	fx = Fx.new()
	view.add_child(fx)
	fx.setup()
	cam = Camera3D.new()
	cam.fov = 58
	cam.far = 420
	cam.near = 0.15
	lens.dof_blur_amount = 0.06
	cam.attributes = lens
	view.add_child(cam)
	# one speck of each effect always in view: a shader compiled mid-fight is a visible hitch on the Deck
	_make_star()
	for q in [[Art.hoop(), Art.shader("shock")], [Art.eye_mesh, Art.glow(Color.WHITE, 2.4)], [star, null], [QuadMesh.new(), Art.shader("beam")]]:
		var n := MeshInstance3D.new()
		n.mesh = q[0]
		n.material_override = q[1]
		n.position.z = -2
		n.scale = Vector3.ONE * 0.0001
		cam.add_child(n)
	_people()
	ui = UI.new()
	add_child(ui)
	ui.setup()
	S = FRESH.duplicate(true)
	player.position = Vector3(0, world.height(0, 2), 2)
	player.set_weapon(0)
	player.set_pistol(0)
	to_title()

func _bind() -> void:
	var b := {
		"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN],
		"jump": [KEY_SPACE, JOY_BUTTON_A], "interact": [KEY_E, JOY_BUTTON_A], "roll": [KEY_SHIFT, JOY_BUTTON_B],
		"attack": [KEY_J, JOY_BUTTON_X], "orb": [KEY_Q, JOY_BUTTON_RIGHT_SHOULDER], "lock": [KEY_TAB, JOY_BUTTON_LEFT_SHOULDER], "swap": [KEY_X, JOY_BUTTON_Y],
		"eat": [KEY_F, JOY_BUTTON_DPAD_UP], "prev": [KEY_Z, JOY_BUTTON_DPAD_LEFT], "next": [KEY_C, JOY_BUTTON_DPAD_RIGHT], "special": [KEY_R, JOY_BUTTON_DPAD_DOWN], "menu": [KEY_ESCAPE, JOY_BUTTON_START]}
	for a: String in b:
		InputMap.add_action(a, 0.3)
		for code: int in b[a]:
			if code < 32:
				var j := InputEventJoypadButton.new()
				j.button_index = code as JoyButton
				j.device = -1
				InputMap.action_add_event(a, j)
			else:
				var k := InputEventKey.new()
				k.physical_keycode = code as Key
				InputMap.action_add_event(a, k)
	for ax in [["left", JOY_AXIS_LEFT_X, -1], ["right", JOY_AXIS_LEFT_X, 1], ["up", JOY_AXIS_LEFT_Y, -1], ["down", JOY_AXIS_LEFT_Y, 1], ["attack", JOY_AXIS_TRIGGER_RIGHT, 1], ["aim", JOY_AXIS_TRIGGER_LEFT, 1],
			["cam_l", JOY_AXIS_RIGHT_X, -1], ["cam_r", JOY_AXIS_RIGHT_X, 1], ["cam_u", JOY_AXIS_RIGHT_Y, -1], ["cam_d", JOY_AXIS_RIGHT_Y, 1]]:
		if not InputMap.has_action(ax[0]): InputMap.add_action(ax[0], 0.15)
		var m := InputEventJoypadMotion.new()
		m.axis = ax[1]
		m.axis_value = ax[2]
		m.device = -1
		InputMap.action_add_event(ax[0], m)
	# menus: Godot's defaults do not cover the pad's confirm and back buttons on every version
	for u in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var j := InputEventJoypadButton.new()
		j.button_index = u[1]
		j.device = -1
		if not InputMap.action_has_event(u[0], j): InputMap.action_add_event(u[0], j)
	for mb in [["attack", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		var e := InputEventMouseButton.new()
		e.button_index = mb[1]
		InputMap.action_add_event(mb[0], e)
	# menus move one step per press (UI._nav), not by Godot's repeating focus keys
	for d in [["up", JOY_BUTTON_DPAD_UP], ["down", JOY_BUTTON_DPAD_DOWN], ["left", JOY_BUTTON_DPAD_LEFT], ["right", JOY_BUTTON_DPAD_RIGHT]]:
		InputMap.action_erase_events("ui_" + d[0])
		InputMap.add_action("nav_" + d[0], 0.3)
		for e in InputMap.action_get_events(d[0]): InputMap.action_add_event("nav_" + d[0], e)
		var j := InputEventJoypadButton.new()
		j.button_index = d[1]
		j.device = -1
		InputMap.action_add_event("nav_" + d[0], j)
	for a in InputMap.get_actions():
		for e in InputMap.action_get_events(a):
			if e is InputEventMouseButton or (e is InputEventKey and not _letter(e)): ghosts.append([a, e])
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		for k: String in conf: conf[k] = clampi(int(cf.get_value("controls", k, conf[k])), 0 if k == "invert" else 1, 10)

func _letter(e: InputEventKey) -> bool:
	var k := e.physical_keycode if e.physical_keycode else e.keycode
	return k >= KEY_A and k <= KEY_Z

## Steam's controller layouts can type a key alongside each button (Enter for A, arrows for the D-pad).
## So once a gamepad is used, those keys do nothing until a letter key shows there is a real keyboard.
func _use_pad(on: bool) -> void:
	pad = on
	if ghosts_on != on: return
	ghosts_on = not on
	for x in ghosts:
		if on: InputMap.action_erase_event(x[0], x[1])
		else: InputMap.action_add_event(x[0], x[1])

func _audio() -> void:
	for n in ["swing", "bonk", "bigbonk", "chop", "clink", "coin", "pickup", "hurt", "jump", "roll", "throw", "wobble", "caught", "escape", "levelup", "alert", "blip", "select", "slam", "splash", "eat", "death", "fanfare", "zap"]: sounds[n] = load("res://audio/%s.wav" % n)
	for n in ["music_world", "music_calm", "music_dungeon", "music_boss"]:
		sounds[n] = load("res://audio/%s.ogg" % n)
		sounds[n].loop = n in ["music_dungeon", "music_boss"]
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		voices.append(p)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.finished.connect(func(): if tune == "music_world": _start_music(["music_world", "music_calm"][turn % 2]))
		add_child(p)
		decks.append(p)

func sfx(n: String, pitch_ := 1.0, db := 0.0) -> void:
	voice = (voice + 1) % voices.size()
	voices[voice].stream = sounds[n]
	voices[voice].pitch_scale = pitch_ * randf_range(0.96, 1.04)
	voices[voice].volume_db = db - 5
	voices[voice].play()

## Crossfades. Out in the world the folk tune and the quiet piano take turns.
func play_music(n: String) -> void:
	if n == tune: return
	tune = n
	_start_music("music_calm" if n == "music_world" and mode == "title" else n)

func _start_music(n: String) -> void:
	turn = 1 if n == "music_world" else 0
	var old := decks[deck]
	deck = 1 - deck
	var p := decks[deck]
	if fader: fader.kill()
	if old.playing:
		fader = create_tween()
		fader.tween_property(old, "volume_db", -50.0, 1.4).set_ease(Tween.EASE_IN)
		fader.tween_callback(old.stop)
	p.stream = sounds[n]
	p.volume_db = -9.0
	p.play()

func _light() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-31, 38, 0)
	sun.light_color = Color("ffd6a6")
	sun.light_energy = 2.7
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.24
	sun.directional_shadow_max_distance = 44
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	view.add_child(sun)
	var e := Environment.new()
	env = e
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = Art.shader("sky")
	e.sky.sky_material.set_shader_parameter("noise_tex", load("res://textures/noise.png"))
	e.sky.process_mode = Sky.PROCESS_MODE_QUALITY      # the clouds move, the light they give need not
	e.sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX      # rolls sunlit colours off gently instead of clipping them
	e.tonemap_exposure = 0.98
	e.tonemap_agx_contrast = 1.32
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 1.1
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.08
	e.adjustment_contrast = 1.12
	var grade := Gradient.new()      # cool shadows, warm lights
	grade.offsets = PackedFloat32Array([0.0, 0.3, 0.75, 1.0])
	grade.colors = PackedColorArray([Color(0.0, 0.008, 0.008), Color(0.28, 0.297, 0.285), Color(0.77, 0.75, 0.725), Color(1.0, 0.99, 0.965)])
	var gt := GradientTexture1D.new()
	gt.gradient = grade
	e.adjustment_color_correction = gt
	e.fog_enabled = true
	e.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = e
	view.add_child(we)
	lantern = OmniLight3D.new()
	lantern.omni_range = 11
	lantern.light_energy = 1.6
	lantern.light_color = Color("ffd9a8")
	lantern.shadow_enabled = true
	view.add_child(lantern)
	set_indoors(false)

func set_indoors(on: bool) -> void:
	env.background_mode = Environment.BG_COLOR if on else Environment.BG_SKY
	env.background_color = Color("07050d")
	env.fog_light_color = Color("0b0814") if on else Color("e2c964")      # far things melt into gold
	env.fog_density = 0.012 if on else 0.0036
	env.fog_sun_scatter = 0.0 if on else 0.25
	env.fog_aerial_perspective = 0.0 if on else 0.35
	env.ambient_light_color = Color("8f86d8") if on else Color("c3cfc6")
	env.ambient_light_energy = 0.6 if on else 1.05
	sun.visible = not on
	lantern.visible = on
	RenderingServer.global_shader_parameter_set("outdoors", 0.0 if on else 1.0)
	if world: world.visible = not on

func _people() -> void:
	for d in [["Old Man Bonkley", Vector2(0, -6.5), Color("7a48c8"), "wizard", _talk_elder], ["Smitty the Smith", Vector2(9.6, -1.2), Color("c86a3a"), "smith", _talk_smith], ["Penny Pockets", Vector2(-10.2, -2.5), Color("2fae7a"), "shop", _talk_shop]]:
		var n := Art.person(d[2], d[3])
		var p: Vector2 = d[1]
		n.position = Vector3(p.x, world.height(p.x, p.y), p.y)
		n.rotation.y = atan2(-p.x, 2 - p.y)
		view.add_child(n)
		world.add_prop("block", p.x, p.y, 0.6)
		npcs.append({"name": d[0], "node": n, "pos": n.position, "talk": d[4]})
	# fishing spots: walk outward from the middle of the lake until it gets shallow
	for i in 7:
		var dir := Vector2.from_angle(i * TAU / 7 + 0.4)
		var r := 5.0
		while world.height(World.LAKE.x + dir.x * r, World.LAKE.y + dir.y * r) < -0.7 and r < 22: r += 0.5
		var c: Vector2 = World.LAKE + dir * (r - 2.0)
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.7
		tm.outer_radius = 0.85
		tm.rings = 12
		tm.ring_segments = 3
		mi.mesh = tm
		mi.material_override = Art.glow(Color(1, 1, 1, 0.8))
		mi.position = Vector3(c.x, 0.06, c.y)
		view.add_child(mi)
		spots.append(mi)

# --- save -----------------------------------------------------------------

func has_save() -> bool:
	return FileAccess.file_exists(SAVE)

func save_game() -> void:
	if mode == "title": return
	var feet := player.dry if player.aloft else player.position      # never save someone hovering over deep water
	var here := Vector2(feet.x, feet.z)
	if world.dun: here = outside(world.dun.id)      # dungeons restart from their door
	S.pos = [here.x, here.y]
	# write aside then rename, so a crash or a dead battery cannot leave half a save
	var f := FileAccess.open(SAVE + ".tmp", FileAccess.WRITE)
	if f == null:
		ui.toast("Could not save!", Color("ff5148"))
		return
	f.store_string(JSON.stringify(S))
	f.close()
	if DirAccess.rename_absolute(SAVE + ".tmp", SAVE) != OK: ui.toast("Could not save!", Color("ff5148"))
	save_t = 0

func load_game() -> bool:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary: return false
	S = FRESH.duplicate(true)
	S.merge(d, true)
	for k in ["weapon", "pistol", "hearts", "hp", "quest", "active"]: S[k] = int(S[k])
	for k in S.items: S.items[k] = int(S.items[k])
	return true

func new_game() -> void:
	if has_save(): DirAccess.rename_absolute(SAVE, SAVE + ".old")   # keeps the previous adventure recoverable
	S = FRESH.duplicate(true)
	begin()

func continue_game() -> void:
	if load_game(): begin()
	else: ui.menu("Hmm.", "That save could not be read. It has been left where it is.", [["Back", true, to_title]], to_title)

func to_title() -> void:
	leave_dungeon()
	mode = "title"
	player.rest()
	aiming = false
	scope = 0
	_show_hero()
	player.position = Vector3(0, world.height(0, 2), 2)
	player.facing = Vector3(-0.12, 0, 1)
	player.vel = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	play_music("music_world")
	ui.title()

func begin() -> void:
	leave_dungeon()
	for c in critters: c.queue_free()
	critters.clear()
	respawns.clear()
	for l in [pickups, orbs, rings, bolts]:
		for o in l: o.node.queue_free()
		l.clear()
	boss = null
	lock = null
	last_foe = null
	fishing = {}
	player.rest()
	for p in world.props:
		if p.id != "" : _set_chest(p, p.id in S.gone)
	for z in Data.ZONES.size():
		for i in Data.ZONES[z][6]: spawn_zone(z)
	for g: String in Data.GUARDIANS:
		if not g in S.gone:
			var d: Dictionary = Data.GUARDIANS[g]
			var c := spawn(d.sp, d.lvl, d.pos, 1)
			c.gid = g
			c.title = d.name
	if S.quest < 4: spawn_king()
	world.gate.solid = true
	world.gate.node.position.y = world.gate.pos.y
	for b in world.gate_blocks: b.solid = true
	if S.quest >= 3: world.open_gate()
	var at: Array = S.get("pos", [0, 2])
	player.position = Vector3(at[0], world.height(at[0], at[1]), at[1])
	if Vector2(at[0], at[1]).distance_to(World.ARENA) < 22 or world.height(at[0], at[1]) < -0.3: player.position = Vector3(0, world.height(0, 2), 2)
	player.dead = 0
	player.facing = Vector3.FORWARD
	player.set_weapon(S.weapon)
	player.set_pistol(S.pistol)
	yaw = 0.0
	call_pet()
	resume()
	if S.quest == 0: ui.toast("Welcome to Bonkwood!", Color("ffd23e"))

func resume() -> void:
	mode = "play"
	block = 0.15
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and mode == "play" and ui:
		save_game()

# --- stats ----------------------------------------------------------------

func lv(skill: String) -> int:
	return Data.level(S.xp.get(skill, 0))

func gain(skill: String, amt: int) -> void:
	var before := lv(skill)
	S.xp[skill] = S.xp.get(skill, 0) + amt
	ui.xp_drop(skill, amt)
	if lv(skill) > before:
		sfx("levelup")
		ui.banner("LEVEL UP!", "%s is now level %d" % [skill, lv(skill)], Data.SKILL_COL[skill])
		burst(player.position + Vector3(0, 1.5, 0), Data.SKILL_COL[skill], 30, 8)
		save_game()

func item(id: String) -> int:
	return S.items.get(id, 0)

func give(id: String, n: int) -> void:
	S.items[id] = item(id) + n
	if n > 0: job_event("gather", id, n)
	if n > 0 and id != "coin": ui.toast("+%d %s" % [n, Data.ITEMS[id]], Data.ITEM_COL[id])

func can_pay(cost: Dictionary) -> bool:
	for k: String in cost:
		if item(k) < cost[k]: return false
	return true

func pay(cost: Dictionary) -> void:
	for k: String in cost: S.items[k] -= cost[k]

func cost_text(cost: Dictionary) -> String:
	var out := []
	for k: String in cost: out.append("%s %d/%d" % [Data.ITEMS[k], item(k), cost[k]])
	return ",  ".join(out)

# --- spawning -------------------------------------------------------------

func spawn(sp: String, lvl: int, at: Vector2, rank := 0) -> Critter:
	var c := Critter.make(sp, lvl, rank)
	c.home = Vector3(at.x, world.height(at.x, at.y), at.y)
	c.position = c.home
	view.add_child(c)
	c.model.rotation.y = randf() * TAU
	critters.append(c)
	return c

func spawn_zone(z: int) -> void:
	var d: Array = Data.ZONES[z]
	for i in 40:
		var p: Vector2 = d[0] + Vector2.from_angle(randf() * TAU) * randf_range(d[1], d[2])
		var h := world.height(p.x, p.y)
		var v := Vector3(p.x, h, p.y)
		if h < (-0.3 if Data.SPECIES[d[3]].el == "water" else 0.9) or p.length() < 18 or p.length() > 90: continue
		if p.distance_to(World.ARENA) < 22 or world.move(v, v, 0.8, true).distance_to(v) > 0.01: continue
		if mode == "play" and v.distance_to(player.position) < 22: continue
		var c := spawn(d[3], randi_range(d[4], d[5]), p)
		c.zone = z
		return
	respawns.append([z, 10.0])

func spawn_king() -> void:
	boss = spawn("King Bonk", 20, World.ARENA, 2)

## Shards plus hot sparks. Everything that breaks, lands or pops goes through here.
func burst(pos: Vector3, col: Color, n: int, force: float) -> void:
	for hot in 2:
		var p := CPUParticles3D.new()
		p.mesh = _bit(hot == 1)
		p.amount = maxi(3, n / 2 if hot else n)
		p.one_shot = true
		p.explosiveness = 1.0
		p.lifetime = 0.4 if hot else 0.75
		p.direction = Vector3.UP
		p.spread = 82
		p.initial_velocity_min = force * (0.9 if hot else 0.4)
		p.initial_velocity_max = force * (1.9 if hot else 1.15)
		p.gravity = Vector3(0, -7 if hot else -19, 0)
		p.damping_min = 3 if hot else 0
		p.damping_max = 7 if hot else 1
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.4
		p.scale_amount_curve = _fade()
		if hot: p.particle_flag_align_y = true
		else:
			p.angle_max = 360
			p.angular_velocity_max = 500
			p.particle_flag_rotate_y = true
		p.color = col.lerp(Color(1, 0.85, 0.5), 0.6) if hot else col
		p.position = pos
		view.add_child(p)
		p.emitting = true
		p.finished.connect(p.queue_free)

## Comic-book impact star where a blow lands: snaps open, spins a little, gone in a blink.
var star: ArrayMesh
func _make_star() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 2:
		for i in 16:
			for k in [0, i, i + 1]:
				var r: float = (1.0 if k % 2 == 0 else 0.42) * (1.0 - layer * 0.35) * (0.8 + 0.2 * sin(k % 16 * 2.4))
				st.set_color(Color("ff9a2e") if layer == 0 else Color("fffbe0"))
				st.add_vertex(Vector3(0, 0, layer * 0.02) if k == 0 and i > 0 else Vector3(cos(k * TAU / 16) * r, sin(k * TAU / 16) * r, layer * 0.02))
	star = st.commit()
	var m := Art.glow(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.no_depth_test = true
	star.surface_set_material(0, m)

func pow_star(pos: Vector3, size: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = star
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(mi)
	mi.global_transform = Transform3D(cam.global_basis * Basis(Vector3.BACK, randf() * TAU), pos)
	mi.scale = Vector3.ONE * size * 0.35
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * size, 0.05).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.11).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)

## The broken tree goes over the way it was hit and crashes down. The game has already moved on.
func topple(p: World.Prop) -> void:
	var t: Node3D = p.node.duplicate()
	t.visible = true
	view.add_child(t)
	t.global_transform = p.node.global_transform
	var from := t.basis.orthonormalized()
	var size := t.basis.get_scale()
	var axis := Vector3.UP.cross(p.push).normalized() if p.push.length() > 0.1 else Vector3.RIGHT
	var tw := t.create_tween()
	tw.tween_method(func(a: float): t.basis = (Basis(axis, a) * from).scaled_local(size), 0.0, 1.5, 0.62).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_callback(func():
		shake(0.3)
		sfx("slam", 1.25, -5)
		for i in 4: dust(p.pos + p.push * (1.0 + i * 0.9) + Vector3(0, 0.2, 0), 6, 2.6))
	tw.tween_method(func(a: float): t.basis = (Basis(axis, 1.5 - sin(a * PI) * 0.09) * from).scaled_local(size), 0.0, 1.0, 0.22)
	tw.tween_interval(0.25)
	tw.tween_property(t, "scale", size * 0.01, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	tw.tween_callback(t.queue_free)

var fade_curve: Curve
func _fade() -> Curve:
	if fade_curve == null:
		fade_curve = Curve.new()
		fade_curve.add_point(Vector2(0, 1))
		fade_curve.add_point(Vector2(0.55, 0.85))
		fade_curve.add_point(Vector2(1, 0))
	return fade_curve

var bits := {}
func _bit(hot: bool) -> Mesh:
	if not bits.has(hot):
		var b: PrimitiveMesh = BoxMesh.new() if hot else PrismMesh.new()
		b.set("size", Vector3(0.05, 0.42, 0.05) if hot else Vector3(0.2, 0.2, 0.12))
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		if hot:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(3, 3, 3)
		else: m.roughness = 0.7
		b.material = m
		bits[hot] = b
	return bits[hot]

func dust(pos: Vector3, n: int, force: float) -> void:
	var col := Color("e6d3ae") if world.dun == null else Color("a9a0b8")
	if pos.y < 0.05 and world.dun == null: col = Color("dff6ff")       # splashing through the shallows
	for i in n:
		var a := i * TAU / n + randf()
		fx.puff(pos + Vector3(cos(a), 0, sin(a)) * 0.15 + Vector3(0, 0.08, 0), Vector3(cos(a) * force * randf_range(0.6, 1.3), randf_range(0.3, 0.9), sin(a) * force * randf_range(0.6, 1.3)), randf_range(0.16, 0.34) * (1 + force * 0.12), randf_range(0.35, 0.65), col.darkened(randf() * 0.1))

func poof(pos: Vector3, n: int, force: float) -> void:
	for i in n:
		var d := Vector3(randfn(0, 1), randfn(0.3, 0.8), randfn(0, 1)).normalized()
		fx.puff(pos + d * 0.2, d * force * randf_range(0.8, 2.2), randf_range(0.35, 0.75) * (0.6 + force * 0.15), randf_range(0.45, 0.85), Color("fdf6ea").darkened(randf() * 0.12))

## A soft column of light standing on the ground.
func beam(pos: Vector3, col: Color, high: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.hoop()
	mi.material_override = Art.shader("beam")
	mi.set_instance_shader_parameter("tint", col)
	mi.position = pos
	mi.scale = Vector3(1.1, high, 1.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func floaty(pos: Vector3, text: String, col: Color, size: int) -> void:
	ui.floats.append({"pos": pos + Vector3(randf_range(-0.3, 0.3), 0, 0), "text": text, "col": col, "size": size, "t": 0.0})

func shake(a: float) -> void:
	shaking = maxf(shaking, a)
	zoom = maxf(zoom, a)
	if pad and a > 0.2: Input.start_joy_vibration(0, a * 0.6, a, 0.15)

func drop(kind: String, n: int, pos: Vector3) -> void:
	for i in n:
		var m := Art.pickup(kind)
		m.position = pos + Vector3(0, 0.8, 0)
		view.add_child(m)
		pickups.append({"kind": kind, "node": m, "v": Vector3(randf_range(-3, 3), randf_range(4, 7), randf_range(-3, 3)), "t": 0.0})

## dmg 0 is a harmless show ring for companion moves.
func add_ring(pos: Vector3, maxr: float, dmg: int, delay := 0.0, col := Color("ff8a1f")) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Art.hoop()
	mi.material_override = Art.shader("shock")
	mi.set_instance_shader_parameter("tint", col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3(0, 0.02, 0)
	mi.scale = Vector3.ONE * 0.01
	view.add_child(mi)
	rings.append({"pos": pos, "r": 0.5, "max": maxr, "dmg": dmg, "wait": delay, "node": mi, "hit": dmg == 0})

# --- combat ---------------------------------------------------------------

func aim_assist(from: Vector3, facing: Vector3) -> Vector3:
	if lock: return ((lock.position - from) * Vector3(1, 0, 1)).normalized()
	var best := Vector3.ZERO
	var score := 0.0
	for c in critters:
		var d := (c.position - from) * Vector3(1, 0, 1)
		var l := d.length() - c.radius()
		if l < 4.0 and c.alive():
			var s := (d.normalized().dot(facing) + 1.4) / (1 + l * 0.4) * 2.0
			if s > score:
				score = s
				best = d.normalized()
	for p in world.props:
		if p.maxhp <= 0 or p.dead > 0: continue
		var d := (p.pos - from) * Vector3(1, 0, 1)
		var l := d.length() - p.r
		if l < 2.4 and d.normalized().dot(facing) > 0.0:
			var s := (d.normalized().dot(facing) + 0.6) / (1 + l * 0.5)
			if s > score:
				score = s
				best = d.normalized()
	return best

func player_strike(combo: int) -> void:
	var f := player.facing
	var reach := 2.7 if combo < 3 else 3.3
	var landed := false
	for c in critters.duplicate():
		if not c.alive(): continue
		var d: Vector3 = (c.position - player.position) * Vector3(1, 0, 1)
		if d.length() - c.radius() > reach or d.normalized().dot(f) < (0.15 if d.length() > 1.2 else -1.0): continue
		landed = true
		var w: float = Data.WEAPONS[S.weapon].dmg
		var a: float = w * (1 + (lv("Bonking") - 1) * 0.07) * (1.7 if combo == 3 else 1.0) * randf_range(0.9, 1.1)
		if randf() < 0.08:
			a *= 2
			floaty(c.top() + Vector3(0, 0.8, 0), "BONK!", Color("ffd23e"), 44)
			sfx("bigbonk")
		last_foe = c
		c.hurt(a, (d.normalized() if d.length() > 0.1 else f) * (1.7 if combo == 3 else 1.0))
		pow_star(c.position + Vector3(0, 0.75 * c.size, 0) - f * c.radius() * 0.6, 1.5 if combo == 3 else 0.85)
	if landed:
		sfx("bigbonk" if combo == 3 else "bonk")
		freeze = 0.13 if combo == 3 else 0.055
		shake(0.5 if combo == 3 else 0.18)
		if combo == 3: dust(player.position + f * 1.4, 10, 3.4)
		return
	if world.dun and world.dun.strike(player.position, f):
		freeze = 0.04
		sfx("clink", 1.3)
		return
	var hit: World.Prop
	var near := 99.0
	for p in world.props:
		if p.maxhp <= 0 or p.dead > 0: continue
		var d := (p.pos - player.position) * Vector3(1, 0, 1)
		var l := d.length() - p.r
		if l < 2.0 and l < near and d.normalized().dot(f) > 0.3:
			near = l
			hit = p
	if hit: bonk_prop(hit, combo)
	elif combo == 3: sfx("chop", 0.6, -8)

func bonk_prop(p: World.Prop, combo: int) -> void:
	p.shake = 1.0
	p.push = player.facing
	var top := p.pos + Vector3(0, 2.0, 0)
	if p.skill == "":
		p.dead = 90
		p.node.visible = false
		sfx("clink", 0.7)
		burst(p.pos + Vector3(0, 0.5, 0), Color("e08146"), 12, 5)
		drop("coin", randi_range(1, 4), p.pos)
		if randf() < 0.3: drop("heart", 1, p.pos)
		return
	if lv(p.skill) < p.lvl:
		sfx("clink", 0.6)
		floaty(top, "Needs %s %d" % [p.skill, p.lvl], Color("ff9a9a"), 26)
		return
	if p.skill == "Mining":
		sfx("clink", 0.6)
		floaty(top, "Hold %s to mine" % ("A" if pad else "E"), Color("fff2b0"), 26)
		return
	var a: float = (3.0 + lv(p.skill) * 0.6 + S.weapon * 1.5) * (1.6 if combo == 3 else 1.0)
	p.hp -= a
	freeze = 0.08 if combo == 3 else 0.035
	shake(0.3 if combo == 3 else 0.14)
	pow_star(p.pos + Vector3(0, 1.1, 0) - player.facing * (p.r + 0.15), 1.2 if combo == 3 else 0.7)
	sfx("chop")
	burst(p.pos + Vector3(0, 1.2, 0), Data.ITEM_COL[p.item], 6, 4)
	floaty(top, str(int(a)), Color("fff2b0"), 24)
	if p.hp <= 0: _harvest(p)

## One blow of the pick. Each rings a step higher up the scale; the rock wobbles and the companion bounces along.
func mine_blow(p: World.Prop, n: int) -> void:
	var big := n % 4 == 3
	var a: float = (4.5 + lv("Mining") * 1.2) * (2.0 if big else 1.0)
	p.hp -= a
	p.shake = 1.0
	p.push = player.facing
	freeze = 0.09 if big else 0.03
	shake(0.4 if big else 0.14)
	var at := p.pos + Vector3(0, 0.9, 0) - player.facing * p.r * 0.7
	pow_star(at, 1.4 if big else 0.7)
	sfx("clink", [1.0, 1.125, 1.25, 1.5][n % 4])
	if big: sfx("bigbonk", 1.3, -4)
	burst(at, Data.ITEM_COL[p.item], 14 if big else 6, 6 if big else 4)
	floaty(p.pos + Vector3(0, 2.0, 0), str(int(a)), Color("fff2b0"), 34 if big else 24)
	p.node.scale = Vector3(1.14, 0.8, 1.14) * p.size
	p.node.create_tween().tween_property(p.node, "scale", Vector3.ONE * p.size, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if pet: pet.jel.y += 5.0
	if p.hp <= 0: _harvest(p)

func _harvest(p: World.Prop) -> void:
	p.dead = 40
	p.node.visible = false
	burst(p.pos + Vector3(0, 1.5, 0), Data.ITEM_COL[p.item], 18, 7)
	if p.skill == "Woodcutting": topple(p)
	else:
		burst(p.pos + Vector3(0, 0.7, 0), Color("8d8794"), 26, 8)
		poof(p.pos + Vector3(0, 1.0, 0), 12, 2.6)
	drop(p.item, 2 + int(randf() < lv(p.skill) * 0.06), p.pos)
	gain(p.skill, p.xp)

func critter_died(c: Critter) -> void:
	c.state = "dead"
	critters.erase(c)
	if lock == c: lock = null
	sfx("bigbonk", 1.3)
	burst(c.position + Vector3(0, 0.8, 0), c.info.col, 22, 8)
	c.die_show((c.position - player.position) * Vector3(1, 0, 1))
	drop("coin", (1 + c.lvl / 3) if c.rank == 0 else 20, c.position)
	if S.hp < S.hearts * 2 and randf() < 0.3 and c.rank == 0: drop("heart", 1, c.position)
	gain("Bonking", (10 + c.lvl * 7) * (4 if c.rank else 1))
	pet_xp((12 + c.lvl * 9) * (3 if c.rank else 1))
	if c.zone >= 0: respawns.append([c.zone, 28.0])
	job_event("bonk", c.sp, 1)
	if c.gid.begins_with("dun_"):
		sfx("fanfare")
		ui.banner("%s BONKED!" % c.title.to_upper(), "A treasure chest appears", Color("ffd23e"))
	elif c.rank == 1:
		S.gone.append(c.gid)
		S.hearts += 1
		S.hp = S.hearts * 2
		sfx("fanfare")
		ui.banner("GUARDIAN BONKED!", "%s defeated!  +1 heart" % c.title, Color("ffd23e"))
		check_quest()
		save_game()
	elif c.rank == 2:
		boss = null
		for o in critters.duplicate():
			if o.summoned:
				critters.erase(o)
				o.queue_free()
		play_music("music_world")
		S.quest = 4
		sfx("fanfare")
		shake(1)
		ui.banner("KING BONK IS BONKED!", "You are the new Bonk Champion", Color("ffd23e"))
		save_game()
		await get_tree().create_timer(4.0).timeout
		if mode == "play": ui.menu("YOU WIN!", "Bonkwood is safe, and you are its champion.\n\nAdventure time: %d min\nSpecies tamed: %d / %d\nTotal level: %d\n\nThe island is still yours to roam, fish and bonk." % [int(S.time / 60), S.party.size(), Data.CATCHABLE, total_level()], [["Keep playing", true, resume]], resume)

func total_level() -> int:
	var n := 0
	for s in Data.SKILLS: n += lv(s)
	return n

func player_hurt(h: int) -> void:
	if player.rock: player.rest()
	S.hp = maxi(0, S.hp - h)
	fishing = {}
	sfx("hurt")
	shake(0.6)
	ui.pain = 1.0
	burst(player.position + Vector3(0, 1, 0), Color("ff4f6d"), 8, 5)
	if S.hp <= 0:
		player.dead = 2.6
		lock = null
		sfx("death")
		ui.banner("YOU GOT BONKED", "Back to the village with you", Color("ff5148"))

func respawn() -> void:
	leave_dungeon()
	S.hp = S.hearts * 2
	S.items["coin"] = item("coin") - item("coin") / 10
	player.position = Vector3(0, world.height(0, 3), 3)
	player.vel = Vector3.ZERO
	player.safe = 2
	play_music("music_world")
	for c in critters.duplicate():
		if c.summoned:
			critters.erase(c)
			c.queue_free()
	if boss:
		boss.position = boss.home
		boss.hp = boss.maxhp
		boss.enraged = false
		boss.angry = false
		boss.hop = 0
		boss.set_state("idle", 1)
	call_pet()
	save_game()

func boss_start(_c: Critter) -> void:
	play_music("music_boss")
	ui.banner("KING BONK", "Bonker of Bonks", Color("c9a3ff"))
	shake(0.7)

func king_rage(c: Critter) -> void:
	ui.banner("KING BONK IS FURIOUS", "He called his boys!", Color("ff5148"))
	sfx("slam", 0.8)
	for i in 3:
		var a := i * TAU / 3
		var b := spawn("Boneboi", 11, Vector2(c.position.x + cos(a) * 5, c.position.z + sin(a) * 5))
		b.summoned = true
		b.angry = true

# --- companion ------------------------------------------------------------

func call_pet() -> void:
	if pet: pet.queue_free()
	pet = null
	pet_down = 0
	if S.party.is_empty(): return
	S.active = wrapi(S.active, 0, S.party.size())
	special_cd = maxf(special_cd, 1.0)
	var d: Dictionary = S.party[S.active]
	pet = Critter.make(d.sp, Data.level(d.xp))
	pet.pet = true
	pet.rebuild()
	pet.hp = pet.maxhp
	pet.position = player.position - player.facing * 1.8
	view.add_child(pet)
	burst(pet.position + Vector3(0, 0.6, 0), Color.WHITE, 14, 5)

func swap_pet(by: int) -> void:
	if S.party.size() < 2: return
	S.active += by
	call_pet()
	sfx("select")
	ui.toast("Go, %s!" % pet.sp, Data.EL_COL[pet.info.el])

func pet_faint() -> void:
	ui.toast("%s fainted! Back in 12 seconds" % pet.sp, Color("ff9a9a"))
	burst(pet.position + Vector3(0, 0.6, 0), Color.WHITE, 16, 5)
	sfx("escape")
	pet.queue_free()
	pet = null
	pet_down = 12

func pet_xp(n: int, idx := -1) -> void:
	if S.party.is_empty(): return
	var d: Dictionary = S.party[S.active if idx < 0 else idx]
	var before := Data.level(d.xp)
	d.xp += n
	var now := Data.level(d.xp)
	if now == before: return
	if pet and pet.sp == d.sp:
		var frac := pet.hp / pet.maxhp
		pet.lvl = now
		pet.rebuild()
		pet.hp = pet.maxhp * maxf(frac, 0.6)
		floaty(pet.top(), "LV %d!" % now, Color("9ff0ff"), 34)
	for e in [10, 20]:
		if before < e and now >= e:
			ui.banner("%s EVOLVED!" % d.sp.to_upper(), "It grew bigger and bonkier", Color("ff8ae2"))
			sfx("fanfare")

## Companions ease off a weakened wild critter you could still tame, so they don't knock it out first.
func spare(c: Critter) -> bool:
	if c.rank > 0 or c.summoned or item("orb") <= 0 or c.hp > c.maxhp * 0.35: return false
	return not S.party.any(func(d): return d.sp == c.sp)

func pet_target() -> Critter:
	if is_instance_valid(last_foe) and last_foe.alive() and not spare(last_foe) and last_foe.position.distance_to(player.position) < 15: return last_foe
	var best: Critter = null
	var bd := 13.0
	for c in critters:
		if c.angry and c.alive() and not spare(c):
			var d := c.position.distance_to(player.position)
			if d < bd:
				bd = d
				best = c
	return best

func find_target(maxd: float) -> Critter:
	var look := -cam.global_basis.z * Vector3(1, 0, 1)
	var best: Critter = null
	var score := 0.0
	for c in critters:
		if not c.alive(): continue
		var d := (c.position - player.position) * Vector3(1, 0, 1)
		if d.length() > maxd: continue
		var s := (d.normalized().dot(look.normalized()) + 1.05) / (4 + d.length())
		if s > score:
			score = s
			best = c
	return best

func throw_orb() -> void:
	if item("orb") <= 0:
		ui.toast("No Bonk Orbs! Buy or craft some", Color("ff9a9a"))
		sfx("escape")
		return
	var c := lock if lock else find_target(15)
	if c == null:
		ui.toast("No critter in range", Color("ff9a9a"))
		return
	S.items.orb -= 1
	player.facing = ((c.position - player.position) * Vector3(1, 0, 1)).normalized()
	var m := Art.orb()
	m.position = player.position + Vector3(0, 1.6, 0)
	view.add_child(m)
	sfx("throw")
	orbs.append({"node": m, "from": m.position, "to": c, "t": 0.0, "phase": "fly", "wob": 0})

func _tick_orbs(dt: float) -> void:
	for o in orbs.duplicate():
		var m: Node3D = o.node
		o.t += dt
		if o.phase != "gone" and not is_instance_valid(o.to) or (o.phase == "fly" and not o.to.alive()):
			S.items.orb += 1        # target died mid-throw: hand the orb back
			m.queue_free()
			orbs.erase(o)
			continue
		var c: Critter = o.to
		if o.phase == "fly":
			var k := minf(1, o.t / 0.45)
			m.position = o.from.lerp(c.position + Vector3(0, 0.8 * c.size, 0), k) + Vector3(0, sin(k * PI) * 1.8, 0)
			m.rotation.x += dt * 18
			if k >= 1:
				if c.rank > 0 or c.summoned:
					floaty(c.top(), "TOO MIGHTY!", Color("ff9a9a"), 28)
					sfx("clink")
					S.items.orb += 1
					m.queue_free()
					orbs.erase(o)
					continue
				o.chance = Data.catch_chance(c.hp / c.maxhp, c.lvl, lv("Taming"))
				o.phase = "wobble"
				o.t = 0.0
				c.state = "caught"
				if lock == c: lock = null
				sfx("bonk", 1.5)
				burst(m.position, Color("ff8ae2"), 14, 5)
				create_tween().tween_property(c.model, "scale", Vector3.ONE * 0.02, 0.2)
		elif o.phase == "wobble":
			var ground := maxf(world.height(m.position.x, m.position.z), 0) + 0.25
			m.position.y = maxf(ground, m.position.y - dt * 7)
			m.rotation = Vector3(0, atan2(cam.position.x - m.position.x, cam.position.z - m.position.z), sin(o.t * 14) * 0.45 * maxf(0, 1 - o.t * 1.8))
			if o.t > 0.75:
				o.t = 0.0
				o.wob += 1
				if o.wob <= 3 and randf() > pow(o.chance, 1.0 / 3.0): _escape(o)
				elif o.wob >= 3: _caught(o)
				else: sfx("wobble", 0.9 + o.wob * 0.15)

func _escape(o: Dictionary) -> void:
	var c: Critter = o.to
	c.model.scale = Vector3.ONE * c.size
	c.state = "idle"
	c.angry = true
	c.provoke()
	floaty(c.top(), "Broke free!", Color("ff9a9a"), 28)
	sfx("escape")
	burst(o.node.position, Color.WHITE, 14, 6)
	o.node.queue_free()
	orbs.erase(o)

func _caught(o: Dictionary) -> void:
	var c: Critter = o.to
	critters.erase(c)
	if c.zone >= 0: respawns.append([c.zone, 28.0])
	burst(o.node.position, Color("ffd23e"), 26, 7)
	sfx("caught")
	gain("Taming", 25 + c.lvl * 12)
	job_event("tame", "", 1)
	var idx := -1
	for i in S.party.size():
		if S.party[i].sp == c.sp: idx = i
	if idx >= 0:
		pet_xp(60 + c.lvl * 25, idx)
		ui.toast("Another %s! Yours gained XP" % c.sp, Color("ff8ae2"))
	else:
		S.party.append({"sp": c.sp, "xp": Data.xp_for(c.lvl)})
		ui.banner("TAMED %s!" % c.sp.to_upper(), "Species %d / %d     Swap with D-pad left / right" % [S.party.size(), Data.CATCHABLE], Color("ff8ae2"))
		if S.party.size() == Data.CATCHABLE: ui.toast("Every species tamed! Incredible!", Color("ffd23e"))
	c.queue_free()
	o.node.queue_free()
	orbs.erase(o)
	save_game()

# --- people and places ----------------------------------------------------

func _talk_elder() -> void:
	match int(S.quest):
		0: ui.say("Old Man Bonkley", ["Oi! A bounty hunter! And your jetpack is stone dead, by the look of it.", "King Bonk has bonked our whole island silly. His three Guardians hold the seals to his gate.", "You can't go alone. I've raised three little critters. Pick one!"], _starter)
		1: ui.say("Old Man Bonkley", ["That glowstick is embarrassing. Bonk some trees until you have 8 logs.", "Then see Smitty, over by the anvil, for a proper beam club."])
		2: ui.say("Old Man Bonkley", ["Three Guardians: Elder Shroomp in the west forest, Sir Quacksalot south past the lake, Big Rokko in the east quarry.", "They are level 8, 11 and 14. Train up, craft better bonkers, and cook some fish before you go!", "Roll through their attacks, and JUMP over the shockwaves.", "And that jetpack? The old dungeons still hold power cells. One would get you off the ground."])
		3: ui.say("Old Man Bonkley", ["The north gate is open! King Bonk is up there.", "Bring cooked fish. Lots of cooked fish."])
		_: ui.say("Old Man Bonkley", ["The champion of Bonkwood! My hero. My favourite bounty hunter.", "Have you tamed all %d species yet?" % Data.CATCHABLE])

func _starter() -> void:
	var opts := []
	for d in [["Blobbo", "Leaf: beats Water"], ["Quacko", "Water: beats Fire"], ["Cindercub", "Fire: beats Leaf"]]:
		opts.append(["%s   (%s)" % d, true, _pick_starter.bind(d[0])])
	ui.menu("Choose your companion!", "It will follow you and fight beside you.", opts, Callable())

func _pick_starter(sp: String) -> void:
	S.party.append({"sp": sp, "xp": Data.xp_for(4)})
	S.quest = 1
	call_pet()
	sfx("caught")
	resume()
	give("orb", 5)
	save_game()
	ui.say("Old Man Bonkley", ["%s likes you already!" % sp, "Take these 5 Bonk Orbs. Weaken a wild critter, then throw one to tame it.", "Now, that stick... go bonk some trees for 8 logs and take them to Smitty."])

func _talk_smith() -> void:
	var opts := []
	var body := "Bring me materials, I'll bring the bonk.\nYou carry: %s and %s" % [Data.WEAPONS[S.weapon].name, Data.PISTOLS[S.pistol].name]
	if S.weapon + 1 < Data.WEAPONS.size():
		var w: Dictionary = Data.WEAPONS[S.weapon + 1]
		body += "\n\n%s:  %s" % [w.name, cost_text(w.cost)]
		opts.append(["Forge %s" % w.name, can_pay(w.cost), _forge])
	else: body += "\n\nThat is the finest bonker ever made!"
	if S.pistol + 1 < Data.PISTOLS.size():
		var w: Dictionary = Data.PISTOLS[S.pistol + 1]
		body += "\n%s:  %s" % [w.name, cost_text(w.cost)]
		opts.append(["Build %s" % w.name, can_pay(w.cost), _upgrade_pistol])
	else: body += "\nAnd no pistol shoots better than yours."
	var oc := {"log": 2, "copper": 1}
	body += "\n3 Bonk Orbs:  %s" % cost_text(oc)
	opts.append(["Craft 3 Bonk Orbs", can_pay(oc), _craft_orbs])
	opts.append(["Leave", true, resume])
	ui.menu("Smitty the Smith", body, opts, resume)

func _forge() -> void:
	S.weapon += 1
	pay(Data.WEAPONS[S.weapon].cost)
	player.set_weapon(S.weapon)
	resume()
	sfx("fanfare")
	ui.banner(Data.WEAPONS[S.weapon].name.to_upper() + "!", "Your bonks hit much harder", Color("ffd23e"))
	burst(player.position + Vector3(0, 1.5, 0), Color("ffd23e"), 30, 8)
	check_quest()
	save_game()

func _upgrade_pistol() -> void:
	S.pistol += 1
	var p: Dictionary = Data.PISTOLS[S.pistol]
	pay(p.cost)
	player.set_pistol(S.pistol)
	resume()
	sfx("fanfare")
	ui.banner(p.name.to_upper() + "!", "Stronger bolts, %d shots" % p.clip, p.col)
	burst(player.position + Vector3(0, 1.5, 0), p.col, 30, 8)
	save_game()

func _craft_orbs() -> void:
	pay({"log": 2, "copper": 1})
	give("orb", 3)
	sfx("clink")
	_talk_smith()

func _talk_shop() -> void:
	ui.menu("Penny Pockets", "Coins for goodies!\nYou have %d coins, %d orbs, %d cooked fish." % [item("coin"), item("orb"), item("meal")],
		[["5 Bonk Orbs   (15 coins)", item("coin") >= 15, _buy.bind(15, "orb", 5)], ["2 Cooked Fish   (12 coins)", item("coin") >= 12, _buy.bind(12, "meal", 2)], ["Leave", true, resume]], resume)

func _buy(price: int, id: String, n: int) -> void:
	S.items.coin -= price
	give(id, n)
	sfx("coin")
	_talk_shop()

func _cook() -> void:
	if item("fish") <= 0:
		if pet: pet.hp = pet.maxhp
		ui.toast("Cosy! Catch fish at the lake to cook here", Color("ffa53d"))
		return
	S.items.fish -= 1
	burst(Vector3(0, world.height(0, 7) + 1, 7), Color("ffa53d"), 10, 5)
	if randf() < 0.3 - lv("Cooking") * 0.05:
		sfx("escape")
		ui.toast("You burnt the fish...", Color("8a7f86"))
		gain("Cooking", 6)
	else:
		sfx("eat", 1.3)
		give("meal", 1)
		gain("Cooking", 22)

func eat() -> void:
	if item("meal") <= 0: ui.toast("No cooked fish", Color("ff9a9a"))
	elif S.hp >= S.hearts * 2: ui.toast("Already full!", Color("9ff0a0"))
	else:
		S.items.meal -= 1
		S.hp = mini(S.hearts * 2, S.hp + 4 + lv("Cooking") / 3)
		sfx("eat")
		burst(player.position + Vector3(0, 1.6, 0), Color("ff4f6d"), 10, 4)

func _set_chest(p: World.Prop, opened: bool) -> void:
	p.node.mesh = Art.prop("openchest" if opened else "chest", 0).mesh

func _open_chest(p: World.Prop) -> void:
	S.gone.append(p.id)
	_set_chest(p, true)
	sfx("fanfare")
	burst(p.pos + Vector3(0, 1, 0), Color("ffd23e"), 24, 7)
	if int(p.id.trim_prefix("chest")) % 2 == 0:
		S.hearts += 1
		S.hp = S.hearts * 2
		ui.banner("HEART CONTAINER!", "Maximum hearts: %d" % S.hearts, Color("ff4f6d"))
	else:
		drop("coin", 25, p.pos)
		give("orb", 4)
		give("meal", 2)
		ui.banner("TREASURE!", "Coins, orbs and lunch", Color("ffd23e"))
	save_game()

func _start_fishing(spot: Node3D) -> void:
	fishing = {"spot": spot, "t": randf_range(1.0, 2.8), "bite": false, "age": 0.0}
	player.facing = ((spot.position - player.position) * Vector3(1, 0, 1)).normalized()
	sfx("splash", 1.4, -6)
	burst(spot.position, Color("bfeaff"), 8, 3)

func _tick_fishing(dt: float, wish: Vector3) -> void:
	fishing.age += dt
	fishing.t -= dt
	if wish.length() > 0.5 and fishing.age > 0.3:
		fishing = {}
		return
	var pressed := Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("attack")
	if fishing.bite:
		if pressed:
			sfx("splash")
			burst(fishing.spot.position, Color("bfeaff"), 18, 6)
			give("fish", 1 + int(randf() < lv("Fishing") * 0.06))
			gain("Fishing", 24)
			_start_fishing(fishing.spot)
		elif fishing.t < 0:
			ui.toast("It got away!", Color("9fc8ff"))
			_start_fishing(fishing.spot)
	elif pressed and fishing.age > 0.3:
		ui.toast("Too early! Wait for the splash", Color("9fc8ff"))
		fishing.t = randf_range(1.2, 2.8)
		fishing.age = 0.0
	elif fishing.t < 0:
		fishing.bite = true
		fishing.t = 0.9
		sfx("alert")
		sfx("splash", 0.8)
		shake(0.25)
		burst(fishing.spot.position, Color("ffffff"), 12, 5)

# --- dungeons -------------------------------------------------------------

func outside(id: String) -> Vector2:
	var p: Vector2 = Dungeon.ALL[id].pos
	return p - p.normalized() * 4.0

func enter_dungeon(id: String) -> void:
	save_game()
	var d := Dungeon.new()
	view.add_child(d)
	d.setup(id)
	world.dun = d
	_warp(d.start + Vector3(2.6, 0, 0))
	pitch = 0.85
	set_indoors(true)
	play_music("music_dungeon")
	d.populate()
	sfx("slam", 1.3, -6)
	ui.banner(d.info.name.to_upper(), "Recommended level %d" % d.info.lvl, Color("9ff0ff"))

func leave_dungeon() -> void:
	if world.dun == null: return
	var id := world.dun.id
	for c in critters.duplicate():
		if c.position.x > 200:
			critters.erase(c)
			c.queue_free()
	for l in [pickups, rings, bolts]:
		for o in l: o.node.queue_free()
		l.clear()
	world.dun.queue_free()
	world.dun = null
	var p := outside(id)
	_warp(Vector3(p.x, world.height(p.x, p.y), p.y))
	pitch = 0.42
	set_indoors(false)
	play_music("music_world")

func _warp(to: Vector3) -> void:
	lock = null
	last_foe = null
	fishing = {}
	player.position = to
	player.vel = Vector3.ZERO
	player.vy = 0
	if pet:
		pet.position = to + Vector3(0, 0, 0.8)
		pet.set_state("idle", 0)

func _unlock_door() -> void:
	if world.dun.keys <= 0:
		sfx("clink", 0.6)
		ui.toast("Locked. The guards must have the key", Color("ff9a9a"))
		return
	world.dun.keys -= 1
	world.dun.unlock("D")

## Power cells found: one in each dungeon's treasure.
func cells() -> int:
	return S.gone.filter(func(id): return id.begins_with("loot_")).size()

func _loot() -> void:
	var d := world.dun
	d.looted = true
	d.chest.mesh = Art.prop("openchest", 0).mesh
	sfx("fanfare")
	burst(d.chest_at + Vector3(0, 1, 0), Color("ffd23e"), 30, 8)
	drop("coin", 30, d.chest_at)
	give("orb", 5)
	var mark := "loot_" + d.id
	if mark in S.gone: ui.banner("TREASURE!", "Coins and orbs", Color("ffd23e"))
	else:
		S.gone.append(mark)
		S.hearts += 1
		S.hp = S.hearts * 2
		player.fuel = player.tank()
		# the power cell floats up out of the chest and into the pack
		var cell := Art.made([["cyl", Vector3.ZERO, Vector3(0.3, 0.5, 0.3), Color("6fe0ff"), Vector3.ZERO, "glow"], ["cyl", Vector3(0, 0.29, 0), Vector3(0.38, 0.12, 0.38), Color("aab4c4"), Vector3.ZERO, "metal"], ["cyl", Vector3(0, -0.29, 0), Vector3(0.38, 0.12, 0.38), Color("aab4c4"), Vector3.ZERO, "metal"]], "power_cell")
		cell.position = d.chest_at + Vector3(0, 0.6, 0)
		view.add_child(cell)
		var tw := cell.create_tween()
		tw.tween_property(cell, "position:y", cell.position.y + 1.5, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(cell, "rotation:y", TAU * 2, 1.6)
		tw.tween_property(cell, "position", player.position + Vector3(0, 1.3, 0), 0.25)
		tw.tween_callback(cell.queue_free)
		if cells() == 1: ui.banner("JETPACK ONLINE!", "Power cell 1 / 3. Outside: jump, then hold %s to fly" % ("A" if pad else "Space"), Color("6fe0ff"))
		else: ui.banner("POWER CELL %d / 3!" % cells(), "Your jetpack flies for longer" if cells() < 3 else "Your jetpack never runs dry", Color("6fe0ff"))
	save_game()

# --- odd jobs -------------------------------------------------------------

func job_text(j: Dictionary) -> String:
	match j.kind:
		"bonk": return "Bonk %d wild %s" % [j.n, j.what]
		"gather": return "Gather %d %s" % [j.n, Data.ITEMS[j.what]]
	return "Tame %d wild critter%s" % [j.n, "" if j.n == 1 else "s"]

func _new_offers() -> void:
	var foes := []
	for z in Data.ZONES:
		if z[4] <= lv("Bonking") + 5 and not z[3] in foes: foes.append(z[3])
	var goods := ["log", "copper", "fish"]
	if lv("Woodcutting") >= 3: goods.append("oak")
	if lv("Mining") >= 3: goods.append("iron")
	var pay_ := 18 + mini(int(S.jobs), 20) * 3
	S.offers = [
		{"kind": "bonk", "what": foes.pick_random(), "n": randi_range(3, 6), "have": 0, "coin": pay_ + 6, "skill": "Bonking"},
		{"kind": "gather", "what": goods.pick_random(), "n": randi_range(6, 10), "have": 0, "coin": pay_, "skill": ["Woodcutting", "Mining", "Fishing"].pick_random()},
		{"kind": "tame", "what": "", "n": randi_range(1, 2), "have": 0, "coin": pay_ + 10, "skill": "Taming"}]

func _job_board() -> void:
	if S.job:
		ui.menu("Odd Jobs", "%s:  %d / %d done\nPays %d coins, 2 orbs and %s XP." % [job_text(S.job), S.job.have, S.job.n, S.job.coin, S.job.skill], [["On it!", true, resume], ["Give up this job", true, _take_job.bind({})]], resume)
		return
	if S.offers.is_empty(): _new_offers()
	var opts := []
	for j in S.offers: opts.append(["%s   (%d coins)" % [job_text(j), j.coin], true, _take_job.bind(j)])
	opts.append(["Not now", true, resume])
	ui.menu("Odd Jobs", "The villagers need a hand. Every job also pays 2 orbs and XP.\nJobs done: %d" % S.jobs, opts, resume)

func _take_job(j: Dictionary) -> void:
	S.job = j.duplicate()
	S.offers = []
	resume()
	if j: ui.toast("Job accepted: " + job_text(j), Color("9ff0ff"))
	save_game()

func job_event(kind: String, what: String, n: int) -> void:
	var j: Dictionary = S.job
	if j.is_empty() or j.kind != kind or (kind != "tame" and j.what != what): return
	j.have = minf(j.n, j.have + n)
	if j.have < j.n: return
	S.job = {}       # clear first: the reward below goes through give() too
	S.jobs += 1
	sfx("caught")
	ui.banner("JOB DONE!", "%d coins, 2 orbs and %s XP" % [j.coin, j.skill], Color("9ff0ff"))
	give("coin", int(j.coin))
	give("orb", 2)
	gain(j.skill, 40 + mini(int(S.jobs), 20) * 8)
	save_game()

# --- companion specials ---------------------------------------------------

func use_special() -> void:
	if pet == null: return
	if special_cd > 0:
		sfx("blip", 0.6)
		return
	var mv: Array = Data.MOVES[pet.sp]
	var col: Color = Data.EL_COL[pet.info.el]
	var power := pet.dmg() * (1.0 + lv("Taming") * 0.03)
	match mv[1]:
		"slam":
			add_ring(pet.position, 6.0, 0, 0.0, col)
			shake(0.4)
			sfx("slam", 1.3)
			for c in critters.duplicate():
				var d: Vector3 = c.position - pet.position
				if c.alive() and d.length() < 6.0 + c.radius():
					var e := Data.effect(pet.info.el, c.info.el)
					c.hurt(power * 1.7 * e, (d * Vector3(1, 0, 1)).normalized(), e, true)
		"bolt":
			var t := lock if lock else pet_target()
			if t == null: t = find_target(14)
			if t == null:
				ui.toast("No target in range", Color("ff9a9a"))
				return
			var n := MeshInstance3D.new()
			n.mesh = Art.eye_mesh
			n.material_override = Art.glow(col.lerp(Color.WHITE, 0.35), 2.4)
			n.position = pet.position + Vector3(0, 1, 0)
			view.add_child(n)
			bolts.append({"node": n, "to": t, "power": power * 2.8, "el": pet.info.el, "col": col})
			sfx("throw", 0.7)
		"heal":
			S.hp = mini(S.hearts * 2, S.hp + 3)
			pet.hp = pet.maxhp
			sfx("eat")
			burst(player.position + Vector3(0, 1.2, 0), Color("7ed957"), 24, 5)
		"stun":
			add_ring(pet.position, 8.0, 0, 0.0, Color("ffe94a"))
			sfx("alert", 1.5)
			for c in critters:
				if c.alive() and c.position.distance_to(pet.position) < 8.0 + c.radius():
					c.hop = 0
					c.set_state("cool", 3.5 if c.rank == 0 else 1.8)
					floaty(c.top(), "Stunned!", Color("ffe94a"), 24)
		"guard":
			player.safe = maxf(player.safe, 4.0)
			sfx("levelup", 1.4, -8)
			burst(player.position + Vector3(0, 1.2, 0), col, 24, 5)
	floaty(pet.top(), mv[0] + "!", col, 30)
	special_cd = mv[2]

## Pistol bolts fly straight. They reach further than a bonker but hit softer, stagger nothing and gather nothing.
func fire_pistol() -> void:
	var scoped := scope > 0.5
	var from := player.position + Vector3(0, 1.25, 0) + player.facing * 0.7
	var to := lock
	if to == null and not scoped:
		var best := 0.86
		for c in critters:
			var d := (c.position - player.position) * Vector3(1, 0, 1)
			if not c.alive() or d.length() > 20: continue
			var s := d.normalized().dot(player.facing) - d.length() * 0.004
			if s > best:
				best = s
				to = c
	var dir := player.facing
	if scoped:      # straight to whatever is under the crosshair
		from = cam.global_transform * Vector3(0.05, -0.16, -0.7)
		dir = (_sight()[0] - from).normalized()
	elif to:
		dir = (to.position + Vector3(0, 0.75 * to.size, 0) - from).normalized()
		player.facing = (dir * Vector3(1, 0, 1)).normalized()
	var col: Color = Data.PISTOLS[S.pistol].col
	var n := MeshInstance3D.new()
	n.mesh = Art.eye_mesh
	n.material_override = Art.glow(col, 2.4)
	n.scale = Vector3(0.16, 0.16, 1.5)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(n)
	n.look_at_from_position(from, from + dir)
	shots.append({"node": n, "dir": dir, "left": 45.0 if scoped else 22.0, "speed": 70.0 if scoped else 38.0, "col": col})
	if not scoped: fx.puff(from, dir * 2, 0.45, 0.12, col)
	sfx("zap", 1.0, -6)
	shake(0.07)

## What the crosshair rests on: [point, critter or null].
func _sight() -> Array:
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var far := 1.0
	while far < 45 and not world.shot_stops(from + dir * far): far += 0.25
	var hit: Critter = null
	for c in critters:
		if not c.alive(): continue
		var mid: Vector3 = c.position + Vector3(0, 0.75 * c.size + c.hop, 0)
		var along := (mid - from).dot(dir)
		if along > 0.5 and along < far and (from + dir * along).distance_to(mid) < maxf(0.6, 0.75 * c.size):
			far = along
			hit = c
	return [from + dir * far, hit]

func _tick_shots(dt: float) -> void:
	for s in shots.duplicate():
		var p: Vector3 = s.node.position
		var go: float = s.speed * dt
		var gone := false
		for i in ceili(go / 0.25):      # small steps, so a fast bolt cannot skip a thin tree
			if world.shot_stops(p + s.dir * minf(go, (i + 1) * 0.25)):
				go = minf(go, (i + 1) * 0.25)
				gone = true
				break
		var q: Vector3 = p + s.dir * go
		s.left -= go
		gone = gone or s.left <= 0
		for c in critters.duplicate():
			if not c.alive(): continue
			var mid: Vector3 = c.position + Vector3(0, 0.75 * c.size + c.hop, 0)
			if Geometry3D.get_closest_point_to_segment(mid, p, q).distance_to(mid) > maxf(0.6, 0.75 * c.size): continue
			last_foe = c
			c.hurt(Data.PISTOLS[S.pistol].dmg * (1 + (lv("Bonking") - 1) * 0.07) * randf_range(0.9, 1.1), s.dir * Vector3(1, 0, 1) * 0.25, 1.0, true)
			sfx("bonk", 1.7, -8)
			gone = true
			break
		s.node.position = q
		if gone:
			burst(p, s.col, 8, 5)
			s.node.queue_free()
			shots.erase(s)

func _tick_bolts(dt: float) -> void:
	for b in bolts.duplicate():
		var gone: bool = not is_instance_valid(b.to) or not b.to.alive()
		if not gone:
			var aim: Vector3 = b.to.position + Vector3(0, 0.8 * b.to.size, 0)
			b.node.position = b.node.position.move_toward(aim, 22 * dt)
			fx.puff(b.node.position, Vector3.ZERO, 0.6, 0.35, b.col)
			if b.node.position.distance_to(aim) > 0.4: continue
			var e := Data.effect(b.el, b.to.info.el)
			sfx("bigbonk", 1.2)
			b.to.hurt(b.power * e, Vector3.ZERO, e, true)
		burst(b.node.position, b.col, 14, 6)
		b.node.queue_free()
		bolts.erase(b)

func check_quest() -> void:
	if S.quest == 1 and S.weapon >= 1:
		S.quest = 2
		ui.toast("New quest: bonk the three Guardians!", Color("ffd23e"))
	if S.quest == 2 and seals() == 3:
		S.quest = 3
		world.open_gate()
		sfx("slam")
		ui.toast("Far to the north, a great gate rumbles open...", Color("c9a3ff"))

func seals() -> int:
	var n := 0
	for g in Data.GUARDIANS: n += int(g in S.gone)
	return n

func quest_text() -> Array:
	if world.dun: return [world.dun.info.name, world.dun.objective()]
	match int(S.quest):
		0: return ["A Hero Arrives", "Talk to Old Man Bonkley"]
		1:
			if item("log") >= 8: return ["Get a Real Bonker", "Take the logs to Smitty"]
			return ["Get a Real Bonker", "Bonk trees for logs: %d / 8" % item("log")]
		2: return ["The Three Guardians", "Seals broken: %d / 3" % seals()]
		3: return ["The Final Bonk", "Beat King Bonk in the north"]
	return ["Bonk Champion", "Species tamed: %d / %d" % [S.party.size(), Data.CATCHABLE]]

func quest_marks() -> Array:
	if world.dun: return []
	match int(S.quest):
		0: return [npcs[0].pos]
		1: return [npcs[1].pos] if item("log") >= 8 else []
		2:
			var out := []
			for g: String in Data.GUARDIANS:
				if not g in S.gone: out.append(Vector3(Data.GUARDIANS[g].pos.x, 4, Data.GUARDIANS[g].pos.y))
			return out
		3: return [Vector3(World.ARENA.x, 7, World.ARENA.y)]
	return []

func find_prompt() -> Dictionary:
	if fishing: return {}
	var p := player.position
	var dun := world.dun
	if dun:
		if p.distance_to(dun.start) < 1.8: return {"text": "Leave", "pos": dun.start + Vector3(0, 2.4, 0), "do": leave_dungeon}
		if not dun.open.has("D") and p.distance_to(dun.doors.D.position) < 3.2: return {"text": "Unlock", "pos": dun.doors.D.position + Vector3(0, 2.9, 0), "do": _unlock_door}
		if dun.chest and not dun.looted and p.distance_to(dun.chest_at) < 2.6: return {"text": "Open", "pos": dun.chest_at + Vector3(0, 1.7, 0), "do": _loot}
		return {}
	for id: String in Dungeon.ALL:
		var o: Vector2 = Dungeon.ALL[id].pos
		if Vector2(p.x, p.z).distance_to(o) < 4.6: return {"text": "Enter %s (Lv %d)" % [Dungeon.ALL[id].name, Dungeon.ALL[id].lvl], "pos": Vector3(o.x, p.y + 4.4, o.y), "do": enter_dungeon.bind(id)}
	if p.distance_to(Vector3(5.6, p.y, -8.6)) < 2.9: return {"text": "Odd jobs", "pos": Vector3(5.6, p.y + 3.1, -8.6), "do": _job_board}
	for n in npcs:
		if p.distance_to(n.pos) < 3.2: return {"text": "Talk", "pos": n.pos + Vector3(0, 2.9, 0), "do": n.talk}
	var fire := Vector3(0, p.y, 7)
	if p.distance_to(fire) < 2.6: return {"text": "Cook fish (%d)" % item("fish") if item("fish") else "Warm up", "pos": fire + Vector3(0, 1.8, 0), "do": _cook}
	for q in world.props:
		if q.kind == "chest" and not q.id in S.gone and p.distance_to(q.pos) < 2.6: return {"text": "Open", "pos": q.pos + Vector3(0, 1.7, 0), "do": _open_chest.bind(q)}
	for s in spots:
		if Vector2(p.x - s.position.x, p.z - s.position.z).length() < 4.2: return {"text": "Fish", "pos": s.position + Vector3(0, 1.2, 0), "do": _start_fishing.bind(s)}
	if player.air < 0.05 and not player.rock:
		for q in world.props:
			if q.skill != "Mining" or q.dead > 0 or Vector2(p.x - q.pos.x, p.z - q.pos.z).length() > q.r + 1.5 or absf(p.y - q.pos.y) > 1.6: continue
			if lv("Mining") < q.lvl: return {"text": "Needs Mining %d" % q.lvl, "pos": q.pos + Vector3(0, 2.2, 0), "do": bonk_prop.bind(q, 1)}
			return {"text": "Hold to mine", "pos": q.pos + Vector3(0, 2.2, 0), "do": _start_mining.bind(q)}
	return {}

func _start_mining(q: World.Prop) -> void:
	lock = null
	player.mine(q)

# --- frame ----------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and mode == "play": mouse += e.relative
	if e is InputEventKey and _letter(e): _use_pad(false)
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		var first := ghosts_on
		_use_pad(true)
		if first: Input.parse_input_event(e)      # removing a key lets go of its action, so press this again

func _process(delta: float) -> void:
	var real := minf(delta, 0.05)
	clock += real
	block = maxf(0, block - real)
	for s in spots: s.scale = Vector3.ONE * (0.75 + fmod(clock * 0.6 + s.position.x, 1.0) * 0.6)
	if mode == "title":
		var a := 0.22 + sin(clock * 0.17) * 0.16
		var p := player.position
		cam.position = p + Vector3(sin(a) * 4.3 - 0.9, 1.25 + sin(clock * 0.23) * 0.12, cos(a) * 4.3)
		cam.look_at(p + Vector3(-1.25, 1.32, 0))
		cam.fov = 48
		lens.dof_blur_far_enabled = true
		lens.dof_blur_far_distance = 13
		lens.dof_blur_far_transition = 26
		fx.tick(real)
		player._animate(real)
		world.tick(real, player.position)
		return
	if mode == "ui":       # the world holds its breath, the hero doesn't
		player.vel = Vector3.ZERO
		if player.swing <= 0 and player.roll <= 0 and player.dead <= 0 and player.air < 0.05: player._animate(real)
		if ui.dialog or talk > 0: _camera(real, Vector2.ZERO)
		return
	freeze -= real
	var dt := real * (0.04 if freeze > 0 else 1.0)
	S.time += real
	save_t += real
	if save_t > 20: save_game()
	var st := Input.get_vector("left", "right", "up", "down", 0.18)
	st = st.normalized() * pow(st.length(), 5.0 / conf.move)      # a full push is always a full run; this bends the way there
	var wish := (Vector3(sin(yaw), 0, cos(yaw)) * st.y + Vector3(cos(yaw), 0, -sin(yaw)) * st.x).limit_length(1)
	prompt = find_prompt()
	aiming = player.gun and Input.is_action_pressed("aim") and block <= 0 and player.dead <= 0 and player.roll <= 0 and not fishing and not player.rock
	if block <= 0 and player.dead <= 0: _buttons(wish)
	if mode != "play": return
	if fishing: _tick_fishing(dt, wish)
	if lock and (not is_instance_valid(lock) or not lock.alive() or lock.position.distance_to(player.position) > (45 if aiming else 24)): lock = null
	player.thrust = Input.is_action_pressed("jump") and block <= 0
	player.tick(dt, wish)
	for c in critters.duplicate():
		if not is_instance_valid(c): continue
		var near: bool = c.position.distance_squared_to(player.position) < 3600
		c.visible = near
		if near or c.state == "caught": c.tick(dt)
	_separate()
	if pet: pet.tick(dt)
	elif pet_down > 0:
		pet_down -= dt
		if pet_down <= 0: call_pet()
	special_cd = maxf(0, special_cd - dt)
	_tick_bolts(dt)
	_tick_shots(dt)
	if world.dun:
		world.dun.tick(dt)
		lantern.position = player.position + Vector3(0, 3.4, 0)
	_tick_orbs(dt)
	_tick_pickups(dt)
	_tick_rings(dt)
	fx.tick(dt)
	RenderingServer.global_shader_parameter_set("player_pos", player.position)
	world.tick(dt, player.position)
	for r in respawns.duplicate():
		r[1] -= dt
		if r[1] <= 0:
			respawns.erase(r)
			spawn_zone(r[0])
	for n in npcs:
		var br := sin(clock * 2.2 + n.pos.x) * 0.022
		n.node.scale = Vector3(1 - br * 0.5, 1 + br, 1 - br * 0.5)
		n.node.rotation.z = sin(clock * 0.9 + n.pos.x) * 0.03
		if player.position.distance_to(n.pos) < 7:
			n.node.rotation.y = lerp_angle(n.node.rotation.y, atan2(player.position.x - n.pos.x, player.position.z - n.pos.z), 5 * dt)
	if boss and boss.angry and boss.state in ["idle", "wander"]: boss.angry = false
	if tune == "music_boss" and (boss == null or boss.state in ["idle", "wander"]): play_music("music_world")
	_camera(real, st)

func _buttons(wish: Vector3) -> void:
	if Input.is_action_just_pressed("menu"):
		open_pause()
		return
	if player.rock:      # let go to stop; a roll gets you out in a hurry
		if Input.is_action_just_pressed("roll"):
			player.rest()
			player.do_roll(wish)
		elif not Input.is_action_pressed("interact"): player.rest()
		return
	if Input.is_action_just_pressed("interact") and prompt:
		sfx("select")
		player.vel = Vector3.ZERO
		prompt.do.call()
		block = 0.12
		return
	if fishing: return
	if Input.is_action_just_pressed("jump"): player.jump()
	if Input.is_action_just_pressed("roll"): player.do_roll(wish)
	if player.gun:
		if Input.is_action_pressed("attack"): player.shoot()
	elif Input.is_action_just_pressed("attack"): player.attack()
	if Input.is_action_just_pressed("swap"): player.swap_weapon()
	if Input.is_action_just_pressed("orb"): throw_orb()
	if Input.is_action_just_pressed("eat"): eat()
	if Input.is_action_just_pressed("special"): use_special()
	if Input.is_action_just_pressed("prev"): swap_pet(-1)
	if Input.is_action_just_pressed("next"): swap_pet(1)
	if Input.is_action_just_pressed("lock"):
		lock = null if lock else find_target(40 if aiming else 18)
		sfx("blip", 1.5 if lock else 0.8)

func open_pause() -> void:
	save_game()
	var opts := [["Resume", true, resume]]
	if S.party: opts.append(["Companions   (%d)" % S.party.size(), true, _companions])
	opts.append(["How to play", true, _help])
	opts.append(["Settings", true, settings])
	opts.append(["Save and quit to title", true, _quit_title])
	ui.menu("BONKWOOD", "", opts, resume, true)

func settings() -> void:
	var back := open_pause if mode != "title" else to_title
	ui.menu("Settings", "Press left or right to change.", [["", true, set_conf.bind("camera")], ["", true, set_conf.bind("move")], ["", true, set_conf.bind("invert")], ["Back", true, back]], back)

## Changes a setting by d steps and returns its label.
func set_conf(d: int, k: String) -> String:
	if d != 0:
		conf[k] = 1 - conf[k] if k == "invert" else clampi(conf[k] + d, 1, 10)
		var cf := ConfigFile.new()
		for i: String in conf: cf.set_value("controls", i, conf[i])
		if cf.save(SETTINGS) != OK: ui.toast("Could not save!", Color("ff5148"))
	if k == "invert": return "Invert camera up / down   <  %s  >" % ["Off", "On"][conf[k]]
	return "%s   <  %d  >" % [{"camera": "Camera stick speed", "move": "Move stick sensitivity"}[k], conf[k]]

func _companions() -> void:
	var opts := []
	for i in S.party.size():
		var d: Dictionary = S.party[i]
		opts.append(["%s%s  Lv %d   %s" % ["> " if i == S.active else "", d.sp, Data.level(d.xp), Data.MOVES[d.sp][0]], true, _choose_pet.bind(i)])
	opts.append(["Back", true, open_pause])
	ui.menu("Companions", "Pick who comes along. The last name is its special move.", opts, open_pause)

func _choose_pet(i: int) -> void:
	S.active = i
	call_pet()
	resume()

func _quit_title() -> void:
	save_game()
	to_title()

func _help() -> void:
	ui.menu("How to play", """A:  jump, talk, open, fish	X / R2:  bonk or shoot
B:  roll through attacks	Y:  swap bonker / laser pistol
L1:  lock on	L2:  aim down the pistol's scope
R1:  throw a Bonk Orb	Hold A by a rock:  mine it
D-pad up:  eat cooked fish	D-pad down:  companion special
D-pad left / right:  swap companion
Start:  skills, bag, companions, settings

Bonk trees for logs, mine rocks for ore. Forge better bonkers at the anvil.
Weaken critters, then throw an orb to tame them. A repeat catch gives yours XP.
Leaf beats Water, Water beats Fire, Fire beats Leaf.
Fish at the ripples on the lake, then cook at the campfire.
Jump over orange shockwaves. Chests and dungeons hide extra hearts.
Each of the 3 dungeons holds a jetpack power cell. Jump, then hold A to fly.
The pistol reaches far but hits softer; Smitty upgrades it. Its shots come back when you stop firing.
The Odd Jobs board in the village pays coins, orbs and XP.

Keyboard: WASD + mouse, Space jump, E interact, Shift roll, Q orb,
Tab lock on, right mouse aim, X swap weapon, F eat, R special, Z / C swap, Esc menu""", [["Got it", true, open_pause if mode != "title" and player and S.time > 0 else to_title]], Callable())

func _separate() -> void:
	for i in critters.size():
		var a := critters[i]
		if not a.visible: continue
		var pd := (player.position - a.position) * Vector3(1, 0, 1)
		var pm := a.radius() + 0.4
		if pd.length_squared() < pm * pm and pd.length_squared() > 0.0001 and player.roll <= 0 and a.state not in ["lunge", "leap", "caught"]:
			var out := pd.normalized() * (pm - pd.length()) * 0.3
			if a.rank == 0: a.position -= out
			else: player.position = world.move(player.position, player.position + out, 0.45)
		for j in range(i + 1, critters.size()):
			var b := critters[j]
			if not b.visible: continue
			var d := (b.position - a.position) * Vector3(1, 0, 1)
			var m := a.radius() + b.radius()
			if d.length_squared() < m * m and d.length_squared() > 0.0001:
				var push := d.normalized() * (m - d.length()) * 0.25
				if a.rank == 0: a.position -= push
				if b.rank == 0: b.position += push

func _tick_pickups(dt: float) -> void:
	for p in pickups.duplicate():
		var n: Node3D = p.node
		p.t += dt
		n.rotation.y += dt * 4
		var d: Vector3 = player.position + Vector3(0, 0.8, 0) - n.position
		if p.t > 0.45 and (d.length() < 5.5 or p.t > 6) and player.dead <= 0:
			n.position += d.normalized() * minf(d.length(), (10 + p.t * 9) * dt)
			if d.length() < 0.8:
				if p.kind == "key":
					if world.dun: world.dun.keys += 1
					ui.toast("Got the key!", Color("ffd23e"))
				elif p.kind == "heart": S.hp = mini(S.hearts * 2, S.hp + 2)
				else: give(p.kind, 1)
				sfx("coin" if p.kind == "coin" else "pickup", randf_range(0.95, 1.15), -6)
				n.queue_free()
				pickups.erase(p)
		else:
			p.v.y -= 20 * dt
			n.position += p.v * dt
			var g := maxf(world.height(n.position.x, n.position.z), 0) + 0.35
			if n.position.y < g:
				n.position.y = g
				p.v = Vector3(p.v.x * 0.5, -p.v.y * 0.45, p.v.z * 0.5)

func _tick_rings(dt: float) -> void:
	for r in rings.duplicate():
		if r.wait > 0:
			r.wait -= dt
			continue
		r.r += dt * 11
		r.node.scale = Vector3(r.r, 1.15, r.r)
		r.node.set_instance_shader_parameter("fade", clampf((r.max - r.r) / (r.max * 0.4), 0.05, 1))
		if randf() < dt * 45:
			var a := randf() * TAU
			dust(r.pos + Vector3(cos(a), 0, sin(a)) * r.r, 1, 1.5)
		var d := Vector2(player.position.x - r.pos.x, player.position.z - r.pos.z)
		if not r.hit and absf(d.length() - r.r) < 0.6 and player.air < 0.55:
			r.hit = player.hurt(r.dmg, Vector3(d.x, 0, d.y).normalized())
		if r.r > r.max:
			r.node.queue_free()
			rings.erase(r)

func _eye() -> Vector3: return player.position + Vector3(0, 1.7, 0)

## How far down the hero must look to see c.
func _tilt_to(c: Critter) -> float:
	var d := c.position + Vector3(0, 0.75 * c.size, 0) - _eye()
	return -atan2(d.y, Vector2(d.x, d.z).length())

## Start on the critter you were already looking at, if there is one.
func _raise_scope() -> void:
	tilt = 0.05
	sighted = null
	var c := lock if lock else find_target(40)
	if c == null: return
	var d := (c.position - player.position) * Vector3(1, 0, 1)
	if d.normalized().dot(Vector3(-sin(yaw), 0, -cos(yaw))) < 0.86: return
	yaw = atan2(-d.x, -d.z)
	tilt = _tilt_to(c)

## Through the scope the hero is behind the lens, and trees close by must not melt away.
func _show_hero() -> void:
	var seen := scope < 0.5
	player.model.visible = seen
	if pet: pet.visible = seen or pet.position.distance_to(player.position) > 3.5
	RenderingServer.global_shader_parameter_set("near_fade", 1.0 if seen else 0.08)

func _camera(dt: float, st: Vector2) -> void:
	var cs := Input.get_vector("cam_l", "cam_r", "cam_u", "cam_d", 0.12)
	if mode != "play":
		cs = Vector2.ZERO
		mouse = Vector2.ZERO
	if cs: mouse = Vector2.ZERO      # some layouts move the mouse with the stick too, which would turn twice as fast
	var turn: float = conf.camera / 5.0
	if conf.invert: cs.y = -cs.y
	var on := aiming and mode == "play"
	if on and scope <= 0: _raise_scope()
	if on: turn *= Data.PISTOLS[S.pistol].zoom / 58.0 * (0.6 if sighted else 1.0)
	yaw -= (cs.x * absf(cs.x) * 0.6 * dt * 5 + cs.x * dt * 1.4) * turn + mouse.x * 0.0035 * (turn if on else 1.0)
	if on: tilt = clampf(tilt + cs.y * dt * 1.9 * turn + mouse.y * 0.003 * turn, -0.9, 0.9)
	else: pitch = clampf(pitch + cs.y * dt * 1.9 * turn + mouse.y * 0.003, 0.75 if world.dun else -0.1, 1.2)
	mouse = Vector2.ZERO
	var sp := Vector2(player.vel.x, player.vel.z).length()
	var aim := player.position + Vector3(0, 1.55, 0) + (player.vel * Vector3(1, 0, 1) * 0.13).limit_length(1.0)
	var dist := 6.7 + sp * 0.06 + (0.9 if world.dun else 0.0)
	if lock:
		var d := lock.position - player.position
		yaw = lerp_angle(yaw, atan2(-d.x, -d.z), 1 - exp((-16 if on else -6) * dt))
		if on: tilt = lerpf(tilt, _tilt_to(lock), 1 - exp(-16 * dt))
		aim += (d * 0.28).limit_length(3)
		dist = 7.4 + lock.size * 1.2
	elif player.rock:      # step in and to the side, so you see the swing and not a back
		var d := player.position - player.rock.pos
		var a := atan2(d.x, d.z)
		if absf(cs.x) < 0.1: yaw = lerp_angle(yaw, a + (1.05 if angle_difference(a, yaw) > 0 else -1.05), 1 - exp(-2.5 * dt))
		aim -= d * Vector3(0.4, 0, 0.4)
		dist = 5.4
	elif absf(cs.x) < 0.1 and player.roll <= 0:
		yaw -= st.x * dt * 0.7      # drifts round behind you when you strafe
	if boss and boss.angry: dist += 1.6
	if focus.distance_to(aim) > 8: focus = aim
	# quick sideways, lazy upwards, so jumps read as jumps
	var f := 1 - exp(-11 * dt)
	focus = Vector3(lerpf(focus.x, aim.x, f), lerpf(focus.y, aim.y, 1 - exp(-6 * dt)), lerpf(focus.z, aim.z, f))
	arm = lerpf(arm, dist, 1 - exp(-4 * dt))
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var want := focus + back * arm
	want.y = maxf(want.y, maxf(world.height(want.x, want.z), 0) + 0.7)
	for t in [0.35, 0.7]:      # look over a hill, not through it
		var over := focus.lerp(want, t)
		want.y = maxf(want.y, focus.y + (world.height(over.x, over.z) + 0.6 - focus.y) / t)
	cam.position = want
	cam.look_at(focus + Vector3(0, 0.2, 0))
	# down the scope: the lens slides up to the hero's eye
	scope = move_toward(scope, 1.0 if on else 0.0, dt * 6)
	if scope > 0:
		cam.global_transform = cam.global_transform.interpolate_with(Transform3D(Basis.from_euler(Vector3(-tilt, yaw, 0)), _eye()), smoothstep(0, 1, scope))
		sighted = _sight()[1] if scope > 0.5 else null
	_show_hero()
	# conversations: swing round to a two-shot over the hero's shoulder
	if ui.dialog:
		talk_to = {}
		for n in npcs: if n.name == ui.dialog.who: talk_to = n
	var chat: bool = mode == "ui" and not talk_to.is_empty() and (ui.dialog or talk > 0.5)
	talk = move_toward(talk, 1.0 if chat else 0.0, dt * 1.9)
	lens.dof_blur_far_enabled = talk > 0.3
	if talk > 0 and talk_to:
		var d: Vector3 = ((player.position - talk_to.pos) * Vector3(1, 0, 1)).normalized()
		var eye: Vector3 = talk_to.pos + d.rotated(Vector3.UP, -1.0) * 3.4 + Vector3(0, 1.9, 0)
		var shot := Transform3D(Basis.IDENTITY, eye).looking_at(talk_to.pos + d * 0.35 + Vector3(0, 1.5, 0))
		cam.global_transform = cam.global_transform.interpolate_with(shot, smoothstep(0, 1, talk))
		lens.dof_blur_far_distance = 7
		lens.dof_blur_far_transition = 14
	shaking = maxf(0, shaking - dt * 1.9)
	zoom = maxf(0, zoom - dt * 3.5)
	var q := shaking * shaking
	var n := world.noise
	var tt := clock * 1600
	cam.rotate_object_local(Vector3.RIGHT, n.get_noise_2d(tt, 0) * q * 0.09)
	cam.rotate_object_local(Vector3.UP, n.get_noise_2d(tt, 900) * q * 0.09)
	cam.rotate_object_local(Vector3.BACK, n.get_noise_2d(tt, 1800) * q * 0.13)
	cam.fov = lerpf(cam.fov, lerpf(58 + smoothstep(5, 14, sp) * 6 - zoom * 5, Data.PISTOLS[S.pistol].zoom, scope), 1 - exp((-14 - scope * 16) * dt))
