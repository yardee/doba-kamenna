extends Control
## Base of every screen: dimmed backdrop, stone slab, refresh when marked dirty.
const Kit = preload("res://scripts/ui/kit.gd")
const Icons = preload("res://scripts/ui/icons.gd")
const Icon = preload("res://scripts/ui/icon.gd")
const Items = preload("res://scripts/core/items.gd")
const StonePanel = preload("res://scripts/ui/stone_panel.gd")

var hud: CanvasLayer
## Game state this screen needs; "" leaves the state alone.
var state := "menu"
var hides_hud := false
var closable := true
var dim := 0.0
var _dirty := false
var _watched := []

func open(owner_hud: CanvasLayer) -> void:
	hud = owner_hud
	theme = Kit.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	if dim > 0.0:
		var back := ColorRect.new()
		back.color = Color(0.05, 0.035, 0.025, dim)
		back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		back.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(back)
	build()
	refresh()
	modulate.a = 0.0
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(self, "modulate:a", 1.0, 0.16)

func build() -> void:
	pass

func refresh() -> void:
	pass

func close() -> void:
	hud.close_menus()

func mark() -> void:
	_dirty = true

func watch(inventory) -> void:
	if inventory and not inventory.changed.is_connected(mark):
		inventory.changed.connect(mark)
		_watched.append(inventory)

func _exit_tree() -> void:
	for i in _watched:
		if i.changed.is_connected(mark):
			i.changed.disconnect(mark)
	_watched.clear()

## Rebuilding under a held mouse button would swallow the click.
func _process(_delta: float) -> void:
	if _dirty and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dirty = false
		refresh()

func panel(px: Vector2, margin := 34, offset := Vector2.ZERO) -> VBoxContainer:
	var p: PanelContainer = StonePanel.new()
	add_child(p)
	p.setup(margin)
	p.custom_minimum_size = px
	p.set_anchors_preset(PRESET_CENTER)
	p.grow_horizontal = GROW_DIRECTION_BOTH
	p.grow_vertical = GROW_DIRECTION_BOTH
	p.offset_left = -px.x * 0.5 + offset.x
	p.offset_right = px.x * 0.5 + offset.x
	p.offset_top = -px.y * 0.5 + offset.y
	p.offset_bottom = px.y * 0.5 + offset.y
	var box := Kit.vbox(12)
	p.add_child(box)
	return box

func title_row(box: Control, icon_id: String, text: String, note := "Esc zavřít") -> HBoxContainer:
	var row := Kit.hbox(14)
	box.add_child(row)
	row.add_child(Icon.new().setup(icon_id, 44))
	row.add_child(Kit.heading(text, 34))
	row.add_child(Kit.spacer())
	if note != "":
		var l := Kit.label(note, 16, Kit.BONE_DIM)
		l.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(l)
	return row

func scroll(box: Control) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = SIZE_EXPAND_FILL
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_child(s)
	var inner := Kit.vbox(4)
	inner.size_flags_horizontal = SIZE_EXPAND_FILL
	s.add_child(inner)
	return inner

func bag():
	return Game.player.get("inventory") if Game.player else null

func near_camp() -> bool:
	return Game.player != null and Game.fire != null and Game.player.global_position.distance_to(Game.fire.global_position) <= 8.0

## Bag first, the tribe's stash too when standing in the camp.
func sources() -> Array:
	var out := []
	if bag():
		out.append(bag())
	if near_camp():
		out.append(Game.stash)
	return out

static func sorted_ids(inv) -> Array:
	var out := []
	for id in Items.DATA:
		if inv and inv.count(id) > 0:
			out.append(id)
	return out

static func num(v: float) -> String:
	return ("%.1f" % v).replace(".", ",").trim_suffix(",0")
