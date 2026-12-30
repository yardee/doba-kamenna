extends Control
## Everything visible while playing: body, sky, fire, tribe, tools, prompt and messages.
const Kit = preload("res://scripts/ui/kit.gd")
const Icons = preload("res://scripts/ui/icons.gd")
const Items = preload("res://scripts/core/items.gd")
const Goals = preload("res://scripts/ui/goals.gd")

const TOOLS := ["klin", "sekera", "ostep", "harpuna", "pochoden", "hul"]
const KIND_COLORS := {"info": Kit.BONE, "good": Color("c5d985"), "warn": Color("f0b450"), "danger": Color("ff8a66")}
const KIND_BACKS := {"info": Color(0.09, 0.07, 0.055, 0.8), "good": Color(0.13, 0.17, 0.07, 0.85), "warn": Color(0.25, 0.14, 0.04, 0.88), "danger": Color(0.36, 0.06, 0.03, 0.92)}
const SHADE := Color(0.09, 0.07, 0.055, 0.74)

class Vitals extends Control:
	const ROWS := [["health", "Zdraví", Color("b83c2b")], ["food", "Jídlo", Color("b9722f")], ["water", "Voda", Color("4688a0")], ["warmth", "Teplo", Color("d9812e")], ["stamina", "Dech", Color("a59f78")]]
	var shown := [100.0, 100.0, 100.0, 100.0, 100.0]
	func tick(delta: float) -> void:
		var v = Game.player.get("vitals") if Game.player else null
		if v == null:
			return
		for i in ROWS.size():
			shown[i] = lerpf(shown[i], v.get(ROWS[i][0]), 1.0 - exp(-delta * 7.0))
		queue_redraw()
	func _draw() -> void:
		for i in ROWS.size():
			var y := i * 37.0 + (0.0 if i == 0 else 6.0)
			var value: float = clampf(shown[i], 0.0, 100.0) / 100.0
			var low := value < 0.25 and i != 4
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.007) if low else 0.0
			var h := 34.0 if i == 0 else 28.0
			var bar := Rect2(38, y + (34.0 - h) * 0.5, 232, h)
			draw_texture_rect(Kit.brush(), bar.grow(3), false, Color(0.09, 0.07, 0.055, 0.82).lerp(Color(0.62, 0.10, 0.05, 0.95), pulse))
			if value > 0.01:
				var fill := Rect2(bar.position, Vector2(bar.size.x * value, bar.size.y))
				draw_texture_rect_region(Kit.brush(), fill, Rect2(0, 0, 256.0 * value, 64), ROWS[i][2])
			Kit.text(self, bar.position + Vector2(18, h * 0.5 + 6.5), ROWS[i][1], 17)
			var grow := pulse * 3.0
			Icons.draw(self, ROWS[i][0], Rect2(0, y, 34, 34).grow(grow))

class Dial extends Control:
	static func part_of_day(h: float) -> String:
		for p in [[4.5, "Hluboká noc"], [6.5, "Svítání"], [9.5, "Ráno"], [11.5, "Dopoledne"], [13.5, "Poledne"], [17.5, "Odpoledne"], [20.5, "Soumrak"], [23.0, "Večer"]]:
			if h < p[0]:
				return p[1]
		return "Hluboká noc"
	static func winter_note(day: int) -> String:
		var to_winter: int = Game.FIRST_WINTER_DAY - day
		var to_spring: int = Game.LAST_WINTER_DAY + 1 - day
		if to_winter > 0:
			return "Zima přijde zítra" if to_winter == 1 else "Do zimy " + Kit.plural(to_winter, "den", "dny", "dní")
		if to_spring > 0:
			return "Zítra přijde jaro" if to_spring == 1 else "Do jara " + Kit.plural(to_spring, "den", "dny", "dní")
		return "Zimu máš za sebou"
	func _draw() -> void:
		var c := Vector2(150, 118)
		var r := 96.0
		var night: bool = Game.is_night()
		draw_texture_rect(Kit.brush(), Rect2(-16, 62, 330, 118), false, SHADE)
		var sky := PackedVector2Array()
		var tones := PackedColorArray()
		var low := Color("c26a2c").lerp(Color("1c2430"), 1.0 - Game.daylight())
		var high := Color("5d8a94").lerp(Color("10151f"), 1.0 - Game.daylight())
		for i in 25:
			var d := Vector2.from_angle(PI + PI * i / 24.0)
			sky.append(c + d * (r + sin(i * 5.3) * 1.8))
			tones.append(Color(low.lerp(high, -d.y), 0.9))
		draw_polygon(sky, tones)
		var rim := sky.duplicate()
		rim.append(sky[0])
		draw_polyline(rim, Color(Kit.CHARCOAL, 0.9), 5.0, true)
		draw_polyline(sky, Kit.OCHRE, 2.4, true)
		if night:
			for s in [[-50, -30], [-24, -66], [12, -40], [38, -70], [62, -28], [-70, -14], [0, -84]]:
				draw_circle(c + Vector2(s[0], s[1]), 1.6, Color(Kit.BONE, 0.8), true, -1, true)
		var t: float = (Game.hour - 5.5) / 15.0 if not night else fposmod(Game.hour - 20.5, 24.0) / 9.0
		var p := c + Vector2.from_angle(PI + PI * clampf(t, 0.0, 1.0)) * (r - 26.0)
		Icons.draw(self, "moon" if night else "sun", Rect2(p - Vector2(20, 24), Vector2(40, 40)))
		draw_colored_polygon(PackedVector2Array([c + Vector2(-r - 4, 0), c + Vector2(-60, -13), c + Vector2(-34, -4), c + Vector2(-6, -20), c + Vector2(26, -3), c + Vector2(58, -11), c + Vector2(r + 4, 0), c + Vector2(r - 6, 6), c + Vector2(-r + 6, 6)]), Color("2b2019"))
		Kit.text(self, Vector2(0, 146), "Den %d · %s" % [Game.day, Game.season_name()], 21, Kit.BONE, HORIZONTAL_ALIGNMENT_CENTER, 300, Kit.bold_font())
		var temp := roundi(Game.outdoor_temperature())
		var cold := clampf((12.0 - temp) / 14.0, 0.0, 1.0)
		var line := "%s, venku %s%d °C" % [part_of_day(Game.hour), "−" if temp < 0 else "", absi(temp)]
		Kit.text(self, Vector2(0, 168), line, 17, Kit.BONE.lerp(Kit.ICE, cold), HORIZONTAL_ALIGNMENT_CENTER, 300)
		draw_texture_rect(Kit.brush(), Rect2(48, 178, 204, 28), false, Color(0.09, 0.07, 0.055, 0.6))
		Kit.text(self, Vector2(0, 197), winter_note(Game.day), 16, Kit.OCHRE, HORIZONTAL_ALIGNMENT_CENTER, 300)

class Hearth extends Control:
	func _draw() -> void:
		if Game.fire == null:
			return
		var lit: bool = Game.fire.is_lit()
		var fuel: float = Game.fire.fuel
		var ratio := clampf(fuel / 600.0, 0.0, 1.0)
		var alarm := not lit or fuel < 60.0
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006) if alarm else 0.0
		draw_texture_rect(Kit.brush(), Rect2(-10, 0, 312, 46), false, SHADE.lerp(Color(0.62, 0.10, 0.05, 0.95), pulse * 0.8))
		Icons.draw(self, "warmth", Rect2(8, 2, 38, 38), 1.0 if lit else 0.3)
		if lit:
			draw_texture_rect(Kit.brush(), Rect2(52, 24, 226, 14), false, Color(0, 0, 0, 0.6))
			draw_texture_rect_region(Kit.brush(), Rect2(52, 24, 226 * ratio, 14), Rect2(0, 0, 256 * ratio, 64), Kit.RUST.lerp(Color("eaa23c"), ratio))
			Kit.text(self, Vector2(56, 20), "Oheň vydrží asi %s" % duration(fuel), 16, Kit.BONE)
		else:
			Kit.text(self, Vector2(56, 29), "Oheň vyhasl! Rozdělej ho.", 18, Color("ffc9a8"), HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.bold_font())
	static func duration(fuel: float) -> String:
		var rate := 1.0
		if Game.fire and Game.fire.has_method("burn_rate"):
			rate = maxf(0.05, Game.fire.burn_rate())
		var hours: float = fuel / rate * 24.0 / Game.DAY_SECONDS
		if hours < 1.0:
			return "chvilku"
		return Kit.plural(roundi(hours), "hodinu", "hodiny", "hodin")

class Tribe extends Control:
	const JOB_ICONS := {"drevo": "drevo", "kamen": "kamen", "sber": "bobule", "lov": "ostep", "ryby": "ryba", "ohen": "warmth", "nasleduj": "nasleduj", "odpocinek": "moon"}
	var known := {}
	func _draw() -> void:
		if Game.tribe == null:
			return
		var members: Array = Game.tribe.members
		var alive := []
		for i in members.size():
			var m = members[i]
			if is_instance_valid(m):
				known[i] = m.display_name
				if not m.is_dead():
					alive.append(m)
					continue
		var y := 0.0
		for m in alive:
			_row(m, y)
			y += 60.0
		var gone := []
		for i in known:
			if i >= members.size() or not is_instance_valid(members[i]) or members[i].is_dead():
				gone.append(known[i])
		if not gone.is_empty():
			draw_texture_rect(Kit.brush(), Rect2(0, y, 284, 32), false, Color(0.09, 0.07, 0.055, 0.5))
			Icons.draw(self, "death", Rect2(16, y + 4, 23, 23), 0.8)
			Kit.text(self, Vector2(48, y + 22), "Mrtví: " + ", ".join(gone), 16, Kit.BONE_DIM)
	func _row(m, y: float) -> void:
		var v = m.vitals
		var danger: bool = v.health < 35.0
		draw_texture_rect(Kit.brush(), Rect2(0, y, 284, 56), false, SHADE.lerp(Color(0.45, 0.08, 0.04, 0.9), 0.7 if danger else 0.0))
		Icons.draw(self, JOB_ICONS.get(m.job, "nasleduj"), Rect2(15, y + 9, 36, 36))
		Kit.text(self, Vector2(62, y + 21), m.display_name, 18, Kit.BONE, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.bold_font())
		var ratio := clampf(v.health / 100.0, 0.0, 1.0)
		draw_texture_rect(Kit.brush(), Rect2(118, y + 9, 96, 13), false, Color(0, 0, 0, 0.6))
		draw_texture_rect_region(Kit.brush(), Rect2(118, y + 9, 96 * ratio, 13), Rect2(0, 0, 256 * ratio, 64), Color("b83c2b").lerp(Color("9db35c"), clampf(ratio * 1.6 - 0.5, 0.0, 1.0)))
		var x := 220.0
		for need in ["food", "water", "warmth"]:
			if float(v.get(need)) < 35.0:
				Icons.draw(self, need, Rect2(x, y + 4, 21, 21))
				x += 20.0
		var status: String = m.status_text() if m.has_method("status_text") else ""
		var f := Kit.hud_font()
		while status.length() > 4 and f.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > 202.0:
			status = status.trim_suffix("…").left(-1).strip_edges() + "…"
		Kit.text(self, Vector2(62, y + 43), status, 16, Kit.BONE_DIM)

class Hotbar extends Control:
	const S := 74.0
	var bump := {}
	var last := ""
	func tick(delta: float) -> void:
		var equipped := _equipped()
		if equipped != last:
			last = equipped
			bump[equipped] = 1.0
		for k in bump.keys():
			bump[k] = maxf(0.0, bump[k] - delta * 4.0)
		queue_redraw()
	func _equipped() -> String:
		var e = Game.player.get("equipped") if Game.player else null
		return e if e is String else ""
	func _draw() -> void:
		if Game.player == null:
			return
		var inv = Game.player.get("inventory")
		if inv == null:
			return
		for i in TOOLS.size():
			var id: String = TOOLS[i]
			var n: int = inv.count(id)
			var on := n > 0 and id == last
			var lift := 8.0 if on else 0.0
			var r := Rect2(i * (S + 8.0), 14.0 - lift, S, S).grow(3.0 * float(bump.get(id, 0.0)) if on else 0.0)
			draw_texture_rect(Kit.slot(), r, false, Color(0.96, 0.60, 0.24, 0.96) if on else Color(0.42, 0.36, 0.31, 0.88))
			Icons.draw(self, id, r.grow(-13), 1.0 if n > 0 else 0.16)
			Kit.text(self, r.position + Vector2(9, 21), str(i + 1), 16, Kit.BONE if n > 0 else Color(Kit.BONE_DIM, 0.6))
			if n > 1:
				Kit.text(self, r.position + Vector2(0, S - 14), "%d×" % n, 16, Kit.BONE, HORIZONTAL_ALIGNMENT_RIGHT, S - 9)
			if n > 0:
				var ratio: float = inv.durability_ratio(id)
				if ratio < 0.999:
					var b := Rect2(r.position.x + 12, r.end.y - 8, S - 24, 5)
					draw_rect(b.grow(1.5), Color(Kit.CHARCOAL, 0.95))
					draw_rect(Rect2(b.position, Vector2(b.size.x * ratio, b.size.y)), Kit.BLOOD.lerp(Kit.MOSS, clampf(ratio * 1.5 - 0.2, 0.0, 1.0)))
		if last != "" and inv.has(last):
			Kit.text(self, Vector2(0, 2 - 8), Items.item_name(last), 17, Kit.OCHRE, HORIZONTAL_ALIGNMENT_CENTER, size.x, Kit.bold_font())

class Prompt extends Control:
	var text := ""
	var badge := "E"
	var hold := 0.0
	func _draw() -> void:
		if text == "":
			return
		var w := Kit.text_width(text, 21, Kit.bold_font())
		var total := w + (58.0 if badge != "" else 0.0)
		var x := (size.x - total) * 0.5
		draw_texture_rect(Kit.brush(), Rect2(x - 26, 6, total + 56, 52), false, Color(0.09, 0.07, 0.055, 0.82))
		var c := Vector2(x + 22, 32)
		if badge == "mouse":
			_mouse(c)
		elif badge != "":
			draw_texture_rect(Kit.slot(), Rect2(c - Vector2(19, 19), Vector2(38, 38)), false, Color(0.9, 0.78, 0.6))
			Kit.text(self, c + Vector2(-19, 7), badge, 20, Color("fff6df"), HORIZONTAL_ALIGNMENT_CENTER, 38, Kit.bold_font())
		if hold > 0.0:
			draw_arc(c, 25, -PI * 0.5, PI * 1.5, 40, Color(Kit.CHARCOAL, 0.9), 9, true)
			draw_arc(c, 25, -PI * 0.5, -PI * 0.5 + TAU * clampf(hold, 0.0, 1.0), 40, Kit.OCHRE, 6, true)
		Kit.text(self, Vector2(x + total - w, 39), text, 21, Kit.BONE, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.bold_font())
	func _mouse(c: Vector2) -> void:
		var body := StyleBoxFlat.new()
		body.bg_color = Kit.BONE
		body.border_color = Kit.CHARCOAL
		body.set_border_width_all(2)
		body.set_corner_radius_all(13)
		draw_style_box(body, Rect2(c - Vector2(13, 18), Vector2(26, 36)))
		var left := StyleBoxFlat.new()
		left.bg_color = Kit.OCHRE
		left.border_color = Kit.CHARCOAL
		left.set_border_width_all(2)
		left.corner_radius_top_left = 13
		draw_style_box(left, Rect2(c - Vector2(13, 18), Vector2(14, 17)))

class Crosshair extends Control:
	func _draw() -> void:
		var c := size * 0.5
		for i in 4:
			var d := Vector2.from_angle(i * PI * 0.5 + PI * 0.25)
			draw_line(c + d * 10, c + d * 21, Color(Kit.CHARCOAL, 0.75), 6, true)
			draw_line(c + d * 11, c + d * 20, Kit.BONE, 3, true)
		draw_circle(c, 4, Color(Kit.CHARCOAL, 0.75), true, -1, true)
		draw_circle(c, 2.2, Kit.OCHRE, true, -1, true)

var vitals: Vitals
var dial: Dial
var hearth: Hearth
var tribe: Tribe
var hotbar: Hotbar
var prompt: Prompt
var crosshair: Crosshair
var goals: Control
var feed: VBoxContainer
var banner: Label
var banner_sub: Label
var _panels: Array[Control] = []
var _slow := 0.0
var _fast := 0.0
var _feed_items := []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	vitals = _place(Vitals.new(), Vector2(0, 1), Rect2(26, -218, 290, 196))
	dial = _place(Dial.new(), Vector2(0, 0), Rect2(26, 14, 300, 210))
	hearth = _place(Hearth.new(), Vector2(0, 0), Rect2(26, 228, 300, 48))
	tribe = _place(Tribe.new(), Vector2(1, 0), Rect2(-306, 22, 290, 280))
	hotbar = _place(Hotbar.new(), Vector2(0.5, 1), Rect2(-242, -108, 484, 96))
	prompt = _place(Prompt.new(), Vector2(0.5, 1), Rect2(-400, -214, 800, 64))
	crosshair = _place(Crosshair.new(), Vector2(0.5, 0.5), Rect2(-30, -30, 60, 60))
	goals = _place(Goals.new(), Vector2(0, 0), Rect2(40, 300, 320, 200))
	crosshair.visible = false

func make_feed(parent: Control) -> void:
	feed = Kit.vbox(4)
	parent.add_child(feed)
	feed.mouse_filter = MOUSE_FILTER_IGNORE
	feed.set_anchors_preset(PRESET_CENTER_TOP)
	feed.position = Vector2(-380, 18)
	feed.offset_left = -380
	feed.offset_right = 380
	feed.offset_top = 18
	banner = Kit.heading("", 58, Kit.BONE)
	banner_sub = Kit.label("", 24, Kit.OCHRE, Kit.bold_font())
	for l in [banner, banner_sub]:
		parent.add_child(l)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", 12)
		l.add_theme_color_override("font_outline_color", Color(Kit.CHARCOAL, 0.8))
		l.set_anchors_preset(PRESET_CENTER_TOP)
		l.offset_left = -500
		l.offset_right = 500
		l.modulate.a = 0.0
	banner.offset_top = 232
	banner_sub.offset_top = 306

func _place(c: Control, anchor: Vector2, r: Rect2) -> Control:
	add_child(c)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.end.x
	c.offset_bottom = r.end.y
	_panels.append(c)
	return c

func update(delta: float, in_menu: bool) -> void:
	_fast += delta
	if _fast >= 0.033:
		vitals.tick(_fast)
		hotbar.tick(_fast)
		_fast = 0.0
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.12
		dial.queue_redraw()
		hearth.queue_redraw()
		tribe.queue_redraw()
	var text := ""
	var hold := 0.0
	var aiming := false
	if Game.player and not in_menu:
		var t = Game.player.get("current_prompt")
		var h = Game.player.get("hold_progress")
		var a = Game.player.get("aiming")
		text = t if t is String else ""
		hold = h if h is float else 0.0
		aiming = a if a is bool else false
	var key = Game.player.get("prompt_key") if Game.player else null
	var badge: String = key if key is String else "E"
	if text != prompt.text or hold != prompt.hold or badge != prompt.badge:
		prompt.text = text
		prompt.badge = badge
		prompt.hold = hold
		prompt.queue_redraw()
	crosshair.visible = aiming

func say(text: String, kind := "info") -> void:
	if text == "":
		return
	if not KIND_COLORS.has(kind):
		kind = "info"
	for e in _feed_items:
		if e["text"] == text and is_instance_valid(e["node"]):
			e["n"] += 1
			e["node"].text = "%s  %d×" % [text, e["n"]]
			_life(e, kind)
			return
	var l := Kit.label(text, 22 if kind == "danger" else 19, KIND_COLORS[kind], Kit.bold_font())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = SIZE_SHRINK_CENTER
	l.add_theme_stylebox_override("normal", Kit.brush_box(KIND_BACKS[kind], 34.0))
	feed.add_child(l)
	var entry := {"text": text, "node": l, "n": 1, "tween": null}
	_feed_items.append(entry)
	l.modulate.a = 0.0
	_life(entry, kind)
	while _feed_items.size() > 5:
		_drop(_feed_items[0])

func _life(e: Dictionary, kind: String) -> void:
	if e["tween"]:
		e["tween"].kill()
	var stay: float = {"info": 4.0, "good": 5.0, "warn": 6.5, "danger": 7.5}[kind]
	var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_property(e["node"], "modulate:a", 1.0, 0.18)
	t.tween_interval(stay)
	t.tween_property(e["node"], "modulate:a", 0.0, 0.7)
	t.tween_callback(_drop.bind(e))
	e["tween"] = t

func _drop(e: Dictionary) -> void:
	_feed_items.erase(e)
	if e["tween"]:
		e["tween"].kill()
	if is_instance_valid(e["node"]):
		e["node"].queue_free()

## Large menus leave only a narrow strip at the top of the screen.
func fit_feed(compact: bool) -> void:
	feed.offset_top = 6 if compact else 18
	for i in _feed_items.size():
		_feed_items[i]["node"].visible = not compact or i >= _feed_items.size() - 2
	banner.visible = not compact
	banner_sub.visible = not compact

func show_banner(title: String, sub := "") -> void:
	banner.text = title
	banner_sub.text = sub
	for l in [banner, banner_sub]:
		var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.tween_property(l, "modulate:a", 1.0, 0.8)
		t.tween_interval(2.8)
		t.tween_property(l, "modulate:a", 0.0, 1.2)
