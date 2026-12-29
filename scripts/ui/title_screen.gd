extends "res://scripts/ui/menu.gd"
const Art = preload("res://scripts/ui/cave_art.gd")

class Backdrop extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var dark := Color(0.055, 0.038, 0.028)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.62, 0), Vector2(w * 0.62, h), Vector2(0, h)]),
			PackedColorArray([Color(dark, 0.86), Color(dark, 0.0), Color(dark, 0.0), Color(dark, 0.92)]))
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.66), Vector2(w, h * 0.66), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([Color(dark, 0.0), Color(dark, 0.0), Color(dark, 0.85), Color(dark, 0.85)]))
		Art.logo(self, "DOBA", Vector2(110 + Art.logo_width("DOBA", 118) * 0.5, 158), 118)
		Art.logo(self, "KAMENNÁ", Vector2(110 + Art.logo_width("KAMENNÁ", 118) * 0.5, 322), 118)
		var y := h - 142.0
		var ochre := Color(0.80, 0.47, 0.20, 0.86)
		var soot := Color(0.10, 0.075, 0.06, 0.92)
		var rust := Color(0.62, 0.26, 0.14, 0.88)
		Art.figure(self, "mammoth", Vector2(w - 330, y - 40), 1.15, rust)
		Art.figure(self, "hunter", Vector2(w - 420, y + 30), 0.92, ochre, true)
		Art.figure(self, "hunter", Vector2(w - 500, y + 12), 0.92, ochre, true)
		Art.figure(self, "hunter", Vector2(w - 590, y + 34), 0.92, ochre, true)
		Art.figure(self, "deer", Vector2(w - 850, y - 22), 0.86, ochre)
		Art.figure(self, "deer", Vector2(w - 970, y + 8), 0.72, soot)

var _buttons: VBoxContainer
var _confirming := false

func _init() -> void:
	state = ""
	hides_hud = true
	closable = false

func build() -> void:
	var back := Backdrop.new()
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	back.mouse_filter = MOUSE_FILTER_IGNORE
	back.resized.connect(back.queue_redraw)
	add_child(back)
	var sub := Kit.label("Oheň, řeka a jeskyně. Prostě přežít.", 23, Kit.BONE)
	add_child(sub)
	sub.position = Vector2(112, 408)
	_buttons = Kit.vbox(10)
	add_child(_buttons)
	_buttons.position = Vector2(98, 470)

func refresh() -> void:
	Kit.clear(_buttons)
	var size_px := Vector2(350, 58)
	if _confirming:
		_buttons.add_child(Kit.label("  Rozehraná hra se smaže. Opravdu začít znovu?", 20, Color("f0b450"), Kit.bold_font()))
		_buttons.add_child(_big("Ano, začít znovu", hud.start_new, size_px))
		_buttons.add_child(_big("Ne, zpátky", func() -> void: _ask(false), size_px))
		return
	if Game.has_save():
		_buttons.add_child(_big("Pokračovat", hud.start_continue, size_px))
	_buttons.add_child(_big("Nová hra", func() -> void:
		if Game.has_save():
			_ask(true)
		else:
			hud.start_new(), size_px))
	_buttons.add_child(_big("Ovládání", hud.open_controls, size_px))
	_buttons.add_child(_big("Konec", hud.quit_game, size_px))

func _ask(on: bool) -> void:
	_confirming = on
	mark()

func _big(text: String, action: Callable, px: Vector2) -> Button:
	var b := Kit.button(text, action, 26, px)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	for s in ["normal", "hover", "pressed"]:
		var box: StyleBoxTexture = Kit.theme().get_stylebox(s, "Button").duplicate()
		box.content_margin_left = 36
		b.add_theme_stylebox_override(s, box)
	return b
