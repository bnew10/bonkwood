extends SceneTree
## Plays the real game through gamepad events and saves screenshots.
## see tests/run.sh; parts run side by side

var out := ""
var g: Node

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	run()

func btn(b: int, hold := 0.06) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		await wait(hold)

func axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 7                      # a real pad on device 0 keeps reporting its resting stick over ours
	e.axis = a as JoyAxis
	e.axis_value = v
	Input.parse_input_event(e)

func wait(s: float) -> void:
	await create_timer(s).timeout

func shot(n: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + n + ".png")

func at(x: float, z: float, yaw := PI) -> void:
	g.player.position = Vector3(x, g.world.height(x, z), z)
	g.yaw = yaw
	if g.pet: g.pet.position = g.player.position + Vector3(1.5, 0, 0)
	await wait(0.7)

func run() -> void:
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await wait(1.2)
	var part: String = OS.get_cmdline_user_args()[1]
	if part == "start":
		await start()
	else:
		g.ui.close()
		g.ui.logo = false
		g.new_game()
		g._pick_starter("Cindercub")
		g.ui.dialog = {}
		g.resume()
		await call(part)
	Engine.time_scale = 1
	print(part, " done. fps ", Engine.get_frames_per_second(), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()

func start() -> void:
	await shot("01_title")
	await btn(0)                      # A on New Adventure
	await wait(0.8)
	await shot("02_start")
	axis(1, -1.0)                     # walk to the elder with the stick
	await until(func(): return g.prompt.get("text", "") == "Talk")
	axis(1, 0.0)
	check(g.prompt.get("text", "") == "Talk", "stick walks you to Bonkley")
	await btn(0)
	await wait(0.9)
	await shot("03_dialog")
	await talk()
	check(g.ui.panel != null, "starter choice opens")
	await wait(0.3)
	await shot("04_starter")
	for i in 2:
		await btn(12)
		await wait(0.1)
	await btn(0)
	await wait(0.3)
	await talk()
	check(g.mode == "play" and g.S.party.size() == 1 and g.S.party[0].sp == "Cindercub" and g.S.quest == 1, "picked Cindercub with the D-pad")
	await at(0, 27, 0.6)
	await shot("05_meadow")
	# fight the nearest critter with real button presses
	var c: Node = g.critters[0]
	await at(c.position.x, c.position.z + 3, 0)
	await btn(9)
	check(g.lock != null, "L1 locks on")
	for i in 3:
		await btn(2)
		await wait(0.12)
	await shot("06_fight")
	for i in 14:
		await btn(2)
		await wait(0.2)
	g.open_pause()
	g.ui.close()
	g.ui.cancel = Callable()
	g._quit_title()
	await wait(0.5)
	await shot("06b_continue")
	await btn(0)                      # A on Continue
	await wait(0.5)
	check(g.mode == "play" and g.S.party.size() == 1 and g.pet != null, "Continue brings the adventure back")

func places() -> void:
	for spot in [["07_forest", -50.0, 6.0, 1.4], ["08_quarry", 48.0, 4.0, -1.6], ["09_lake", 16.0, 42.0, 2.2], ["10_volcano", 0.0, -38.0, 0.0], ["11_guardian", -62.0, 7.0, 1.5]]:
		g.S.hp = 8
		await at(spot[1], spot[2], spot[3])
		g.player.safe = 0
		await shot(spot[0])
	g.player.safe = 30
	g.S.quest = 3
	g.world.open_gate()
	await at(0, -60, 0)
	await wait(1.5)
	await shot("12_king")

func menus() -> void:
	g.S.items = {"orb": 5, "log": 12, "copper": 9, "coin": 40, "fish": 2, "meal": 3}
	await at(8.0, 0.5, 0)
	await btn(6)
	await wait(0.4)
	await shot("13_pause")
	check(g.mode == "ui" and g.ui.panel != null, "Start opens the pause menu")
	g._help()
	await wait(0.3)
	await shot("13b_help")
	g.open_pause()
	await wait(0.3)
	await btn(1)
	await wait(0.4)
	check(g.mode == "play", "B closes it")
	g._talk_smith()
	await wait(0.4)
	await shot("14_smith")
	g.ui.close()
	g._quit_title()
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string("[1, 2")
	f.close()
	g.continue_game()
	check(g.mode == "title" and g.ui.panel != null and FileAccess.file_exists("user://save.json"), "a corrupt save is reported, not loaded or deleted")

func key(k: int, down: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.keycode = k as Key
	e.pressed = down
	e.echo = echo
	Input.parse_input_event(e)

## One Deck press as it arrives in Desktop Mode, where Steam also types a key for it, a little late and repeating.
func ghosted(b: int, k: int, hold := 0.1) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.03)
		key(k, down)
		if down:
			for i in int(hold / 0.04):
				await wait(0.04)
				key(k, true, true)
	await wait(0.1)

func focused() -> String:
	var f := root.gui_get_focus_owner() as Button
	return f.text if f else ""

func controls() -> void:
	await at(0, -3.5, 0)
	check(g.prompt.get("text", "") == "Talk", "standing by Bonkley")
	var flipped := [false]
	var watch := func(): if not g.pad: flipped[0] = true
	process_frame.connect(watch)
	await ghosted(JOY_BUTTON_A, KEY_ENTER, 0.6)
	process_frame.disconnect(watch)
	check(not flipped[0], "A never shows keyboard prompts")
	g.ui.dialog = {}
	g.resume()
	await at(0, 12, 0)
	await ghosted(JOY_BUTTON_B, KEY_ESCAPE)
	check(g.mode == "play", "B rolls without opening the pause menu")
	g.resume()
	await wait(0.6)
	await ghosted(JOY_BUTTON_Y, KEY_SPACE)
	check(g.player.position.y - g.world.height(g.player.position.x, g.player.position.z) < 0.05, "Y swaps weapons without jumping")
	check(g.player.gun, "Y draws the pistol")
	await btn(3)
	check(not g.player.gun, "and puts it away")
	g.ui.close()
	g.open_pause()
	await wait(0.3)
	await ghosted(JOY_BUTTON_DPAD_DOWN, KEY_DOWN, 0.8)
	check(focused().begins_with("Companions"), "a held D-pad press moves one row: " + focused())
	await ghosted(JOY_BUTTON_DPAD_UP, KEY_UP)
	check(focused() == "Resume", "and one row back: " + focused())
	for v in [0.5, 0.75, 0.6, 0.5, 0.7, 0.45, 0.8]:
		axis(JOY_AXIS_LEFT_Y, v)
		await wait(0.05)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	await wait(0.1)
	check(focused().begins_with("Companions"), "a wobbly stick push moves one row: " + focused())
	await shot("16_pause")
	g.settings()
	await wait(0.3)
	for i in 3: await ghosted(JOY_BUTTON_DPAD_RIGHT, KEY_RIGHT, 0.3)
	check(g.conf.camera == 8 and focused().contains("8"), "sensitivity goes up one step a press: " + focused())
	await shot("16_settings")
	var turned := []
	for n in [2, 8]:
		g.set_conf(n - g.conf.camera, "camera")
		g.ui.close()
		g.resume()
		var from: float = g.yaw
		axis(JOY_AXIS_RIGHT_X, 1.0)
		await wait(0.5)
		axis(JOY_AXIS_RIGHT_X, 0.0)
		await wait(0.1)
		turned.append(absf(g.yaw - from))
	check(turned[1] > turned[0] * 3, "a higher setting turns the camera faster: %.2f, %.2f" % turned)
	var pace := []
	for n in [2, 5, 9]:
		g.conf.move = n
		await at(0, 14, 0)
		axis(JOY_AXIS_LEFT_X, 0.5)
		await wait(0.5)
		pace.append(Vector2(g.player.vel.x, g.player.vel.z).length())
		axis(JOY_AXIS_LEFT_X, 0.0)
		await wait(0.2)
	check(pace[0] < pace[1] * 0.7 and pace[2] > pace[1] * 1.3, "a half push runs faster at a higher move setting: %.1f %.1f %.1f" % pace)
	g.conf.move = 5
	var tilt := []
	for n in [0, 1]:
		g.conf.invert = n
		g.pitch = 0.5
		axis(JOY_AXIS_RIGHT_Y, 1.0)
		await wait(0.15)
		axis(JOY_AXIS_RIGHT_Y, 0.0)
		await wait(0.05)
		tilt.append(g.pitch - 0.5)
	check(tilt[0] > 0 and tilt[1] < 0, "invert flips the camera's up and down")
	var cf := ConfigFile.new()
	check(cf.load("user://settings.cfg") == OK and cf.get_value("controls", "camera") == 8, "the setting is saved")
	# a real keyboard still works, and hands back to the pad
	key(KEY_W, true)
	await wait(0.1)
	key(KEY_W, false)
	check(not g.pad, "typing letters shows keyboard prompts")
	key(KEY_ESCAPE, true)
	await wait(0.1)
	key(KEY_ESCAPE, false)
	check(g.ui.panel != null, "Esc opens the pause menu on a keyboard")
	await wait(0.3)
	key(KEY_DOWN, true)
	await wait(0.1)
	key(KEY_DOWN, false)
	check(focused().begins_with("Companions"), "arrows move the menu on a keyboard: " + focused())
	await btn(JOY_BUTTON_B)
	check(g.pad and g.mode == "play", "the pad takes over again")
	for kind in ["stick", "button"]:
		key(KEY_W, true)
		await wait(0.1)
		key(KEY_W, false)
		await wait(0.4)
		var from: Vector3 = g.player.position
		if kind == "stick":
			axis(JOY_AXIS_LEFT_Y, 1.0)
			await wait(0.5)
			axis(JOY_AXIS_LEFT_Y, 0.0)
			check(g.player.position.distance_to(from) > 1.0, "the first stick push after a keyboard counts")
		else:
			await btn(JOY_BUTTON_B)
			check(g.player.roll > 0, "the first button press after a keyboard counts")
		await wait(0.8)
	g._quit_title()
	await wait(0.6)
	await shot("16_title")

func until(cond: Callable, limit := 5.0) -> void:
	var end := Time.get_ticks_msec() + limit * 1000
	while not cond.call() and Time.get_ticks_msec() < end: await process_frame

## Mashes A until the conversation is over.
func talk() -> void:
	for i in 20:
		if g.ui.dialog.is_empty(): return
		await btn(0)
		await wait(0.15)

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)

func near(kind: String) -> Object:
	for p in g.world.props:
		if p.kind == kind and p.dead <= 0: return p
	return null

func mash(n: int) -> void:
	for i in n:
		await btn(2, 0.03)
		await wait(0.12)

func kill(c: Node) -> void:
	while is_instance_valid(c) and c.alive(): c.hurt(500.0, Vector3.ZERO)

func rules() -> void:
	# chop a tree with real presses, then collect the logs
	var t = near("tree")
	await at(t.pos.x, t.pos.z + 1.6, 0)
	g.player.facing = Vector3(0, 0, -1)
	for i in 5: if t.dead <= 0: await mash(3)
	await wait(1.6)
	check(t.dead > 0 and g.item("log") >= 2, "tree falls and drops logs: %s" % [g.S.items])
	var o = near("gold")
	await beside(o)
	pad(0, true)
	await wait(0.5)
	check(o.hp == o.maxhp and g.player.rock == null, "gold is locked below its mining level")
	pad(0, false)
	# forge through the menu with the pad
	g.S.items.log = 8
	await at(9.0, 0.6, 0)
	await btn(0)
	await wait(0.2)
	await btn(0)
	await wait(0.2)
	check(g.S.weapon == 1 and g.S.quest == 2 and g.item("log") == 0, "smith forges the club, quest moves on")
	# catching: take a wild one to 1 hp, throw until it sticks
	await wait(0.3)
	var c = null
	for q in g.critters: if q.sp == "Blobbo": c = q
	var tries := 0
	g.S.items.orb = 30
	while g.S.party.size() < 2 and tries < 12:
		tries += 1
		if not is_instance_valid(c):
			for q in g.critters: if q.sp == "Blobbo": c = q
		if g.pet: g.pet.set_state("cool", 9)      # or it bonks the target before the orb lands
		await at(c.position.x, c.position.z + 5, 0)
		c.hp = 1.0
		if g.pet: g.pet.set_state("cool", 9)
		g.lock = c
		await btn(10)
		await wait(3.2)
	check(g.S.party.size() == 2, "caught a Blobbo in %d throws, orbs left %d" % [tries, g.item("orb")])
	await btn(14)
	await wait(0.2)
	check(g.pet != null and g.pet.sp == "Blobbo", "D-pad swaps companion")

func fishing() -> void:
	var s = g.spots[0]
	var out_dir: Vector3 = (s.position - Vector3(0, 0, 54)).normalized()
	await at(s.position.x + out_dir.x * 2.6, s.position.z + out_dir.z * 2.6, 0)
	for q in g.critters.duplicate():
		if q.zone >= 0: q.position = Vector3(0, 0, -44)
	check(g.prompt.get("text", "") == "Fish", "fishing prompt shows at the shore")
	await btn(0)
	var until := Time.get_ticks_msec() + 9000
	while g.item("fish") < 2 and Time.get_ticks_msec() < until:
		await process_frame
		if g.fishing and g.fishing.bite: await btn(0, 0.03)
	await shot("15_fishing")
	check(g.item("fish") >= 2, "caught fish: %d" % g.item("fish"))
	g.fishing = {}
	await at(0, 9.0, 0)
	for i in 14:
		if g.item("fish"): await btn(0)
		await wait(0.15)
	check(g.item("fish") == 0 and g.S.xp.get("Cooking", 0) > 0, "cooked the fish, meals %d" % g.item("meal"))
	g.S.items.meal = 1
	g.S.hp = 2
	await btn(11)
	check(g.S.hp > 2 and g.item("meal") == 0, "eating heals")
	# jump, roll
	await at(4, 17, 0)
	await btn(0)
	await wait(0.1)
	check(g.player.air > 0.2, "jump leaves the ground")
	await wait(0.9)
	await btn(1)
	check(g.player.roll > 0 and not g.player.hurt(1, Vector3.ZERO), "roll dodges damage")

func pad(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b as JoyButton
	e.pressed = down
	Input.parse_input_event(e)

## Jump, then hold A. Returns how high it went and how long the jets burned.
func fly(s: float) -> Vector2:
	var top := 0.0
	var burn := 0.0
	await btn(0)
	await wait(0.12)
	pad(0, true)
	var end: float = g.clock + s
	var last: float = g.clock
	while g.clock < end:
		await process_frame
		top = maxf(top, g.player.air)
		if g.player.flying: burn += g.clock - last
		last = g.clock
	pad(0, false)
	return Vector2(top, burn)

func focus_on(label: String) -> void:
	for i in 6:
		if label in focused(): return
		await btn(12)

## Walks the whole island on a grid, through the game's own collision, from the village green. Gives each spot the spots it can be reached from.
func flood() -> Dictionary:
	var w = g.world
	var seen := {Vector2i(0, 2): true}
	var todo := [Vector2i(0, 2)]
	var back := {}
	while todo:
		var c: Vector2i = todo.pop_back()
		var from := Vector3(c.x, w.height(c.x, c.y), c.y)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			var at_ := from
			for k in 8:      # in strides short enough not to skip over a cliff
				var to: Vector3 = at_ + Vector3(d.x, 0, d.y) * 0.125
				to = w.move(at_, to, 0.45)
				at_ = Vector3(to.x, w.height(to.x, to.z), to.z)
			if Vector2(at_.x - n.x, at_.z - n.y).length() > 0.3 or w.height(n.x, n.y) < -0.5 or n.length() > 94: continue
			back.get_or_add(n, []).append(c)
			if seen.has(n): continue
			seen[n] = true
			todo.append(n)
	return back

## The bot's map, so that it goes round cliffs as a person would.
var routes: AStar3D
func survey() -> void:
	routes = AStar3D.new()
	var back := flood()
	var id := func(c: Vector2i) -> int: return (c.x + 100) * 201 + c.y + 100
	for c in back.keys() + [Vector2i(0, 2)]: routes.add_point(id.call(c), Vector3(c.x, g.world.height(c.x, c.y), c.y))
	for n in back: for c in back[n]: routes.connect_points(id.call(c), id.call(n), false)

func _ways_out(o: Vector3) -> int:
	var free := 0
	for a in 16:
		var p := o
		for k in 25:
			var q: Vector3 = g.world.move(p, p + Vector3(sin(a * TAU / 16), 0, cos(a * TAU / 16)) * 0.08, 0.45)
			p = Vector3(q.x, g.world.height(q.x, q.z), q.z)
		if Vector2(p.x - o.x, p.z - o.z).length() > 1.0: free += 1
	return free

func land() -> void:
	var w = g.world
	for q in w.props: if q.kind in ["tree", "oak", "stone", "copper", "iron", "gold", "pot"]: q.solid = false      # these can be bonked away
	w.open_gate()
	var back := flood()
	var seen := back.duplicate()
	seen[Vector2i(0, 2)] = true
	var home := {Vector2i(0, 2): true}
	var todo := [Vector2i(0, 2)]
	while todo: for c in back.get(todo.pop_back(), []): if not home.has(c):
		home[c] = true
		todo.append(c)
	var lost := seen.keys().filter(func(c): return not home.has(c))
	check(lost.size() < 4, "nowhere you can walk to traps you: %d of %d, e.g. %s" % [lost.size(), seen.size(), lost.slice(0, 5)])
	# a cliff face with a tree at its foot once held you for good: push every way in turn (find a new spot if the land changes)
	for q in w.props: if q.kind in ["tree", "oak", "stone", "copper", "iron", "gold"]: q.solid = true
	var o := Vector3(-61.3, w.height(-61.3, -24.5), -24.5)
	check(w.cliff(o.x, o.z) and _ways_out(o) == 0, "the test spot is still a pinned one")
	g.player.position = o
	for k in 24:
		if Vector2(g.player.position.x - o.x, g.player.position.z - o.z).length() > 1.0: break
		axis(0, sin(k * 2.4))
		axis(1, cos(k * 2.4))
		await wait(0.6)
	axis(0, 0)
	axis(1, 0)
	check(Vector2(g.player.position.x - o.x, g.player.position.z - o.z).length() > 1.0, "you can scramble out of it")
	var near_ := func(p: Vector2, r: int) -> bool:
		for x in range(-r, r + 1): for y in range(-r, r + 1): if seen.has(Vector2i(p.round()) + Vector2i(x, y)): return true
		return false
	for q in w.props: if q.kind == "chest": check(w.slope(q.pos.x, q.pos.z).length() < 0.6 and q.pos.y > 0.6 and near_.call(Vector2(q.pos.x, q.pos.z), 2), "chest at %s can be walked to" % Vector2(q.pos.x, q.pos.z))
	for id in load("res://scripts/dungeon.gd").ALL: check(near_.call(g.outside(id), 1), "the %s door can be walked to" % id)
	for k in Data.GUARDIANS: check(near_.call(Data.GUARDIANS[k].pos, 1), "the %s guardian can be walked to" % k)
	check(near_.call(w.ARENA, 1), "the King's arena can be walked to")
	var worst := 0.0
	for s in w.PATHS: for k in s.size() - 1: for i in 40:
		var p: Vector2 = s[k].lerp(s[k + 1], i / 40.0)
		var q: Vector2 = s[k].lerp(s[k + 1], (i + 1) / 40.0)
		worst = maxf(worst, absf(w.height(q.x, q.y) - w.height(p.x, p.y)) / p.distance_to(q))
		if w.height(p.x, p.y) < 0.3: worst = 9.0
	check(worst < 0.8, "paths are dry and never steeper than %.0f degrees" % rad_to_deg(atan(worst)))
	for v in [["40_west", -20, -6, 0.9], ["41_peak", -37, -45, 2.6], ["45_gorge", -4, -27, 0.0], ["46_cliff", -46, 40, 1.2], ["42_east", 28, 2, -1.2], ["43_stream", -30, 66, 0.6], ["44_south", 14, 34, 2.8]]:
		await at(v[1], v[2], v[3])
		await wait(0.4)
		await shot(v[0])

func beside(q: Object) -> void:
	var best := Vector3.ZERO
	for a in 16:
		var p: Vector3 = q.pos + Vector3(sin(a * TAU / 16), 0, cos(a * TAU / 16)) * (q.r + 0.9)
		p.y = g.world.height(p.x, p.z)
		if g.world.move(p, p, 0.45).distance_to(p) < 0.01 and (best == Vector3.ZERO or absf(p.y - q.pos.y) < absf(best.y - q.pos.y)): best = p
	await at(best.x, best.z, 0)

func mining() -> void:
	var p = g.player
	for c in g.critters.duplicate(): if c.rank == 0: kill(c)
	var q = near("copper")
	await beside(q)
	check(g.prompt.get("text", "") == "Hold to mine", "a rock offers to be mined: " + g.prompt.get("text", ""))
	await shot("50_offer")
	for i in 3: await btn(2)
	await wait(0.4)
	check(q.hp == q.maxhp, "the bonker does not mine")
	g.S.xp.Mining = 0
	pad(0, true)
	await wait(0.15)
	check(p.rock == q and p.pick.visible and not p.weapon.visible, "holding A takes out the pick")
	var far := [0.0, 0.0]
	var from: Vector3 = p.position - q.pos
	axis(0, 1.0)
	axis(1, 1.0)
	for i in 14:
		await wait(0.1)
		q.hp = q.maxhp
		far[0] = maxf(far[0], Vector2(p.position.x - q.pos.x, p.position.z - q.pos.z).length() - q.r)
		if i in [1, 3, 5, 7]: await shot("51_mine%d" % i)
	axis(0, 0.0)
	axis(1, 0.0)
	var now: Vector3 = p.position - q.pos
	check(far[0] < 1.6, "a full stick push cannot leave the rock: %.2f m out" % far[0])
	check(absf(Vector2(from.x, from.z).angle_to(Vector2(now.x, now.z))) > 0.3, "it walks you round the rock instead")
	check((p.facing * Vector3(1, 0, 1)).dot(-now.normalized()) > 0.9, "always facing it")
	for i in 10:
		await wait(0.1)
		q.hp = q.maxhp
		await shot("52_flip%d" % i)
	pad(0, false)
	await wait(0.15)
	check(p.rock == null and p.weapon.visible and not p.pick.visible, "letting go stops and brings the bonker back")
	q.hp = q.maxhp
	pad(0, true)
	await until(func(): return q.dead > 0, 8.0)
	await wait(0.3)
	await shot("53_cheer")
	pad(0, false)
	await wait(2.0)
	check(q.dead > 0 and g.item("copper") >= 2 and p.rock == null and not p.pick.visible, "the rock breaks into ore, and the pick goes away: %s" % g.S.items)
	q = null
	for r in g.world.props: if r.kind == "copper" and r.dead <= 0: q = r
	await beside(q)
	pad(0, true)
	await wait(0.3)
	p.safe = 0
	p.hurt(1, Vector3.ZERO)
	await wait(0.2)
	check(p.rock == null and p.weapon.visible, "a hit knocks you off the rock")
	pad(0, false)
	await wait(0.2)
	pad(0, true)
	await wait(0.3)
	await btn(1)
	check(p.rock == null and p.roll > 0, "a roll gets you out")
	pad(0, false)

func scope() -> void:
	var p = g.player
	p.safe = 999
	for c in g.critters.duplicate(): if c.rank == 0: kill(c)
	g.pet.hp = 0
	g.pet_faint()
	await at(0, 33, 0)
	axis(4, 1.0)
	await wait(0.4)
	check(g.scope == 0 and p.model.visible, "L2 does nothing with the bonker out")
	axis(4, 0.0)
	await btn(3)
	var foe = null
	for a in 32:      # somewhere 22 m off with nothing in between
		var d := Vector3(sin(a * TAU / 32), 0, cos(a * TAU / 32))
		var clear := true
		for k in range(2, 100):
			var q: Vector3 = p.position + Vector3(0, 1.6, 0) + d * k * 0.23
			q.y = lerpf(q.y, g.world.height(p.position.x + d.x * 22, p.position.z + d.z * 22) + 0.9, k / 100.0)
			for side in [-0.4, 0.0, 0.4]: if g.world.shot_stops(q + d.cross(Vector3.UP) * side): clear = false
		if clear and foe == null and g.world.height(p.position.x + d.x * 22, p.position.z + d.z * 22) > 1:
			foe = g.spawn("Rokko", 20, Vector2(p.position.x + d.x * 22, p.position.z + d.z * 22))
			g.yaw = atan2(-d.x, -d.z)
	foe.set_state("cool", 99)
	foe.hp = 500
	foe.maxhp = 500
	for t in 4:
		g.S.pistol = t
		p.set_pistol(t)
		axis(4, 1.0)
		await wait(0.7)
		await shot("60_scope%d" % t)
		if t == 0: check(g.scope == 1 and not p.model.visible and g.sighted == foe, "L2 looks down the scope at what was ahead, %.0f m off" % foe.flat_to(p.position).length())
		var hp: float = foe.hp
		await btn(2)
		await wait(0.9)
		check(foe.hp < hp, "%s hits it from there" % Data.PISTOLS[t].name)
		axis(4, 0.0)
		await wait(0.5)
	check(g.scope == 0 and p.model.visible, "letting go brings the hero back")
	axis(4, 1.0)
	await wait(0.4)
	var y: float = g.yaw
	axis(JOY_AXIS_RIGHT_X, 1.0)
	await wait(0.6)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	check(absf(g.yaw - y) > 0.1 and g.sighted == null, "the right stick aims: %.2f rad" % (g.yaw - y))
	foe.set_state("cool", 99)
	await btn(9)
	await wait(0.6)
	check(g.lock == foe and g.sighted == foe, "L1 pulls the scope onto the target")
	await btn(1)
	await wait(0.1)
	check(not g.aiming or p.roll <= 0, "rolling lowers the scope")
	g.lock = null
	await at(-50, 6, 0)
	await wait(0.5)
	await shot("61_forest")
	g.enter_dungeon("cellar")
	await wait(0.8)
	await shot("62_dungeon")
	g._quit_title()
	await wait(0.2)
	check(p.model.visible, "the title shows the hero")
	axis(4, 0.0)

func pistol() -> void:
	var p = g.player
	p.safe = 999
	for c in g.critters.duplicate(): if c.rank == 0: kill(c)
	g.pet.hp = 0
	g.pet_faint()
	await at(4, 17, 0)
	p.facing = Vector3(0, 0, -1)
	await btn(3)
	check(p.gun and p.pistol.visible and not p.weapon.visible, "Y draws the pistol")
	var foe = g.spawn("Rokko", 20, Vector2(4, 7))
	foe.set_state("cool", 9)
	var hp: float = foe.hp
	await btn(2)
	await wait(0.6)
	check(foe.hp < hp and foe.flat_to(p.position).length() > 6, "a shot lands 10 m away: %.0f damage" % (hp - foe.hp))
	await wait(1.0)
	pad(2, true)
	await wait(1.0)
	await shot("31_pistol")
	await wait(1.2)
	check(p.ammo < 1, "holding X empties the clip")
	pad(2, false)
	await wait(2.6)
	check(p.ammo == p.clip(), "it recharges when you stop")
	var soft: float = Data.PISTOLS[0].dmg
	g.S.items.merge({"copper": 8, "coin": 15}, true)
	g._talk_smith()
	await wait(0.4)
	await shot("32_smith")
	await focus_on("Copper Repeater")
	await btn(0)
	await wait(0.3)
	check(g.S.pistol == 1 and g.item("copper") == 0 and p.clip() == 10 and Data.PISTOLS[1].dmg > soft, "Smitty upgrades the pistol for ore and coins")
	g.save_game()
	g.S.pistol = 0
	g.load_game()
	check(g.S.pistol == 1, "the upgrade is saved")
	kill(foe)
	var tree = null
	for q in g.world.props: if q.kind == "tree" and (tree == null or q.pos.length() < tree.pos.length()): tree = q
	var side: Vector3 = tree.pos + Vector3(0, 0, 4)
	await at(side.x, side.z, 0)
	p.facing = Vector3(0, 0, -1)
	foe = g.spawn("Rokko", 20, Vector2(tree.pos.x, tree.pos.z - 4))
	foe.set_state("cool", 9)
	hp = foe.hp
	var bark: float = tree.hp
	await btn(2)
	await wait(0.6)
	check(foe.hp == hp and tree.hp == bark, "trees stop shots and are not chopped by them")
	kill(foe)
	await btn(3)
	check(not p.gun and p.weapon.visible, "Y puts it away")

func flight() -> void:
	var p = g.player
	p.safe = 999
	for c in g.critters.duplicate(): if c.rank == 0: kill(c)
	await at(4, 17, 0)
	var r := await fly(1.5)
	check(g.cells() == 0 and r.y == 0 and r.x < 2.6, "no cell, no flight: top %.1f m" % r.x)
	await wait(1.0)
	var air := []
	for id in ["cellar", "vault", "crypt"]:
		g.S.gone.append("loot_" + id)
		p.fuel = p.tank()
		await at(4, 17, 0)
		r = await fly(minf(p.tank() + 0.8, 7.0))
		air.append(r)
		if id == "cellar":
			check(r.x > 4, "first cell lifts you: top %.1f m" % r.x)
			await until(func(): return p.air < 0.05)
			await wait(1.2)
			check(p.fuel > p.tank() - 0.05, "fuel comes back on the ground")
		await until(func(): return p.air < 0.05)
	check(air[0].y < air[1].y and air[1].y < air[2].y and air[2].y > 6.5, "each cell flies longer, the third for ever: %.1f, %.1f, %.1f+ s" % [air[0].y, air[1].y, air[2].y])
	check(air[2].x < 14.5, "there is a ceiling: %.1f m" % air[2].x)
	p.fuel = p.tank()
	await at(4, 17, 0)
	fly(2.2)
	await wait(1.0)
	axis(1, -1.0)
	await wait(0.9)
	await shot("30_flight")
	axis(1, 0.0)
	await until(func(): return p.air < 0.05)
	# out of fuel over deep water
	var deep := Vector3.ZERO
	for a in 64:
		for d in range(30, 94, 2):
			var q := Vector3(cos(a * TAU / 64) * d, 0, sin(a * TAU / 64) * d)
			if g.world.height(q.x, q.z) < -1.5: deep = q
	var shore: Vector3 = p.position
	p.dry = shore
	p.position = Vector3(deep.x, 1.5, deep.z)
	p.aloft = true
	p.vy = -2
	p.air = 3
	g.save_game()
	check(Vector2(g.S.pos[0], g.S.pos[1]).distance_to(Vector2(shore.x, shore.z)) < 0.1, "saving over the sea keeps you ashore")
	await wait(1.2)
	check(p.position.distance_to(shore) < 1.0 and not p.aloft, "dropping in deep water puts you back on shore")
	# no way over the gate or the rim of the King's arena while it is shut
	var arena: Vector2 = g.world.ARENA
	var leaks := []
	for a in 180:
		var dir := Vector2(sin(a * TAU / 180), cos(a * TAU / 180))
		var q := Vector3(arena.x + dir.x * 34, 0, arena.y + dir.y * 34)
		if Vector2(q.x, q.z).length() > 94: continue
		for k in 400:
			var step := q - Vector3(dir.x, 0, dir.y) * 0.13
			step.y = maxf(g.world.height(q.x, q.z), 0) + 13
			q = g.world.move(Vector3(q.x, step.y, q.z), step, 0.45, true)
		if Vector2(q.x, q.z).distance_to(arena) < 15: leaks.append(a * 2)
	check(leaks.is_empty(), "nobody flies into the King's arena early: leaks at %s" % str(leaks))

## The companion has to move like an animal, not a strobe light: watch it frame by frame while the hero walks about.
func follow() -> void:
	g.player.safe = 999
	for c in g.critters.duplicate(): if c.rank == 0: kill(c)
	for sp in ["Cindercub", "Blobbo", "Flapbat", "Rokko"]:
		g.S.party[0].sp = sp
		g._choose_pet(0)
		for push in [0.45, 1.0]:
			await at(0, 30, 0)
			axis(1, push * -1.0)
			await wait(0.8)
			var stops := 0
			var pops := 0
			var spins := 0
			var was: float = g.pet.speed
			var y: float = g.pet.body.position.y
			var turn: float = g.pet.model.rotation.y
			var frames := 0
			var end: float = g.clock + 3.0
			while g.clock < end:
				if g.clock > end - 1.5: axis(0, push * 0.7)
				await process_frame
				frames += 1
				if absf(g.pet.speed - was) > 2.5: stops += 1
				if absf(g.pet.body.position.y - y) > 0.04 + 16.0 / maxf(Engine.get_frames_per_second(), 20): pops += 1
				if absf(angle_difference(g.pet.model.rotation.y, turn)) > 0.35: spins += 1
				was = g.pet.speed
				y = g.pet.body.position.y
				turn = g.pet.model.rotation.y
			axis(0, 0.0)
			axis(1, 0.0)
			check(stops + pops + spins <= 2, "%s follows smoothly at %d%% stick: %d speed jumps, %d hop jumps, %d snaps in %d frames, %.1f m away" % [sp, push * 100, stops, pops, spins, frames, g.pet.flat_to(g.player.position).length()])

func bosses() -> void:
	g.S.quest = 2
	for q in g.critters.duplicate():
		if q.rank == 1: kill(q)
	check(g.S.quest == 3 and g.S.hearts == 7, "three guardians open the gate, +3 hearts")
	await wait(0.3)
	g.save_game()
	g.S.xp["Bonking"] = 9999
	g.load_game()
	check(g.S.xp.get("Bonking", 0) < 9999 and g.S.gone.size() == 3 and g.S.party.size() == 1, "save round trip")
	# walk through the open gate for real
	g.player.safe = 99
	await at(0, -50, 0)
	axis(1, -1.0)
	await wait(1.1)
	axis(1, 0.0)
	check(g.player.position.z < -55, "gate lets you in: z %.1f" % g.player.position.z)
	await wait(3.0)
	check(g.boss.angry, "king wakes up")
	g.player.safe = 0
	await wait(2.5)
	await shot("16_kingfight")
	g.player.safe = 0
	g.S.hp = 1
	g.player.hurt(3, Vector3.ZERO)
	await wait(3.1)
	check(g.S.hp == 14 and g.player.position.z > 0 and g.boss.hp == g.boss.maxhp, "death sends you home and resets the king")
	g.player.safe = 99
	await at(0, -62, 0)
	await wait(1.0)
	g.boss.hurt(g.boss.maxhp * 0.6, Vector3.ZERO)
	await wait(0.4)
	check(g.boss.enraged, "king rages at half health")
	await shot("17_rage")
	kill(g.boss)
	await wait(4.4)
	check(g.S.quest == 4 and g.mode == "ui", "win screen")
	await shot("18_win")

## Average main-thread cost per frame while playing, busiest spots. Run alone for a fair number.
func perf() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for p in [["village", 0.0, 3.0], ["forest", -50.0, 6.0], ["quarry", 48.0, 4.0], ["lake", 16.0, 42.0], ["dungeon", 0.0, 0.0]]:
		g.S.hp = 8
		if p[0] == "dungeon":
			g.enter_dungeon("vault")
			await wait(0.7)
		else: await at(p[1], p[2], 0)
		g.player.safe = 99
		var logic := 0.0
		var draw := 0.0
		for i in 240:
			await process_frame
			logic += Performance.get_monitor(Performance.TIME_PROCESS)
			draw += RenderingServer.get_frame_setup_time_cpu() / 1000.0
		print("%s: process %.2f ms, render setup %.2f ms, fps %d, draws %d" % [p[0], logic / 240 * 1000, draw / 240 * 1000, Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

## Every frame's time during real play, with the shipped vsync. Run on the Deck.
func frames() -> void:
	print("screen %.0f Hz, vsync mode %d" % [DisplayServer.screen_get_refresh_rate(), DisplayServer.window_get_vsync_mode()])
	var data = load("res://scripts/data.gd")
	g.player.safe = 999
	for p in [["village", 0.0, 3.0], ["forest", -50.0, 6.0], ["quarry", 48.0, 4.0], ["lake", 16.0, 42.0], ["peak", -36.0, -45.0]]:
		await at(p[1], p[2], 0)
		await lap(p[0] + ", standing", 2.0)
		axis(JOY_AXIS_RIGHT_X, 0.5)
		await lap(p[0] + ", looking round", 3.0)
		axis(JOY_AXIS_RIGHT_X, 0.0)
	g.player.swap_weapon()
	await at(-50, 6, 0)
	axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await lap("raising the scope", 1.0)
	axis(JOY_AXIS_RIGHT_X, 0.5)
	await lap("scope, looking round", 2.0)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	g.player.swap_weapon()
	await at(0, 24, 0)
	for k in 2:
		for sp in data.MOVES:
			g.S.party[0].sp = sp
			g._choose_pet(0)
			g.special_cd = 0
			await wait(0.25)
			btn(12)
			await lap("special %s, use %d" % [sp, k + 1], 0.8)
	g.open_pause()
	await lap("pause menu", 1.5)
	g.ui.close()
	g.save_game()
	g.begin()
	await lap("just after loading", 1.5)

func lap(what: String, s: float) -> void:
	var ms: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := last + s * 1e6
	while last < end:
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
	var n := ms.size()
	var sum := 0.0
	for m in ms: sum += m
	ms.sort()
	print("%-34s avg %3.0f fps   typical %.1f ms   worst 1%% %.1f   worst %.1f   over 20 ms: %d of %d" % [what, 1000.0 * n / sum, ms[n / 2], ms[int(n * 0.99)], ms[-1], ms.filter(func(m): return m > 20).size(), n])

# --- a bot that plays the whole game with stick and buttons, fast-forwarded -----------------------

var stuck := 0.0
var stuck_at := Vector3.ZERO
var deaths := 0
var dodge := 0.0
var was_dead := false
var beat := 0.0

func log_t(what: String) -> void:
	print("%5.1f min  %s  | bonk %d wood %d mine %d  hearts %d  weapon %d  deaths %d  coins %d" % [g.S.time / 60, what, g.lv("Bonking"), g.lv("Woodcutting"), g.lv("Mining"), g.S.hearts, g.S.weapon, deaths, g.item("coin")])

## One decision: walk at a point, swing when close, roll when something winds up, eat when low.
func drive(goal: Vector3, reach: float, swing: bool) -> void:
	var p = g.player
	if p.dead > 0 and not was_dead: deaths += 1
	was_dead = p.dead > 0
	if g.S.time > beat:
		beat = g.S.time + 30
		print("        %.1f min at %s going to %s reach %.1f hp %d mode %s prompt %s fishing %s" % [g.S.time / 60, p.position.round(), goal.round(), reach, g.S.hp, g.mode, g.prompt.get("text", "-"), not g.fishing.is_empty()])
	g.yaw = 0.0
	var d: Vector3 = (goal - p.position) * Vector3(1, 0, 1)
	var v := d.normalized()
	if routes and (d.length() > 4 or absf(g.world.height(goal.x, goal.z) - p.position.y) > 1.3):
		var way := routes.get_point_path(routes.get_closest_point(p.position), routes.get_closest_point(Vector3(goal.x, g.world.height(goal.x, goal.z), goal.z)))
		for k in range(mini(5, way.size() - 1), -1, -1):      # the furthest step it can walk straight to
			var q: Vector3 = p.position
			for i in 30:
				var left: Vector3 = (way[k] - q) * Vector3(1, 0, 1)
				if left.length() < 0.2: break
				q = g.world.move(q, q + left.limit_length(0.2), 0.45)
				q.y = g.world.height(q.x, q.z)
			if Vector2(q.x - way[k].x, q.z - way[k].z).length() < 0.35 and (k > 0 or way.size() == 1 or Vector2(way[0].x - p.position.x, way[0].z - p.position.z).length() > 0.3):
				v = ((way[k] - p.position) * Vector3(1, 0, 1)).normalized()
				break
	if stuck > 0: v = v.rotated(Vector3.UP, dodge)      # sidestep around whatever we walked into
	stuck -= 0.1
	if d.length() < reach: v *= 0.0
	axis(0, v.x)
	axis(1, v.z)
	for c in g.critters:
		if c.state == "lunge" and c.position.distance_to(p.position) < 5 and randf() < 0.3: await btn(1, 0.02)
	for r in g.rings:
		if absf(r.pos.distance_to(p.position) - r.r) < 3 and randf() < 0.7: await btn(0, 0.02)
	if g.S.hp <= 4 and g.item("meal") > 0: await btn(11, 0.02)
	if swing and d.length() < reach + 0.6: await btn(2, 0.02)
	await wait(0.1)
	if d.length() > reach + 0.5 and p.position.distance_to(stuck_at) < 0.25 and stuck <= 0:
		stuck = 0.6
		dodge = randf_range(-2.8, 2.8)
	stuck_at = p.position

func gather(id: String, kinds: Array, n: int) -> void:
	while g.item(id) < n and g.mode == "play":
		var best = null
		for q in g.world.props:
			if q.kind in kinds and q.dead <= 0 and g.lv(q.skill) >= q.lvl and (best == null or q.pos.distance_to(g.player.position) < best.pos.distance_to(g.player.position)): best = q
		if best == null: await wait(1)
		elif best.skill == "Mining":
			var foe = null
			for c in g.critters: if c.alive() and c.angry and c.position.distance_to(g.player.position) < 5: foe = c
			if foe: await drive(foe.position, foe.radius() + 1.3, true)
			elif g.player.rock == null and g.prompt.get("text", "") == "Hold to mine":
				axis(0, 0)
				axis(1, 0)
				pad(0, true)
				await until(func(): return g.player.rock != null, 0.1)
				while g.player.rock: await wait(0.1)
				pad(0, false)
				await wait(0.1)
			else: await drive(best.pos, best.r + 0.8, false)
		else: await drive(best.pos, best.r + 1.2, true)

func hunt(pick: Callable, done: Callable) -> void:
	while not done.call() and g.mode == "play":
		var best = null
		for q in g.critters:
			if pick.call(q) and (best == null or q.position.distance_to(g.player.position) < best.position.distance_to(g.player.position)): best = q
		if best == null: await wait(0.5)
		else: await drive(best.position, best.radius() + 1.3, true)

func visit(x: float, z: float) -> void:
	while Vector2(g.player.position.x - x, g.player.position.z - z).length() > 2.6: await drive(Vector3(x, 0, z), 1.0, false)
	axis(0, 0)
	axis(1, 0)

func shop() -> void:
	await visit(-8, 1)
	while g.item("coin") >= 12: g._buy(12, "meal", 2)
	g.ui.close()
	g.resume()

func forge() -> void:
	await visit(8, 1)
	if g.can_pay(Data.WEAPONS[g.S.weapon + 1].cost): g._forge()
	log_t("forged " + Data.WEAPONS[g.S.weapon].name)

## Every boss against every pistol and every bonker, at the skill the bot has when it gets there: how long, and how much it hurt.
## Run by hand after touching damage numbers: FLAGS=--headless tests/run.sh <godot> <out> duel_forest duel_lake duel_quarry duel_king duel_king2 duel_king3
func duel_forest() -> void: await duel("forest", 5, 5)
func duel_lake() -> void: await duel("lake", 7, 6)
func duel_quarry() -> void: await duel("quarry", 8, 7)
func duel_king() -> void: await duel("king", 9, 7, [false])
func duel_king3() -> void: await duel("king3", 9, 7, [true])
func duel_king2() -> void: await duel("king", 9, 7, [true])
func duel(who: String, lvl: int, hearts: int, guns := [false, true]) -> void:
	Engine.time_scale = 12
	var first := 0
	if who == "king3":
		who = "king"
		first = 3
	var data = load("res://scripts/data.gd")
	g.S.party = []
	if g.pet: g.pet.queue_free()
	g.pet = null
	for gun in guns:
		for tier in range(first if gun else 1, 4 if gun else 5):
			g.S.gone = []
			g.S.quest = 3 if who == "king" else 2
			g.S.xp.Bonking = data.xp_for(lvl)
			g.S.hearts = hearts
			g.S.hp = hearts * 2
			g.S.weapon = 0 if gun else tier
			g.S.pistol = tier if gun else 0
			g.player.position = Vector3(0, 3, 3)
			g.S.pos = [0, 3]
			g.begin()
			g.player.set_weapon(g.S.weapon)
			g.player.set_pistol(g.S.pistol)
			if g.player.gun != gun: g.player.swap_weapon()
			await wait(0.5)
			for c in g.critters.duplicate():
				if c.rank == 0:
					g.critters.erase(c)
					c.queue_free()
			g.respawns.clear()
			var foe = null
			for c in g.critters: if c.gid == who or (who == "king" and c.rank == 2): foe = c
			if foe == null:
				check(false, "no boss for " + who)
				return
			g.player.position = foe.position + Vector3(0, 0, 9)
			g.player.position.y = g.world.height(g.player.position.x, g.player.position.z)
			var began: float = g.S.time
			var pain := 0
			var turn := 1.0
			var low := 9999.0
			var hit_at := 0.0
			while is_instance_valid(foe) and foe.alive() and g.S.time - began < 240:
				pain += hearts * 2 - g.S.hp
				g.S.hp = hearts * 2
				if not gun:
					await drive(foe.position, foe.radius() + 1.3, true)
					continue
				g.yaw = 0.0
				g.lock = foe
				if foe.hp < low: hit_at = g.S.time
				low = foe.hp
				var d: Vector3 = (foe.position - g.player.position) * Vector3(1, 0, 1)
				var gap: float = d.length() - foe.radius()
				var home: Vector3 = (foe.home - g.player.position) * Vector3(1, 0, 1)
				var v := d.normalized().rotated(Vector3.UP, 1.5 * turn) * 0.8 + d.normalized() * clampf((gap - 8) * 0.4, -1, 1)
				if g.S.time - hit_at > 3: v = d.normalized() if int(g.S.time) % 4 < 2 else v      # something is in the way: come round it
				if home.length() > 11: v += home.normalized() * 1.5
				if randf() < 0.02: turn = -turn
				v = v.normalized()
				axis(0, v.x)
				axis(1, v.z)
				pad(2, g.player.ammo >= 1 and (g.player.shot_t < 0.5 or g.player.ammo > g.player.clip() * 0.9))
				if foe.state == "lunge" and gap < 5 and randf() < 0.3: await btn(1, 0.02)
				for r in g.rings: if absf(r.pos.distance_to(g.player.position) - r.r) < 3 and randf() < 0.7: await btn(0, 0.02)
				await wait(0.1)
			pad(2, false)
			axis(0, 0)
			axis(1, 0)
			var won: bool = not is_instance_valid(foe) or not foe.alive()
			print("%-6s %-22s %4.0f s  took %2d half-hearts%s" % [who, data.PISTOLS[tier].name if gun else data.WEAPONS[tier].name, g.S.time - began, pain, "" if won else "   NOT BEATEN"])
			g.ui.close()
			g.resume()
			await wait(1.0)

func bot() -> void:
	survey()
	Engine.time_scale = 12
	await gather("log", ["tree"], 8)
	await forge()
	await hunt(func(c): return c.sp == "Blobbo", func(): return g.lv("Bonking") >= 4)
	log_t("trained on Blobbos")
	await gather("copper", ["copper"], 10)
	await gather("log", ["tree"], 8)
	await forge()
	for stage in [["forest", 6], ["lake", 8], ["quarry", 10]]:
		await shop()
		if stage[0] != "forest": await visit(24, 20)
		if stage[0] == "lake": await visit(26, 54)
		await hunt(func(c): return c.gid == stage[0], func(): return stage[0] in g.S.gone)
		log_t("beat " + stage[0])
		if stage[0] == "lake": await visit(26, 54)
		if g.S.weapon == 2:
			while g.lv("Woodcutting") < 3: await gather("log", ["tree"], g.item("log") + 2)
			while g.lv("Mining") < 3: await gather("copper", ["copper"], g.item("copper") + 2)
			await gather("oak", ["oak"], 10)
			await gather("iron", ["iron"], 14)
			await forge()
	await shop()
	survey()      # the gate is open now
	await hunt(func(c): return c.rank == 2, func(): return g.S.quest == 4)
	log_t("beat the King")
	check(g.S.quest == 4, "the bot finished the game")

## What the hardware reports: run on the Deck.
func pads() -> void:
	for i in Input.get_connected_joypads():
		print("pad %d: %s known %s info %s" % [i, Input.get_joy_name(i), Input.is_joy_known(i), Input.get_joy_info(i)])
	for k in 5:
		var v := []
		for i in Input.get_connected_joypads(): v.append([Input.get_joy_axis(i, JOY_AXIS_LEFT_X), Input.get_joy_axis(i, JOY_AXIS_LEFT_Y)])
		print("resting sticks ", v, " move ", Input.get_vector("left", "right", "up", "down", 0.18))
		await wait(0.2)
	for dev in [0, 7]:
		var z: float = g.player.position.z
		var e := InputEventJoypadMotion.new()
		e.device = dev
		e.axis = JOY_AXIS_LEFT_Y
		e.axis_value = 1.0
		Input.parse_input_event(e)
		await wait(0.5)
		print("device %d stick moved the player %.2f m" % [dev, g.player.position.z - z])
		e = e.duplicate()
		e.axis_value = 0.0
		Input.parse_input_event(e)
		await wait(0.3)

## Flood fill from the start, treating the letters in shut as walls.
func reach(map: Array, shut: String) -> String:
	var seen := {}
	var todo := []
	var found := ""
	for r in map.size():
		if map[r].find("S") >= 0: todo.append(Vector2i(map[r].find("S"), r))
	while todo:
		var c: Vector2i = todo.pop_back()
		var ch: String = map[c.y][c.x]
		if seen.has(c) or ch == "#" or ch in shut: continue
		seen[c] = true
		found += ch
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]: todo.append(c + d)
	return found

func dungeons() -> void:
	var all: Dictionary = load("res://scripts/dungeon.gd").ALL
	for id: String in all:
		var map: Array = all[id].map
		var a := reach(map, "DP")
		var b := reach(map, "P")
		var c := reach(map, "")
		check(map.all(func(r): return r.length() == map[0].length()) and "k" in a and "g" in a and not "1" in a and "1" in b and "2" in b and "3" in b and not "M" in b and "M" in c and "T" in c, id + " map can be solved, and only in order")
		var hearts: int = g.S.hearts
		var o: Vector2 = g.outside(id)
		await at(o.x, o.y, 0)
		check(g.world.move(g.player.position, g.player.position, 0.45).distance_to(g.player.position) < 0.05 and g.player.position.y > 1.0, id + " door stands on clear ground")
		await btn(0)
		await wait(0.5)
		var d = g.world.dun
		check(d != null, id + " opens with A")
		if d == null: continue
		g.player.safe = 999
		await shot("20_" + id)
		var dz: Vector3 = d.doors.D.position
		var side: Vector3 = Vector3(-2.4, 0, 0) if not d.solid(d.at(dz.x - 3, dz.z)) else Vector3(0, 0, 2.4)
		g.player.position = dz + side
		await wait(0.2)
		await btn(0)
		check(not d.open.has("D"), id + " door stays locked without the key")
		for m in d.guards.duplicate(): kill(m)
		await wait(0.3)
		g.player.position = d.key_at
		await until(func(): return d.keys > 0)
		g.player.position = dz + side
		await wait(0.2)
		await btn(0)
		await wait(0.9)
		check(d.open.has("D"), id + " key opens the door")
		for order in [[2, 1], [1, 2, 3, 4]]:
			for n in order:
				for cr in d.crystals:
					if cr.n != n: continue
					for q in g.critters.duplicate(): if q.position.x > 200 and q.rank == 0: kill(q)
					g.player.position = cr.pos + Vector3(0, 0, 1.5)
					g.player.facing = Vector3(0, 0, -1)
					await wait(0.5)
					await btn(2)
					await wait(0.5)
			if order.size() == 2: check(not d.open.has("P") and d.next <= 2, id + " wrong order resets")
		await shot("21_%s_crystals" % id)
		check(d.open.has("P"), id + " crystals open the way")
		g.player.position = d.boss_ref[0].position + Vector3(0, 0, 4)
		await wait(1.0)
		await shot("22_%s_boss" % id)
		kill(d.boss_ref[0])
		await wait(0.3)
		g.player.position = d.chest_at + Vector3(0, 0, 1.4)
		await wait(0.2)
		await btn(0)
		check(d.looted and g.S.hearts == hearts + 1, id + " treasure gives a heart")
		g.player.position = d.start
		await wait(0.2)
		await btn(0)
		await wait(0.2)
		check(g.world.dun == null and g.player.position.x < 200 and not g.critters.any(func(q): return q.position.x > 200), id + " leaves cleanly")
	g.enter_dungeon("cellar")
	await wait(0.2)
	g.save_game()
	g.load_game()
	check(g.S.pos[0] < 200, "saving inside a dungeon resumes at its door")
	g.player.safe = 0
	g.S.hp = 1
	g.player.hurt(1, Vector3.ZERO)
	await wait(3.0)
	check(g.world.dun == null and g.S.hp > 1 and g.env.background_mode == Environment.BG_SKY, "dying in a dungeon wakes you in the village")

func jobs() -> void:
	await at(5.6, -6.4, 0)
	check(g.prompt.get("text", "") == "Odd jobs", "job board prompt")
	await btn(0)
	await wait(0.3)
	await shot("23_jobs")
	await btn(0)
	await wait(0.2)
	check(g.S.job.get("kind", "") == "bonk", "took a job: " + g.job_text(g.S.job))
	var coins: int = g.item("coin")
	g.save_game()
	g.load_game()          # numbers come back from the file as floats
	for i in int(g.S.job.n): g.job_event("bonk", g.S.job.what, 1)
	check(g.S.job.is_empty() and g.item("coin") > coins and g.S.jobs == 1, "job pays out after a reload")
	for kind in ["gather", "tame"]:
		g._new_offers()
		for j in g.S.offers: if j.kind == kind: g._take_job(j)
		if kind == "gather": g.give(g.S.job.what, 20)
		else: for i in 2: g.job_event("tame", "", 1)
		check(g.S.job.is_empty(), kind + " job completes")
	check(g.S.jobs == 3, "three jobs counted")

func specials() -> void:
	var data = load("res://scripts/data.gd")
	g.S.party = []
	for sp in data.MOVES: g.S.party.append({"sp": sp, "xp": data.xp_for(12)})
	check(g.S.party.size() == data.CATCHABLE and data.SPECIES.size() == data.CATCHABLE + 1, "every species has a move")
	for q in g.critters.duplicate(): if q.rank == 0: q.position = Vector3(-80, 3, 0)
	await at(0, 24, 0)
	for i in g.S.party.size():
		g._choose_pet(i)
		g.special_cd = 0
		g.S.hearts = 20
		g.S.hp = 20          # roomy, so the sparring partner cannot end the test
		g.player.safe = 0
		var foe = g.spawn("Rokko", 12, Vector2(g.player.position.x + 2.0, g.player.position.z - 2.5))
		g.pet.set_state("cool", 9)
		await wait(0.2)
		await until(func(): return g.block <= 0)      # a slow frame can outlast the wait above
		var before: float = foe.hp
		await btn(12)
		await wait(0.7)
		var kind: String = data.MOVES[g.pet.sp][1]
		var good: bool = {"slam": foe.hp < before, "bolt": foe.hp < before, "heal": g.S.hp > 20, "stun": foe.state == "cool", "guard": g.player.safe > 2}[kind]
		check(good and g.special_cd > 0, "%s: %s" % [g.pet.sp, data.MOVES[g.pet.sp][0]])
		if not good: print("      foe hp %s was %s state %s, gap to pet %.1f, cooldown %.1f, hero dead %.1f, mode %s, prompt %s" % [foe.hp, before, foe.state, foe.position.distance_to(g.pet.position), g.special_cd, g.player.dead, g.mode, g.prompt.get("text", "-")])
		if g.pet.sp == "Snowl": await shot("24_special")
		g.critters.erase(foe)
		foe.queue_free()
	g._companions()
	await wait(0.3)
	await shot("25_companions")
	g.ui.close()
	g.resume()
	var k := 0
	for sp in ["Zappit", "Snowl", "Cactoad", "Magmole", "Gloomp"]:
		var c = g.spawn(sp, 5, Vector2(-5 + k * 2.4, 19))
		c.set_state("cool", 99)
		c.model.rotation.y = 0
		k += 1
	g.pet.position = Vector3(6, 3, 26)
	g.ui.ban = {}
	await wait(0.6)
	for c in g.critters: if c.state == "cool": c.model.rotation.y = 0
	await wait(0.05)
	await shot("26_newcritters")
