extends "res://scripts/ui/menu.gd"

const JOBS := {
	"drevo": ["Dřevo", "nosí klacky a dřevo", "drevo"], "kamen": ["Kámen", "hledá kámen a pazourek", "kamen"],
	"sber": ["Sběr", "bobule a lýko", "bobule"], "lov": ["Lov", "loví zvěř, je to nebezpečné", "ostep"],
	"ryby": ["Ryby", "chytá ryby v řece", "ryba"], "ohen": ["Oheň", "hlídá a přikládá", "warmth"],
	"nasleduj": ["Za mnou", "jde s tebou a brání tě", "nasleduj"], "odpocinek": ["Odpočinek", "zůstane u ohně", "moon"],
}

class Needs extends Control:
	const ROWS := [["health", Color("b83c2b")], ["food", Color("b9722f")], ["water", Color("4688a0")], ["warmth", Color("d9812e")]]
	var who: Node
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		if not is_instance_valid(who):
			return
		for i in 4:
			var x := i * 176.0
			var k := clampf(float(who.vitals.get(ROWS[i][0])) / 100.0, 0.0, 1.0)
			draw_texture_rect(Kit.brush(), Rect2(x + 32, 9, 130, 20), false, Color(0, 0, 0, 0.55))
			draw_texture_rect_region(Kit.brush(), Rect2(x + 32, 9, 130 * k, 20), Rect2(0, 0, 256 * k, 64), ROWS[i][1])
			Icons.draw(self, ROWS[i][0], Rect2(x, 0, 38, 38))

var who: Node3D
var _grid: GridContainer
var _status: Label

func build() -> void:
	var box := panel(Vector2(810, 550), 42)
	title_row(box, "nasleduj", who.display_name)
	_status = Kit.label("", 19, Kit.BONE_DIM)
	box.add_child(_status)
	var needs := Needs.new()
	needs.who = who
	needs.custom_minimum_size.y = 40
	box.add_child(needs)
	box.add_child(Kit.label("Co má dělat?", 23, Kit.OCHRE, Kit.bold_font()))
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 8)
	box.add_child(_grid)

func _process(delta: float) -> void:
	super(delta)
	if not is_instance_valid(who) or who.is_dead():
		close()
		return
	_status.text = who.status_text() if who.has_method("status_text") else ""

func refresh() -> void:
	Kit.clear(_grid)
	var names = who.get("JOBS")
	for id in JOBS:
		var info: Array = JOBS[id]
		var on: bool = who.job == id
		var label: String = names[id] if names is Dictionary and names.has(id) else info[0]
		var b := Kit.button("", _assign.bind(id), 20, Vector2(357, 64))
		if on:
			b.add_theme_stylebox_override("normal", Kit.brush_box(Color(0.66, 0.38, 0.14, 0.95)))
		var row := Kit.hbox(14)
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		row.offset_left = 24
		b.add_child(row)
		row.add_child(Icon.new().setup(info[2], 42))
		var texts := Kit.vbox(0)
		texts.mouse_filter = MOUSE_FILTER_IGNORE
		texts.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(texts)
		texts.add_child(Kit.label(label.left(1).to_upper() + label.substr(1), 20, Kit.BONE, Kit.bold_font()))
		texts.add_child(Kit.label(info[1], 16, Color("f3dcb5") if on else Kit.BONE_DIM))
		_grid.add_child(b)

func _assign(id: String) -> void:
	who.set_job(id)
	hud.complete_goal("job")
	close()
