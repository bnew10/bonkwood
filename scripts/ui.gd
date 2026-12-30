class_name UI extends CanvasLayer

var hud: Control
var big: FontVariation
var body: FontVariation
var panel: PanelContainer
var floats := []
var toasts := []
var drops := []
var ban := {}
var pain := 0.0
var dialog := {}
var cancel := Callable()
var logo := false
var logo_t := 0.0
var bars := 0.0            # letterbox, 0..1
var boss_lag := 1.0        # the pale strip that trails a boss health bar
var stats: Control
var fade := 1.0
var held := ""             # menu direction being pressed; must be let go before the next step

func setup() -> void:
	big = _font(0.5)
	body = _font(0.0)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud.draw.connect(_draw_hud)
	add_child(hud)

# --- menus ----------------------------------------------------------------

func _font(bold: float) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load("res://fonts/Jersey15.ttf")
	f.variation_embolden = bold
	return f

const INK := Color("14101e")
const CREAM := Color("fff1d6")
const GOLD := Color("ffc24a")
const RED := Color("e23b45")

var plates := {}
## A pixel-art panel: stepped corners, one-pixel edge, drawn at three screen pixels to one.
func _box(bg: Color, edge: Color) -> StyleBoxTexture:
	var key := bg.to_html() + edge.to_html()
	if plates.has(key): return plates[key]
	var im := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	var cut := [3, 2, 1, 0, 0, 0, 0, 0, 0, 1, 2, 3]
	for y in 12:
		for x in 12:
			var out: bool = x < cut[y] or x > 11 - cut[y]
			var rim: bool = not out and (y == 0 or y == 11 or x == cut[y] or x == 11 - cut[y])
			im.set_pixel(x, y, Color.TRANSPARENT if out else (edge if rim else (bg.lightened(0.07) if y == 1 else bg)))
	im.resize(36, 36, Image.INTERPOLATE_NEAREST)
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(im)
	s.set_texture_margin_all(12)
	plates[key] = s
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	return s

func close() -> void:
	if panel: panel.queue_free()
	panel = null
	stats = null
	cancel = Callable()

## opts: [label, enabled, callable]. An empty label makes a setting: its callable takes a step (-1, 0, 1) and returns the label.
func menu(title_: String, text: String, opts: Array, on_cancel: Callable, with_stats := false) -> void:
	close()
	var g := Game.I
	if g.mode != "title": g.mode = "ui"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cancel = on_cancel
	g.block = 0.15      # the press that opened this menu must not also close it
	panel = PanelContainer.new()
	var pb: StyleBox = StyleBoxEmpty.new() if logo else _box(Color(INK, 0.93), Color("6b5a78")).duplicate()
	pb.set_content_margin_all(0 if logo else 30)
	panel.add_theme_stylebox_override("panel", pb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	panel.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	row.add_child(col)
	if title_ != "":
		var l := Label.new()
		l.text = title_
		l.add_theme_font_override("font", big)
		l.add_theme_font_size_override("font_size", 44)
		l.add_theme_color_override("font_color", GOLD)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)
	if text != "":
		var l := Label.new()
		l.text = text + "\n"
		l.tab_stops = PackedFloat32Array([450])
		l.add_theme_font_override("font", body)
		l.add_theme_font_size_override("font_size", 27)
		l.add_theme_color_override("font_color", CREAM)
		col.add_child(l)
	var btns: Array[Button] = []
	var list: Container = col
	if opts.size() > 8:
		list = GridContainer.new()
		(list as GridContainer).columns = 2
		col.add_child(list)
	for o in opts:
		var b := Button.new()
		b.text = o[0] if o[0] else o[2].call(0)
		b.disabled = not o[1]
		b.focus_mode = Control.FOCUS_ALL if o[1] else Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(380, 50)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT if logo else HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_override("font", body)
		b.add_theme_font_size_override("font_size", 34 if logo else 29)
		var clear := _box(Color(1, 1, 1, 0.0 if logo else 0.06), Color(1, 1, 1, 0.0 if logo else 0.1))
		for st in ["normal", "disabled"]: b.add_theme_stylebox_override(st, clear)
		b.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.25)))
		b.add_theme_stylebox_override("pressed", _box(GOLD, CREAM))
		b.add_theme_stylebox_override("focus", _box(RED, Color("ff8d7e")))
		b.add_theme_color_override("font_color", CREAM)
		b.add_theme_color_override("font_focus_color", Color.WHITE)
		b.add_theme_color_override("font_disabled_color", Color("7d7390"))
		b.focus_entered.connect(func(): g.sfx("blip"))
		if o[0]: b.pressed.connect(_pick.bind(o[2]))
		else: b.set_meta("step", o[2])
		list.add_child(b)
		if o[1]: btns.append(b)
	if with_stats:
		stats = Control.new()
		stats.custom_minimum_size = Vector2(520, 560)
		stats.draw.connect(_draw_stats)
		row.add_child(stats)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	if logo:
		panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		panel.position = Vector2(80, 400)
	else: panel.resized.connect(func(): panel.pivot_offset = panel.size / 2)
	panel.modulate.a = 0
	var tw := panel.create_tween().set_parallel()
	tw.tween_property(panel, "modulate:a", 1.0, 0.14)
	if not logo:
		panel.scale = Vector2(0.92, 0.92)
		tw.tween_property(panel, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if btns.size() > 0: btns[0].grab_focus()

const SIDES := {"up": SIDE_TOP, "down": SIDE_BOTTOM, "left": SIDE_LEFT, "right": SIDE_RIGHT}

## One step per press of the D-pad or push of the stick, however long it is held.
func _nav() -> void:
	if held:
		if Input.get_action_strength("nav_" + held) > 0.05: return
		held = ""
	for d in SIDES:
		if Input.get_action_strength("nav_" + d) > 0.5: held = d
	if held == "" or panel == null: return
	var b := get_viewport().gui_get_focus_owner()
	if b == null: return
	if b.has_meta("step") and held in ["left", "right"]:
		b.text = b.get_meta("step").call(1 if held == "right" else -1)
		Game.I.sfx("blip")
		return
	var to := b.find_valid_focus_neighbor(SIDES[held])
	if to: to.grab_focus()

func _pick(cb: Callable) -> void:
	Game.I.sfx("select")
	close()
	cb.call()

func title() -> void:
	close()
	logo = true
	logo_t = 0
	dialog = {}
	var g := Game.I
	var opts := []
	if g.has_save(): opts.append(["Continue", true, _go.bind(g.continue_game)])
	opts.append(["New Adventure", true, _go.bind(_confirm_new if g.has_save() else g.new_game)])
	opts.append(["How to play", true, _go.bind(g._help)])
	opts.append(["Settings", true, _go.bind(g.settings)])
	opts.append(["Quit", true, func(): get_tree().quit()])
	menu("", "", opts, Callable())

func _go(cb: Callable) -> void:
	logo = false
	cb.call()

func _confirm_new() -> void:
	menu("Start over?", "This replaces your current adventure.", [["No, go back", true, title], ["Yes, new adventure", true, Game.I.new_game]], title)

func say(who: String, lines: Array, done := Callable()) -> void:
	dialog = {"who": who, "lines": lines, "i": 0, "n": 0.0, "done": done}
	Game.I.mode = "ui"
	Game.I.block = 0.12
	for n in Game.I.npcs: if n.name == who: Game.I.player.facing = ((n.pos - Game.I.player.position) * Vector3(1, 0, 1)).normalized()

func toast(s: String, col: Color) -> void:
	for t in toasts:
		if t.text == s and not s.begins_with("+"):
			t.t = minf(t.t, 0.3)
			return
	for t in toasts:       # merge repeated "+1 Logs" lines
		if t.t < 2.0 and s.begins_with("+") and t.raw == s.get_slice(" ", 1) + s.get_slice(" ", 2):
			t.n += int(s)
			t.text = "+%d %s" % [t.n, s.substr(s.find(" ") + 1)]
			t.t = 0.3
			return
	toasts.append({"text": s, "col": col, "t": 0.0, "n": int(s) if s.begins_with("+") else 0, "raw": s.get_slice(" ", 1) + s.get_slice(" ", 2)})
	if toasts.size() > 5: toasts.pop_front()

func xp_drop(skill: String, n: int) -> void:
	drops.append({"text": "+%d %s" % [n, skill], "col": Data.SKILL_COL[skill], "t": 0.0, "skill": skill})

func banner(a: String, b: String, col: Color) -> void:
	ban = {"a": a, "b": b, "col": col, "t": 0.0}

func _process(dt: float) -> void:
	var g := Game.I
	if g == null or hud == null: return
	_nav()
	fade = maxf(0, fade - dt * 1.5)
	logo_t += dt
	bars = move_toward(bars, 1.0 if dialog else 0.0, dt * 4)
	if dialog:
		var line: String = dialog.lines[dialog.i]
		var was := int(dialog.n)
		dialog.n = minf(line.length(), dialog.n + dt * 55)
		if int(dialog.n) / 3 != was / 3: g.sfx("blip", 0.9)
		if g.block <= 0 and (Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("attack") or Input.is_action_just_pressed("jump")):
			if dialog.n < line.length(): dialog.n = line.length()
			elif dialog.i + 1 < dialog.lines.size():
				dialog.i += 1
				dialog.n = 0.0
			else:
				var done: Callable = dialog.done
				dialog = {}
				g.resume()
				if done.is_valid(): done.call()
	elif panel and cancel.is_valid() and g.block <= 0 and (Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("menu")):
		var cb := cancel
		close()
		cb.call()
	pain = maxf(0, pain - dt * 2.5)
	for l in [floats, toasts, drops]:
		for f in l: f.t += dt
	floats = floats.filter(func(f): return f.t < 0.9)
	toasts = toasts.filter(func(f): return f.t < 3.5)
	drops = drops.filter(func(f): return f.t < 1.8)
	if ban:
		ban.t += dt
		if ban.t > 3.2: ban = {}
	hud.queue_redraw()

# --- drawing --------------------------------------------------------------

func txt(c: Control, p: Vector2, s: String, size: int, col: Color, align := 0, font: Font = null) -> void:
	if font == null: font = body
	if size < 40: size = roundi(size * 1.16)      # a 7-inch screen at arm's length
	if align: p.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * (0.5 if align == 1 else 1.0)
	p = p.round()
	var w := 4 if size < 34 else size / 8
	c.draw_string_outline(font, p + Vector2(0, w * 0.6), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, w + 2, Color(INK, col.a * 0.85))
	c.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func bar(c: Control, r: Rect2, k: float, col: Color, lag := 0.0) -> void:
	r = Rect2(r.position.round(), r.size.round())
	c.draw_rect(Rect2(r.position - Vector2(3, 0), r.size + Vector2(6, 0)), Color(INK, 0.9))
	c.draw_rect(Rect2(r.position - Vector2(0, 3), r.size + Vector2(0, 6)), Color(INK, 0.9))
	c.draw_rect(r, Color("3a3048"))
	if lag > k: c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(lag, 0, 1), r.size.y)), CREAM)
	var w := r.size.x * clampf(k, 0, 1)
	c.draw_rect(Rect2(r.position, Vector2(w, r.size.y)), col)
	var h := maxf(2, floorf(r.size.y / 4))
	c.draw_rect(Rect2(r.position + Vector2(0, r.size.y - h), Vector2(w, h)), Color(col.darkened(0.35), col.a))
	c.draw_rect(Rect2(r.position, Vector2(w, h)), Color(col.lightened(0.45), col.a))

# Pixel icons. # base, + light, - dark, w white, y gold, k ink; the outline is added for you.
const ICONS := {
	"heart": [" ## ## ", "#w#####", "#######", "######-", " ####- ", "  ##-  ", "   -   "],
	"coin": ["  ###  ", " #ww## ", "#w#--##", "#w#-+##", "###-+#-", " #####-", "  ---  "],
	"orb": ["  ###  ", " #w### ", "#w#####", "kkkykkk", "wwwwwww", " wwwww ", "  www  "],
	"log": ["  +++++", " +####-", "+ww+##-", "+w-w+#-", "+ww+#- ", " ++--  "],
	"copper": ["  +#   ", " +##-  ", "+w##-+ ", "+###-##", "####--#", " ##---  "],
	"fish": ["    ##  #", "  ++####-", " +w#####-", "+#######-", " #####--#", "   --   #"],
	"meal": ["  +##  ", " +w### ", " ####- ", "  ##-  ", "  w-   ", " ww    ", " w     "]}
var icon_tex := {}
func icon(c: Control, name_: String, p: Vector2, px: float, col: Color, half := false) -> void:
	var key := name_ + col.to_html() + str(half)
	if not icon_tex.has(key):
		var rows: Array = ICONS[{"oak": "log", "iron": "copper", "gold": "copper"}.get(name_, name_)]
		var im := Image.create(11, 11, false, Image.FORMAT_RGBA8)
		for ink in [true, false]:
			for y in rows.size():
				for x in rows[y].length():
					var ch: String = rows[y][x]
					if ch == " ": continue
					if ink:
						for o in [[0, 1], [2, 1], [1, 0], [1, 2]]: im.set_pixel(x + o[0], y + o[1], INK)
					else:
						var base := Color("4a3d5c") if half and x > 3 else col
						im.set_pixel(x + 1, y + 1, {"#": base, "+": base.lightened(0.35), "-": base.darkened(0.3), "w": base.lerp(Color.WHITE, 0.85), "y": GOLD, "k": INK}[ch])
		icon_tex[key] = ImageTexture.create_from_image(im)
	c.draw_texture_rect(icon_tex[key], Rect2((p - Vector2(4.5, 4.5) * px).round(), Vector2(11, 11) * px), false)

func heart(p: Vector2, s: float, fill: int) -> void:
	icon(hud, "heart", p, s / 5.0, Color("4a3d5c") if fill == 0 else Color("f2384f"), fill == 1)

## Button glyph: Deck face-button colours, or the key when on a keyboard.
func glyph(p: Vector2, btn: String, key: String, s := 17.0) -> void:
	p = p.round()
	if Game.I.pad:
		var c: Color = {"A": Color("63c74d"), "B": Color("e43b44"), "X": Color("3a86e0"), "Y": Color("f0a92e")}.get(btn, Color("cfc4d8"))
		hud.draw_circle(p + Vector2(0, 2), s + 3, INK, true, -1, true)
		hud.draw_circle(p, s, c.darkened(0.25), true, -1, true)
		hud.draw_circle(p - Vector2(0, 2), s - 1, c, true, -1, true)
		if btn == "v": hud.draw_colored_polygon(PackedVector2Array([p + Vector2(0, s * 0.45), p + Vector2(-s * 0.55, -s * 0.4), p + Vector2(s * 0.55, -s * 0.4)]), INK)
		elif btn == "^": hud.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 0.6), p + Vector2(s * 0.55, s * 0.25), p + Vector2(-s * 0.55, s * 0.25)]), INK)
		else:
			var w := big.get_string_size(btn, HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.3)).x
			hud.draw_string(big, (p + Vector2(-w / 2, s * 0.38)).round(), btn, HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.3), Color.WHITE)
	else:
		var w := maxf(s * 2, body.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.1)).x + 18)
		hud.draw_style_box(_box(Color("4b4160"), Color("8f80a8")), Rect2(p - Vector2(w / 2, s), Vector2(w, s * 2)))
		txt(hud, p + Vector2(0, s * 0.4), key, int(s * 1.1), CREAM, 1)

## Horizontal wash that fades out at one or both ends.
func wash(r: Rect2, a: float, both := true) -> void:
	var m := r.position.x + r.size.x * (0.5 if both else 0.0)
	for half in ([[r.position.x, m], [r.end.x, m]] if both else [[r.end.x, m]]):
		hud.draw_polygon(PackedVector2Array([Vector2(half[0], r.position.y), Vector2(half[1], r.position.y), Vector2(half[1], r.end.y), Vector2(half[0], r.end.y)]), PackedColorArray([Color(INK, 0), Color(INK, a), Color(INK, a), Color(INK, 0)]))

func to_screen(p: Vector3) -> Variant:
	var g := Game.I
	if g.cam.is_position_behind(p): return null
	var s := g.cam.unproject_position(p) * hud.size / Vector2(g.view.size)
	# points level with the lens project to near-infinity and break polygon drawing
	return s if Rect2(Vector2.ZERO, hud.size).grow(400).has_point(s) else null

func _draw_hud() -> void:
	var g := Game.I
	var W := hud.size.x
	var H := hud.size.y
	if g.mode == "title":
		if logo: _draw_logo(H)
		if fade > 0: hud.draw_rect(Rect2(0, 0, W, H), Color(INK, fade))
		return
	if panel:
		hud.draw_rect(Rect2(0, 0, W, H), Color(INK, 0.45))
		return
	if bars > 0:
		var h := 74 * smoothstep(0, 1, bars)
		hud.draw_rect(Rect2(0, 0, W, h), INK)
		hud.draw_rect(Rect2(0, H - h, W, h), INK)
	if dialog:
		_draw_dialog(W, H)
		return
	if g.scope > 0: _draw_scope(W, H)
	_world_labels()
	if pain > 0:
		for i in 9: hud.draw_rect(Rect2(i * 8, i * 8, W - i * 16, H - i * 16), Color(0.85, 0.05, 0.15, pain * 0.4 * pow(1 - i / 9.0, 2)), false, 8)
	# hearts, purse, quest
	for i in int(g.S.hearts):
		var beat := 1.0 + (maxf(0, sin(g.clock * 7)) * 0.16 if g.S.hp <= 2 and i == 0 else 0.0)
		heart(Vector2(42 + (i % 10) * 34, 42 + (i / 10) * 32), 16 * beat, clampi(int(g.S.hp) - i * 2, 0, 2))
	var y := 78.0 + (int(g.S.hearts) - 1) / 10 * 32
	icon(hud, "coin", Vector2(41, y + 12), 2.6, GOLD)
	txt(hud, Vector2(62, y + 20), str(g.item("coin")), 26, CREAM)
	var q := g.quest_text()
	wash(Rect2(0, y + 42, 430, 66 + (30 if g.S.job else 0)), 0.5, false)
	hud.draw_rect(Rect2(24, y + 50, 4, 50 + (30 if g.S.job else 0)), GOLD)
	txt(hud, Vector2(40, y + 67), q[0], 24, GOLD, 0, big)
	txt(hud, Vector2(40, y + 95), q[1], 21, CREAM)
	if g.S.job: txt(hud, Vector2(40, y + 124), "Job: %s  %d/%d" % [g.job_text(g.S.job), g.S.job.have, g.S.job.n], 20, Color("9ee6ff"))
	_minimap(Vector2(W - 100, 100), 78)
	_corner(W, H)
	# toasts, xp drops, banner
	for i in toasts.size():
		var t: Dictionary = toasts[i]
		var a := minf(1, minf(t.t * 6, (3.5 - t.t) * 2))
		txt(hud, Vector2(26 - 30 * maxf(0, 0.15 - t.t) / 0.15, H - 150 - (toasts.size() - 1 - i) * 32), t.text, 24, Color(t.col.lerp(CREAM, 0.25), a))
	var n := 0
	for d in drops:
		txt(hud, Vector2(W - 24, 306 - d.t * 30 + n * 30), d.text, 25, Color(d.col, minf(1, (1.8 - d.t) * 2)), 2)
		n += 1
	if drops.size() > 0:
		var sk: String = drops[-1].skill
		txt(hud, Vector2(W - 24, 222), "%s %d" % [sk, g.lv(sk)], 20, Color.WHITE, 2)
		bar(hud, Rect2(W - 204, 232, 180, 9), Data.progress(g.S.xp.get(sk, 0)), Data.SKILL_COL[sk])
	if ban:
		var a := minf(1, minf(ban.t * 6, (3.2 - ban.t) * 2.5))
		var c := Vector2(W / 2, H * 0.29)
		wash(Rect2(W * 0.08, c.y - 62, W * 0.84, 124 * minf(1, ban.t * 8)), 0.72 * a)
		for e in [-62, 60]: hud.draw_rect(Rect2(c.x - W * 0.3 * a, c.y + e, W * 0.6 * a, 2), Color(ban.col, 0.7 * a))
		_spaced(ban.a, c + Vector2(0, 14), 66, Color(ban.col.lerp(CREAM, 0.35), a), 1.5 + 5 * (1 - exp(-ban.t * 3)))
		txt(hud, c + Vector2(0, 46), ban.b, 25, Color(CREAM, a), 1)
	for c in g.critters:
		if c.rank > 0 and c.angry and c.alive() and c.position.distance_to(g.player.position) < 32:
			var k := c.hp / c.maxhp
			boss_lag = maxf(k, boss_lag - get_process_delta_time() * 0.22) if boss_lag >= k else k
			_spaced(c.title, Vector2(W / 2, 44), 32, CREAM, 2.0)
			bar(hud, Rect2(W / 2 - 250, 58, 500, 14), k, Color("f2384f") if not c.enraged else Color("ff8a1f"), boss_lag)

func _spaced(s: String, c: Vector2, size: int, col: Color, track: float) -> void:
	var w := -track
	for ch in s: w += big.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + track
	var x := c.x - w / 2
	for ch in s:
		txt(hud, Vector2(x, c.y), ch, size, col, 0, big)
		x += big.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + track

func _corner(W: float, H: float) -> void:
	var g := Game.I
	# companion card
	if g.S.party.size() > 0:
		var d: Dictionary = g.S.party[g.S.active]
		var col: Color = Data.EL_COL[Data.SPECIES[d.sp].el]
		hud.draw_style_box(_box(Color(INK, 0.62), Color(col, 0.55)), Rect2(20, H - 100, 268, 78))
		txt(hud, Vector2(38, H - 68), d.sp, 25, CREAM, 0, big)
		txt(hud, Vector2(270, H - 68), "Lv %d" % Data.level(d.xp), 22, col.lerp(CREAM, 0.3), 2)
		if g.pet:
			bar(hud, Rect2(40, H - 54, 228, 10), g.pet.hp / g.pet.maxhp, Color("63c74d"))
			bar(hud, Rect2(40, H - 37, 228, 4), Data.progress(d.xp), Color("4aa8ff"))
		else: txt(hud, Vector2(38, H - 38), "Fainted... %d" % ceili(g.pet_down), 21, Color("ff9a9a"))
	# jetpack fuel, beside the hero while it is in use
	var full: float = g.player.tank()
	if full > 0 and g.player.fuel < full - 0.02:
		var at: Variant = to_screen(g.player.position + Vector3(0, 1.3, 0))
		if at != null: bar(hud, Rect2(at.x + 52, at.y - 4, 84, 9), g.player.fuel / full, Color("6fe0ff") if g.player.fuel > full * 0.25 else Color("ff7a3a"))
	# controls sit where your thumbs are: face buttons as a diamond, D-pad beside it
	var c := Vector2(W - 112, H - 96)
	for b in [["X", "LMB", "Shoot" if g.player.gun else "Bonk", Vector2(-40, 0)], ["Y", "X", "Bonker" if g.player.gun else "Pistol", Vector2(0, -40)], ["B", "Shift", "Roll", Vector2(40, 0)], ["A", "Space", "Fly" if g.player.aloft or (g.cells() > 0 and g.player.air > 0.25) else "Jump", Vector2(0, 40)]]:
		var p: Vector2 = c + b[3] * (1.0 if g.pad else 1.35)
		glyph(p, b[0], b[1], 17 if g.pad else 14)
		if b[0] == "Y" or g.pad: txt(hud, p + {"Y": Vector2(24, 2), "X": Vector2(-26, 7), "B": Vector2(24, 7), "A": Vector2(26, 13)}[b[0]], b[2], 20, CREAM, 2 if b[0] == "X" else 0)
	# the other weapon, and what is left in the pistol
	glyph(c + Vector2(24, -84), "R1", "Q", 13)
	icon(hud, "orb", c + Vector2(56, -86), 2.6, Color("f2384f"))
	txt(hud, c + Vector2(72, -77), str(g.item("orb")), 23, CREAM)
	glyph(c + Vector2(-40, -62), "L1", "Tab", 13)
	txt(hud, c + Vector2(-62, -55), "Unlock" if g.lock else "Lock on", 20, CREAM, 2)
	if g.player.gun:
		glyph(c + Vector2(-40, -98), "L2", "RMB", 13)
		txt(hud, c + Vector2(-62, -91), "Aim", 20, CREAM, 2)
	if g.player.gun:
		var step := 72.0 / g.player.clip()
		for i in int(g.player.clip()): hud.draw_rect(Rect2(c + Vector2(-126 + i * step, 24), Vector2(step - 2.5, 12)), Data.PISTOLS[g.S.pistol].col if i < int(g.player.ammo) else Color(INK, 0.7))
	var e := Vector2(W - 262, H - 96)
	glyph(e + Vector2(0, -28), "^", "F", 14)
	icon(hud, "meal", e + Vector2(-30, -30), 2.6, Data.ITEM_COL.meal)
	txt(hud, e + Vector2(-50, -21), str(g.item("meal")), 23, CREAM, 2)
	if g.pet:
		var mv: Array = Data.MOVES[g.pet.sp]
		var ready: float = 1.0 - g.special_cd / mv[2]
		glyph(e + Vector2(0, 28), "v", "R", 14)
		if ready < 1: hud.draw_arc(e + Vector2(0, 28), 21, -PI / 2, -PI / 2 + TAU * ready, 32, GOLD, 4, true)
		txt(hud, e + Vector2(-26, 35), mv[0], 20, CREAM if ready >= 1 else Color("9a8fae"), 2)

func _draw_scope(W: float, H: float) -> void:
	var g := Game.I
	var c := Vector2(W, H) / 2
	var col: Color = Data.PISTOLS[g.S.pistol].col
	var r := H * lerpf(0.9, 0.44, smoothstep(0.3, 1.0, g.scope))
	var a := smoothstep(0.3, 1.0, g.scope)
	hud.draw_arc(c, r + W / 2, 0, TAU, 96, Color(INK, 0.94 * a), W)
	hud.draw_arc(c, r, 0, TAU, 96, Color(INK, a), 14, true)
	hud.draw_arc(c, r - 9, 0, TAU, 96, Color(col, 0.7 * a), 2, true)
	var on := g.sighted != null
	var hot := Color("ff5148") if on else col
	var gap := 9.0 if on else 15.0
	for i in 4:
		var d := Vector2.from_angle(i * PI / 2)
		hud.draw_line(c + d * gap, c + d * (r - 14), Color(INK, 0.35 * a), 4)
		hud.draw_line(c + d * gap, c + d * (gap + 26), Color(hot, a), 3)
		hud.draw_line(c + d * (gap + 26), c + d * (r - 14), Color(hot, 0.4 * a), 1)
		for k in [0.4, 0.6, 0.8]: hud.draw_line(c + d * r * k - d.orthogonal() * 6, c + d * r * k + d.orthogonal() * 6, Color(hot, 0.5 * a), 1)
	hud.draw_circle(c, 2.5, Color(hot, a))

func _world_labels() -> void:
	var g := Game.I
	for c in g.critters:
		if not c.visible or c.rank > 0 or not c.alive(): continue
		var dist := c.position.distance_to(g.player.position)
		var near := clampf((11 - dist) / 3, 0, 1)
		if c == g.lock or (g.scope > 0.5 and c == g.sighted) or (c.angry and c.hp < c.maxhp): near = 1.0
		if near <= 0: continue
		var s: Variant = to_screen(c.top() + Vector3(0, 0.25, 0))
		if s == null: continue
		var col := CREAM if c.lvl <= g.lv("Bonking") + 4 else Color("ff8a80")
		var label := "%s %d" % [c.sp, c.lvl]
		txt(hud, s, label, 20, Color(col, near), 1)
		hud.draw_rect(Rect2((s + Vector2(-body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x / 2 - 15, -11)).round(), Vector2(8, 8)), Color(Data.EL_COL[c.info.el], near))
		if c.hp < c.maxhp: bar(hud, Rect2(s.x - 36, s.y + 8, 72, 6), c.hp / c.maxhp, Color("f2384f"))
	for n in g.npcs:
		if n.pos.distance_to(g.player.position) < 16:
			var s: Variant = to_screen(n.pos + Vector3(0, 3.5, 0))
			if s != null: txt(hud, s, n.name, 22, GOLD, 1)
	for m in g.quest_marks():
		var s: Variant = to_screen(m + Vector3(0, 4.6 + sin(g.clock * 4) * 0.2, 0))
		if s != null and not dialog:
			var dst := int(g.player.position.distance_to(m))
			hud.draw_colored_polygon(PackedVector2Array([s + Vector2(-13, -12), s + Vector2(13, -12), s + Vector2(0, 8)]), GOLD)
			if dst > 12: txt(hud, s + Vector2(0, -20), "%dm" % dst, 18, GOLD, 1)
	if g.lock and is_instance_valid(g.lock):
		var s: Variant = to_screen(g.lock.position + Vector3(0, 0.8 * g.lock.size + g.lock.hop, 0))
		if s != null:
			for i in 4:
				var a := g.clock * 2 + i * PI / 2
				var d := Vector2.from_angle(a)
				var o := d.orthogonal() * 6
				hud.draw_colored_polygon(PackedVector2Array([s + d * 25, s + d * 41 + o * 1.7, s + d * 41 - o * 1.7]), INK)
				hud.draw_colored_polygon(PackedVector2Array([s + d * 28, s + d * 38 + o, s + d * 38 - o]), GOLD)
			var tame: Critter = g.lock
			if tame.rank == 0: txt(hud, s + Vector2(0, 66), "Tame %d%%" % roundi(100 * Data.catch_chance(tame.hp / tame.maxhp, tame.lvl, g.lv("Taming"))), 19, Color("ff8ae2"), 1)
	if g.prompt and g.mode == "play":
		var s: Variant = to_screen(g.prompt.pos)
		if s != null:
			var w := body.get_string_size(g.prompt.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
			glyph(s + Vector2(-w / 2 - 8, 0), "A", "E", 18)
			txt(hud, s + Vector2(-w / 2 + 20, 9), g.prompt.text, 25, Color.WHITE)
	if g.player.rock:
		var s: Variant = to_screen(g.player.rock.pos + Vector3(0, 2.1, 0))
		if s != null: bar(hud, Rect2(s.x - 44, s.y, 88, 9), g.player.rock.hp / g.player.rock.maxhp, Data.ITEM_COL[g.player.rock.item])
	if g.fishing:
		var s: Variant = to_screen(g.fishing.spot.position + Vector3(0, 1.0, 0))
		if s != null:
			if g.fishing.bite:
				txt(hud, s + Vector2(0, -30), "!", 90, Color("ff5148"), 1, big)
				glyph(s + Vector2(0, 14), "A", "E", 26)
			else: txt(hud, s, ". . .".substr(0, 1 + 2 * (int(g.clock * 3) % 3)), 40, Color.WHITE, 1)
	for f in floats:
		var s: Variant = to_screen(f.pos + Vector3(0, 1.5 * (1 - exp(-f.t * 5)), 0))
		if s == null: continue
		var pop: float = 1.0 + 0.9 * exp(-f.t * 16) * cos(f.t * 26)
		txt(hud, s, f.text, maxi(8, int(f.size * 1.1 * pop)), Color(f.col, minf(1, (0.9 - f.t) * 3)), 1, big)

func _minimap(c: Vector2, r: float) -> void:
	var g := Game.I
	var p := g.player.position
	var pts := PackedVector2Array()
	var uv := PackedVector2Array()
	var zoom := 48.0         # metres from centre to rim
	for i in 32:
		var d := Vector2.from_angle(i * TAU / 32)
		pts.append(c + d * r)
		uv.append((Vector2(p.x, p.z) + d * zoom + Vector2(100, 100)) / 200.0)
	hud.draw_circle(c, r + 6, Color(INK, 0.85), true, -1, true)
	hud.draw_circle(c, r + 3, Color("d9c7a0"), true, -1, true)
	var dun := g.world.dun
	if dun:
		zoom = 26.0
		hud.draw_circle(c, r, INK)
	else:
		hud.draw_circle(c, r, Color("2f9fc4"))
		hud.draw_colored_polygon(pts, Color.WHITE, uv, g.world.map_tex)
	var k := r / zoom
	if dun:
		for row in dun.info.map.size():
			for col in dun.info.map[row].length():
				var o := dun.cell(col, row) - p
				var at := Vector2(o.x, o.z) * k
				if dun.info.map[row][col] == "#" or at.length() > r - 6: continue
				var w := Dungeon.CELL * k
				hud.draw_rect(Rect2(c + at - Vector2(w, w) / 2, Vector2(w + 0.5, w + 0.5)), Color("ffa53d") if dun.solid(Vector2i(col, row)) else Color("8f80b8"))
		_dot(c, r, (dun.start - p) * k, Color("9ff0ff"), 5, true)
	else:
		for d: Dictionary in Dungeon.ALL.values(): _dot(c, r, (Vector3(d.pos.x, 0, d.pos.y) - p) * k, Color("9ff0ff"), 5, false)
	for n in g.npcs: _dot(c, r, (n.pos - p) * k, Color("fff27a"), 4, false)
	for s in g.spots: _dot(c, r, (s.position - p) * k, Color("ffffff"), 3, false)
	for q in g.critters:
		if q.rank > 0 or q.angry or q.position.distance_to(p) < 18: _dot(c, r, (q.position - p) * k, Color("f2384f") if q.rank == 0 else Color("b45aff"), 2.5 if q.rank == 0 else 6.0, false)
	for m in g.quest_marks(): _dot(c, r, (m - p) * k, GOLD, 8, true)
	var f := Vector2(g.player.facing.x, g.player.facing.z)
	hud.draw_colored_polygon(PackedVector2Array([c + f * 11, c + f.orthogonal() * 7 - f * 7, c - f.orthogonal() * 7 - f * 7]), Color.WHITE)
	txt(hud, c + Vector2(0, -r + 7), "N", 20, CREAM, 1)

func _dot(c: Vector2, r: float, d: Vector3, col: Color, s: float, clamp_: bool) -> void:
	var v := Vector2(d.x, d.z)
	if v.length() > r - 5:
		if not clamp_: return
		v = v.normalized() * (r - 3)
	hud.draw_circle(c + v, s + 2, INK)
	hud.draw_circle(c + v, s, col)

func _draw_dialog(W: float, H: float) -> void:
	var up := 30 * (1 - smoothstep(0, 1, bars))
	var r := Rect2(W / 2 - 430, H - 236 + up, 860, 146)
	hud.draw_style_box(_box(Color(INK, 0.9), Color("6b5a78")), r)
	var w := big.get_string_size(dialog.who, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	hud.draw_style_box(_box(RED, Color("ff8d7e")), Rect2(r.position + Vector2(24, -24), Vector2(w + 36, 44)))
	hud.draw_string(big, r.position + Vector2(42, 8), dialog.who, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	var line: String = dialog.lines[dialog.i]
	hud.draw_multiline_string(body, r.position + Vector2(32, 58), line.substr(0, int(dialog.n)), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 90, 31, 3, CREAM)
	if dialog.n >= line.length(): glyph(r.end - Vector2(38, 34 + absf(sin(Game.I.clock * 4)) * 5), "A", "E", 17)

func _draw_logo(H: float) -> void:
	hud.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(760, 0), Vector2(620, H), Vector2(0, H)]), PackedColorArray([Color(INK, 0.72), Color(INK, 0), Color(INK, 0), Color(INK, 0.8)]))
	var size := 148
	var x := 76.0
	var word := "BONKWOOD"
	for pass_ in 3:       # shadow, side, face: each letter drops in and settles
		x = 76.0
		for i in word.length():
			var t := maxf(0, logo_t - 0.25 - i * 0.055)
			var p := Vector2(x, 248 - 260 * exp(-t * 7) * cos(t * 13) + sin(Game.I.clock * 1.6 + i * 0.5) * 2.5)
			if pass_ == 0: hud.draw_string_outline(big, p + Vector2(0, 10), word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 22, INK)
			elif pass_ == 1:
				for k in range(12, 0, -2): hud.draw_string(big, p + Vector2(0, k), word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("a32638") if k > 6 else RED)
			else:
				hud.draw_string(big, p, word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, CREAM)
			x += big.get_string_size(word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x - 2
	var a := clampf(logo_t - 1.0, 0, 1)
	txt(hud, Vector2(84, 312), "Bonk trees. Bonk rocks. Befriend critters. Bonk a king.", 25, Color(CREAM, a))

func _draw_stats() -> void:
	if stats == null: return
	var g := Game.I
	var c := stats
	txt(c, Vector2(0, 34), "Skills", 30, GOLD, 0, big)
	txt(c, Vector2(510, 34), "Total level %d" % g.total_level(), 21, Color.WHITE, 2)
	for i in Data.SKILLS.size():
		var s: String = Data.SKILLS[i]
		var y := 76 + i * 42
		txt(c, Vector2(0, y), s, 23, Data.SKILL_COL[s])
		txt(c, Vector2(212, y), str(g.lv(s)), 24, Color.WHITE, 2)
		bar(c, Rect2(230, y - 15, 280, 14), Data.progress(g.S.xp.get(s, 0)), Data.SKILL_COL[s])
	txt(c, Vector2(0, 354), "Bag", 30, GOLD, 0, big)
	txt(c, Vector2(510, 354), "%s,  %s" % [Data.WEAPONS[g.S.weapon].name, Data.PISTOLS[g.S.pistol].name], 21, Color.WHITE, 2)
	var k := 0
	for id: String in Data.ITEMS:
		var p := Vector2((k % 3) * 176, 396 + (k / 3) * 40)
		icon(c, id, p + Vector2(10, -8), 2.6, Data.ITEM_COL[id])
		txt(c, p + Vector2(28, 0), "%s %d" % [Data.ITEMS[id].replace("Cooked Fish", "Cooked"), g.item(id)], 21, Color.WHITE)
		k += 1
	txt(c, Vector2(510, 540), "Jetpack cells %d / 3" % g.cells(), 22, Color("6fe0ff"), 2)
	txt(c, Vector2(0, 540), "Species tamed %d / %d" % [g.S.party.size(), Data.CATCHABLE], 22, Color("ff8ae2"))
