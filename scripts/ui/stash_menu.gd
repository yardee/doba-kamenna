extends "res://scripts/ui/menu.gd"

const RAW := ["klacek", "drevo", "kamen", "pazourek", "vlakno", "kuze", "kost", "maso", "ryba"]
var _mine: VBoxContainer
var _ours: VBoxContainer
var _weight: Label

func _init() -> void:
	hides_hud = true
	dim = 0.45

func build() -> void:
	watch(bag())
	watch(Game.stash)
	var box := panel(Vector2(1180, 730), 40)
	title_row(box, "drevo", "Zásoby tlupy")
	var cols := Kit.hbox(36)
	cols.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(cols)
	for side in 2:
		var col := Kit.vbox(8)
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		cols.add_child(col)
		var head := Kit.hbox(12)
		col.add_child(head)
		head.add_child(Kit.label("Tvůj vak" if side == 0 else "Společná hromada", 23, Kit.BONE, Kit.bold_font()))
		head.add_child(Kit.spacer())
		if side == 0:
			_weight = Kit.label("", 17, Kit.BONE_DIM)
			head.add_child(_weight)
			_mine = scroll(col)
		else:
			head.add_child(Kit.label("tlupa z ní jí a topí", 17, Kit.BONE_DIM))
			_ours = scroll(col)
	var b := Kit.button("Odložit všechny suroviny", _dump, 19, Vector2(320, 46))
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	box.add_child(b)

func refresh() -> void:
	var inv = bag()
	if inv:
		_weight.text = "%s z %s kg" % [num(inv.weight()), num(inv.max_weight())]
	_fill(_mine, inv, Game.stash, "Vak je prázdný.")
	_fill(_ours, Game.stash, inv, "Nic tu není. Pošli tlupu pracovat.")

func _fill(box: VBoxContainer, from, to, empty: String) -> void:
	Kit.clear(box)
	var ids := sorted_ids(from)
	if ids.is_empty():
		box.add_child(Kit.wrapped(empty, 18))
	for id in ids:
		var back := PanelContainer.new()
		var bg := Kit.brush_box(Color(0.10, 0.075, 0.06, 0.5), 18)
		bg.content_margin_top = 4
		bg.content_margin_bottom = 4
		back.add_theme_stylebox_override("panel", bg)
		box.add_child(back)
		var row := Kit.hbox(10)
		back.add_child(row)
		row.add_child(Icon.new().setup(id, 38))
		var name_label := Kit.label(Items.item_name(id), 19)
		name_label.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(name_label)
		var n := Kit.label("%d×" % from.count(id), 20, Kit.OCHRE, Kit.bold_font())
		n.custom_minimum_size.x = 52
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(n)
		var verb := "Dát" if to == Game.stash else "Vzít"
		row.add_child(Kit.button(verb + " 1", _move.bind(from, to, id, 1), 17, Vector2(84, 38)))
		row.add_child(Kit.button("Vše", _move.bind(from, to, id, 99999), 17, Vector2(72, 38)))

func _move(from, to, id: String, n: int) -> void:
	if from == null or to == null:
		return
	var wanted := mini(n, from.count(id))
	var moved: int = from.transfer(id, n, to)
	if moved > 0:
		Kit.sound("pickup")
	if moved < wanted:
		Game.say("Víc neuneseš.", "warn")
	mark()

func _dump() -> void:
	if bag() == null:
		return
	for id in RAW:
		bag().transfer(id, bag().count(id), Game.stash)
	Kit.sound("pickup")
	mark()
