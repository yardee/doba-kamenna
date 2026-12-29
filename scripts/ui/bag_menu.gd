extends "res://scripts/ui/menu.gd"
## Tab: what I carry on the left, what can be made of it on the right.
const Crafting = preload("res://scripts/core/crafting.gd")

class Meters extends Control:
	const ROWS := [["health", Color("b83c2b")], ["food", Color("b9722f")], ["water", Color("4688a0")], ["warmth", Color("d9812e")]]
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var v = Game.player.get("vitals") if Game.player else null
		if v == null:
			return
		for i in 4:
			var x := i * 134.0
			var k := clampf(float(v.get(ROWS[i][0])) / 100.0, 0.0, 1.0)
			draw_texture_rect(Kit.brush(), Rect2(x + 24, 6, 104, 18), false, Color(0, 0, 0, 0.55))
			draw_texture_rect_region(Kit.brush(), Rect2(x + 24, 6, 104 * k, 18), Rect2(0, 0, 256 * k, 64), ROWS[i][1])
			Icons.draw(self, ROWS[i][0], Rect2(x, 0, 30, 30))

var selected := ""
var _grid: GridContainer
var _detail: VBoxContainer
var _recipes: VBoxContainer
var _weight: Label
var _camp: Label
var _was_near := false

func _init() -> void:
	hides_hud = true
	dim = 0.45

func build() -> void:
	watch(bag())
	watch(Game.stash)
	var box := panel(Vector2(1300, 676), 40)
	var row := title_row(box, "vak", "Vak a výroba", "Tab nebo Esc zavřít")
	var meters := Meters.new()
	meters.custom_minimum_size = Vector2(530, 30)
	meters.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(meters)
	row.move_child(meters, 3)
	var cols := Kit.hbox(38)
	cols.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(cols)
	var left := Kit.vbox(12)
	left.custom_minimum_size.x = 556
	cols.add_child(left)
	_weight = Kit.label("", 18, Kit.BONE_DIM)
	left.add_child(_weight)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_grid.custom_minimum_size.y = 268
	left.add_child(_grid)
	_detail = Kit.vbox(8)
	_detail.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(_detail)
	var right := Kit.vbox(8)
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.add_child(right)
	_camp = Kit.label("", 18, Kit.BONE_DIM)
	right.add_child(_camp)
	_recipes = scroll(right)

func _process(delta: float) -> void:
	if near_camp() != _was_near:
		mark()
	super(delta)

func refresh() -> void:
	var inv = bag()
	_was_near = near_camp()
	Kit.clear(_grid)
	Kit.clear(_detail)
	Kit.clear(_recipes)
	if inv == null:
		return
	_weight.text = "Neseš %s z %s kg" % [num(inv.weight()), num(inv.max_weight())]
	_weight.add_theme_color_override("font_color", Color("f0b450") if inv.weight() > inv.max_weight() * 0.9 else Kit.BONE_DIM)
	_camp.text = "Vyrábíš z vaku i ze zásob tlupy" if _was_near else "Vyrábíš jen z vaku. Zásoby máš až u ohniště."
	var ids := sorted_ids(inv)
	if not ids.has(selected):
		selected = ids[0] if not ids.is_empty() else ""
	for i in maxi(18, ids.size()):
		_grid.add_child(_slot(inv, ids[i] if i < ids.size() else ""))
	_fill_detail(inv)
	for r in Items.RECIPES:
		_recipes.add_child(_recipe(r))

func _slot(inv, id: String) -> Control:
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size = Vector2(84, 84)
	var tone := Color(0.40, 0.34, 0.29, 0.95) if id != "" else Color(0.27, 0.23, 0.20, 0.6)
	if id != "" and id == selected:
		tone = Color(0.98, 0.62, 0.26)
	b.add_theme_stylebox_override("normal", Kit.slot_box(tone))
	b.add_theme_stylebox_override("hover", Kit.slot_box(tone.lightened(0.18)))
	b.add_theme_stylebox_override("pressed", Kit.slot_box(tone.lightened(0.3)))
	b.add_theme_stylebox_override("disabled", Kit.slot_box(tone))
	b.disabled = id == ""
	if id == "":
		return b
	b.tooltip_text = Items.item_name(id)
	var icon: Control = Icon.new().setup(id, 56)
	icon.position = Vector2(14, 11)
	icon.size = Vector2(56, 56)
	b.add_child(icon)
	if inv.count(id) > 1:
		var n := Kit.label("%d×" % inv.count(id), 17, Kit.BONE, Kit.bold_font())
		n.add_theme_constant_override("outline_size", 6)
		n.add_theme_color_override("font_outline_color", Kit.CHARCOAL)
		n.set_anchors_preset(PRESET_BOTTOM_RIGHT)
		n.grow_horizontal = GROW_DIRECTION_BEGIN
		n.grow_vertical = GROW_DIRECTION_BEGIN
		n.offset_right = -10
		n.offset_left = -10
		n.offset_bottom = -5
		n.offset_top = -5
		b.add_child(n)
	b.pressed.connect(func() -> void:
		selected = id
		Kit.sound("ui")
		mark())
	return b

func _fill_detail(inv) -> void:
	if selected == "":
		_detail.add_child(Kit.wrapped("Vak je prázdný. Klacky leží pod stromy, pazourek u skal, lýko dává rákos.", 19))
		return
	var id := selected
	var head := Kit.hbox(12)
	_detail.add_child(head)
	head.add_child(Kit.label(Items.item_name(id), 25, Kit.OCHRE, Kit.bold_font()))
	head.add_child(Kit.spacer())
	head.add_child(Kit.label("%s kg" % num(float(Items.prop(id, "weight", 0.0)) * inv.count(id)), 18, Kit.BONE_DIM))
	_detail.add_child(Kit.wrapped(describe(inv, id), 18, Kit.BONE))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	_detail.add_child(row)
	var p := Game.player
	if float(Items.prop(id, "food", 0.0)) > 0.0:
		row.add_child(Kit.button("Sníst", func() -> void:
			if p.has_method("eat"):
				p.eat(id)
			mark()))
	if Items.prop(id, "tool", false):
		var held: bool = p.get("equipped") == id
		row.add_child(Kit.button("Schovat" if held else "Vzít do ruky", func() -> void:
			if p.has_method("equip"):
				p.equip("" if held else id)
			mark()))
	if id == "plast":
		if p.has_method("wear"):
			row.add_child(Kit.button("Svléknout" if is_worn(p) else "Obléknout", func() -> void:
				p.wear("" if is_worn(p) else "plast")
				mark()))
		elif not is_worn(p) and p.has_method("equip"):
			row.add_child(Kit.button("Obléknout", func() -> void:
				p.equip("plast")
				mark()))
	for n in ([1, inv.count(id)] if inv.count(id) > 1 else [1]):
		row.add_child(Kit.button("Zahodit" if n == 1 else "Zahodit vše", func() -> void:
			if p.has_method("drop"):
				p.drop(id, n)
			mark()))

static func is_worn(p) -> bool:
	if p.has_method("is_wearing_cloak"):
		return p.is_wearing_cloak()
	var worn = p.get("worn")
	if worn is String:
		return worn == "plast"
	if worn is Array or worn is Dictionary:
		return worn.has("plast")
	var v = p.get("vitals")
	return v != null and v.insulation > 0.0

static func describe(inv, id: String) -> String:
	var parts := []
	var item := Items.get_item(id)
	if item.has("food"):
		parts.append("Jídlo +%d" % int(item["food"]))
	if item.has("water"):
		parts.append("voda +%d" % int(item["water"]))
	if item.has("harm"):
		parts.append("syrové ubere %d zdraví, radši ho upeč" % int(item["harm"]))
	if item.has("damage"):
		parts.append("Zranění %d" % int(item["damage"]))
	if item.has("throw_damage"):
		parts.append("hodem %d" % int(item["throw_damage"]))
	if item.has("durability"):
		parts.append("vydrží ještě %s" % Kit.plural(roundi(inv.durability_ratio(id) * item["durability"]), "ránu", "rány", "ran"))
	if item.has("fuel"):
		parts.append("Dobré na oheň" if item["fuel"] >= 90 else "Hodí se na oheň")
	if item.has("insulation"):
		parts.append("Hřeje, jako by bylo o %d °C víc" % int(item["insulation"]))
	if item.has("capacity_bonus"):
		parts.append("Uneseš o %d kg víc, stačí ho mít u sebe" % int(item["capacity_bonus"]))
	if id == "pochoden":
		parts.append("Zapálíš ji u ohniště. Hoří krátce, ale šelmy se jí bojí")
	if parts.is_empty():
		var uses := []
		for r in Items.RECIPES:
			if r["in"].has(id):
				uses.append(Items.item_name(r["id"]).to_lower())
		return "Potřebuješ na: %s." % ", ".join(uses) if not uses.is_empty() else ""
	return ", ".join(parts) + "."

func _recipe(r: Dictionary) -> Control:
	var id: String = r["id"]
	var src := sources()
	var can := Crafting.can_craft(id, src)
	var back := PanelContainer.new()
	var bg := Kit.brush_box(Color(0.10, 0.075, 0.06, 0.62 if can else 0.34), 22)
	bg.content_margin_top = 8
	bg.content_margin_bottom = 8
	back.add_theme_stylebox_override("panel", bg)
	var row := Kit.hbox(14)
	back.add_child(row)
	var icon: Control = Icon.new().setup(id, 50)
	icon.modulate.a = 1.0 if can else 0.55
	row.add_child(icon)
	var mid := Kit.vbox(1)
	mid.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(mid)
	var top := Kit.hbox(10)
	mid.add_child(top)
	top.add_child(Kit.label(Items.item_name(id), 20, Kit.BONE if can else Kit.BONE_DIM, Kit.bold_font()))
	var hint := Kit.label(r["hint"], 16, Kit.BONE_DIM)
	hint.size_flags_vertical = SIZE_SHRINK_CENTER
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.clip_text = true
	hint.tooltip_text = r["hint"]
	top.add_child(hint)
	var needs := Kit.hbox(16)
	mid.add_child(needs)
	for part in r["in"]:
		var have := Crafting.available(part, src)
		var need: int = r["in"][part]
		var cell := Kit.hbox(5)
		cell.add_child(Icon.new().setup(part, 24))
		cell.add_child(Kit.label("%s %d/%d" % [Items.item_name(part), have, need], 17, Color("c5d985") if have >= need else Color("f08a68")))
		needs.add_child(cell)
	var b := Kit.button("Vyrobit", _craft.bind(id), 18, Vector2(124, 42))
	b.disabled = not can
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(b)
	return back

func _craft(id: String) -> void:
	var into_stash: int = Game.stash.count(id)
	if Crafting.craft(id, sources()):
		Game.stats["crafted"] = int(Game.stats.get("crafted", 0)) + 1
		Kit.sound("craft")
		if Game.stash.count(id) > into_stash:
			Game.say("Vyrobeno: %s. Neuneseš to, leží v zásobách." % Items.item_name(id), "warn")
		else:
			Game.say("Vyrobeno: %s" % Items.item_name(id), "good")
			selected = id
	else:
		Game.say("Tohle už neuneseš.", "warn")
	mark()
