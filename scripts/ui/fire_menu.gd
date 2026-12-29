extends "res://scripts/ui/menu.gd"

const Overlay = preload("res://scripts/ui/overlay.gd")
var fire: Node3D
var _status: Label
var _bar: Control
var _fuel: VBoxContainer
var _food: VBoxContainer
var _torch: Button
var _sleep: Button
var _sleep_note: Label
var _slow := 0.0

func build() -> void:
	watch(bag())
	watch(Game.stash)
	var box := panel(Vector2(900, 550), 40, Vector2(0, -10))
	title_row(box, "warmth", "Ohniště")
	_status = Kit.label("", 19)
	box.add_child(_status)
	_bar = Control.new()
	_bar.custom_minimum_size.y = 22
	_bar.draw.connect(_draw_bar)
	box.add_child(_bar)
	var cols := Kit.hbox(34)
	cols.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(cols)
	for side in 2:
		var col := Kit.vbox(8)
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		cols.add_child(col)
		col.add_child(Kit.label("Přiložit" if side == 0 else "Péct", 23, Kit.OCHRE, Kit.bold_font()))
		if side == 0:
			_fuel = scroll(col)
		else:
			_food = scroll(col)
	var bottom := Kit.hbox(12)
	box.add_child(bottom)
	_torch = Kit.button("Zapálit pochodeň", _light, 20, Vector2(230, 50))
	bottom.add_child(_torch)
	_sleep = Kit.button("Spát do rána", hud.start_sleep, 20, Vector2(210, 50))
	bottom.add_child(_sleep)
	_sleep_note = Kit.wrapped("", 17)
	_sleep_note.size_flags_horizontal = SIZE_EXPAND_FILL
	_sleep_note.size_flags_vertical = SIZE_SHRINK_CENTER
	bottom.add_child(_sleep_note)

func _draw_bar() -> void:
	if not is_instance_valid(fire):
		return
	var k := clampf(fire.fuel / 600.0, 0.0, 1.0)
	_bar.draw_texture_rect(Kit.brush(), Rect2(Vector2.ZERO, _bar.size), false, Color(0, 0, 0, 0.6))
	_bar.draw_texture_rect_region(Kit.brush(), Rect2(0, 0, _bar.size.x * k, _bar.size.y), Rect2(0, 0, 256 * k, 64), Kit.RUST.lerp(Color("eaa23c"), k))

func _process(delta: float) -> void:
	super(delta)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.3
		_update_status()

func _update_status() -> void:
	if not is_instance_valid(fire):
		close()
		return
	var lit: bool = fire.is_lit()
	_status.text = "Hoří. Vydrží asi %s." % Overlay.Hearth.duration(fire.fuel) if lit else "Vyhaslo. Zavři nabídku a drž E: třením ho rozděláš z klacku a dvou svazků lýka."
	_bar.queue_redraw()
	var inv = bag()
	var torch_lit: bool = Game.player != null and Game.player.has_method("is_torch_lit") and Game.player.is_torch_lit()
	_torch.visible = Game.player != null and Game.player.has_method("light_torch")
	_torch.disabled = not lit or inv == null or not inv.has("pochoden") or torch_lit
	_torch.tooltip_text = "Nemáš pochodeň. Vyrobíš ji z klacku a lýka." if inv and not inv.has("pochoden") else ""
	var why: String = hud.sleep_blocker()
	_sleep.disabled = why != ""
	_sleep.text = "Spát do rána" if hud.is_bedtime() else "Odpočinout si"
	if why == "" and hud.is_bedtime():
		var hours: float = fposmod(6.0 - Game.hour, 24.0)
		var rate: float = fire.burn_rate() if fire.has_method("burn_rate") else 1.0
		var left: float = fire.fuel / rate * 24.0 / Game.DAY_SECONDS
		why = "Paliva je do rána dost." if left > hours * 1.3 else "Pozor, oheň do rána nevydrží!"
	_sleep_note.text = why

func refresh() -> void:
	Kit.clear(_fuel)
	Kit.clear(_food)
	for id in ["klacek", "drevo", "vlakno"]:
		var n := _have(id)
		if n == 0:
			continue
		var row := _row(_fuel, id, n)
		row.add_child(Kit.button("+1", _feed.bind(id, 1), 17, Vector2(52, 38)))
		row.add_child(Kit.button("+5", _feed.bind(id, 5), 17, Vector2(52, 38)))
	if _fuel.get_child_count() == 0:
		_fuel.add_child(Kit.wrapped("Nemáš čím topit. Klacky leží v lese, dřevo dá sekera."))
	for id in ["maso", "ryba"]:
		var n := _have(id)
		if n == 0:
			continue
		var row := _row(_food, id, n)
		row.add_child(Kit.button("1", _cook.bind(id, 1), 17, Vector2(52, 38)))
		row.add_child(Kit.button("Vše", _cook.bind(id, n), 17, Vector2(66, 38)))
	if _food.get_child_count() == 0:
		_food.add_child(Kit.wrapped("Nemáš syrové maso ani rybu."))
	_update_status()

func _have(id: String) -> int:
	return Game.stash.count(id) + (bag().count(id) if bag() else 0)

func _row(box: VBoxContainer, id: String, n: int) -> HBoxContainer:
	var back := PanelContainer.new()
	var bg := Kit.brush_box(Color(0.10, 0.075, 0.06, 0.5), 16)
	bg.content_margin_top = 4
	bg.content_margin_bottom = 4
	back.add_theme_stylebox_override("panel", bg)
	box.add_child(back)
	var row := Kit.hbox(8)
	back.add_child(row)
	row.add_child(Icon.new().setup(id, 38))
	var l := Kit.label("%s  %d×" % [Items.item_name(id), n], 18)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(l)
	return row

func _take(id: String) -> bool:
	if bag() and bag().remove(id, 1):
		return true
	return Game.stash.remove(id, 1)

func _feed(id: String, n: int) -> void:
	var fed := 0
	for i in n:
		if _have(id) == 0 or not is_instance_valid(fire):
			break
		if not fire.add_fuel(id):
			if fed == 0:
				Game.say("Na oheň se teď víc nevejde.", "info")
			break
		_take(id)
		fed += 1
	if fed > 0:
		hud.complete_goal("feed")
	mark()

func _cook(id: String, n: int) -> void:
	var done := 0
	var result := ""
	for i in n:
		if _have(id) == 0 or not is_instance_valid(fire):
			break
		var r: String = fire.cook(id)
		if r == "":
			break
		result = r
		_take(id)
		if bag() == null or bag().add(r, 1) == 0:
			Game.stash.add(r, 1)
		done += 1
	if done > 0:
		Game.say("%s  %d×" % [Items.item_name(result), done], "good")
	else:
		Game.say("Bez ohně nic neupečeš.", "warn")
	mark()

func _light() -> void:
	Game.player.light_torch()
	close()
