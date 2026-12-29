extends Control
## First steps, then the preparations for winter, that tick themselves off. Progress lives in Game.stats["goals"] as a bit mask, so it is saved with the game.
const Kit = preload("res://scripts/ui/kit.gd")
const Icons = preload("res://scripts/ui/icons.gd")

const LIST := [
	["sticks", "Nasbírej 3 klacky", "klacek"],
	["klin", "Vyrob pěstní klín (Tab)", "klin"],
	["feed", "Přilož na oheň", "warmth"],
	["spear", "Vyrob oštěp", "ostep"],
	["drink", "Napij se z řeky", "water"],
	["food", "Sežeň jídlo", "food"],
	["job", "Dej někomu z tlupy práci", "nasleduj"],
	["sleep", "Vyspi se u ohně", "moon"],
	["cloak", "Vyrob si kožešinový plášť", "plast"],
	["wood", "Měj v zásobách 30 kusů dřeva", "drevo"],
	["larder", "Měj v zásobách 20 pečených jídel", "maso_pecene"],
	["cloaks", "Dej do zásob plášť pro každého", "kuze"],
	["beast", "Ulov mamuta nebo lva", "lov"],
]
const FIRST_STEPS := 8
const WOOD := 30
const LARDER := 20
const SHOWN := 4

var _fade := {}
var _start_food := -1
var _tick := 0.0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(320, 200)
	size = custom_minimum_size

func mask() -> int:
	return int(Game.stats.get("goals", 0))

func is_done(key: String) -> bool:
	return mask() & (1 << _index(key)) != 0

func all_done() -> bool:
	return mask() == (1 << LIST.size()) - 1

func first_steps_done() -> bool:
	var first := (1 << FIRST_STEPS) - 1
	return mask() & first == first

func complete(key: String) -> void:
	if is_done(key):
		return
	Game.stats["goals"] = mask() | (1 << _index(key))
	_fade[key] = 2.6
	Kit.sound("ui")
	queue_redraw()
	if all_done():
		Game.say("Lépe už se na zimu připravit nejde.", "good")
	elif _index(key) < FIRST_STEPS and first_steps_done():
		Game.say("Umíš přežít. Teď se připrav na zimu: jídlo, dřevo, pláště.", "good")

func _index(key: String) -> int:
	for i in LIST.size():
		if LIST[i][0] == key:
			return i
	return 0

func _process(delta: float) -> void:
	if not _fade.is_empty():
		for k in _fade.keys():
			_fade[k] -= delta
			if _fade[k] <= 0.0:
				_fade.erase(k)
		queue_redraw()
	_tick -= delta
	if _tick > 0.0 or Game.player == null or not (Game.state == "playing" or Game.state == "menu"):
		return
	_tick = 0.3
	_check()

func _food_count(inv) -> int:
	var n := 0
	for id in inv.items:
		if float(Kit.Items.prop(id, "food", 0.0)) > 0.0:
			n += inv.count(id)
	return n

func _check() -> void:
	var inv = Game.player.get("inventory")
	if inv:
		if inv.count("klacek") >= 3:
			complete("sticks")
		if inv.has("klin"):
			complete("klin")
		if inv.has("ostep"):
			complete("spear")
		var food := _food_count(inv)
		if _start_food >= 0 and food > _start_food:
			complete("food")
		_start_food = food
	if first_steps_done():
		_check_winter(inv)

func _check_winter(inv) -> void:
	if inv and inv.has("plast"):
		complete("cloak")
	if Game.stash.count("drevo") >= WOOD:
		complete("wood")
	if Game.stash.count("maso_pecene") + Game.stash.count("ryba_pecena") >= LARDER:
		complete("larder")
	if Game.tribe and Game.tribe.alive_count() > 0:
		var bare: int = Game.tribe.members.filter(func(m) -> bool: return is_instance_valid(m) and not m.is_dead() and not m.get("cloak")).size()
		if Game.stash.count("plast") >= bare:
			complete("cloaks")
	for a: Node in get_tree().get_nodes_in_group("animals"):
		if a.get("species") in ["mamut", "lev"] and a.get("killed_by_player"):
			complete("beast")

func _draw() -> void:
	var winter := first_steps_done() and not _fade.keys().any(func(k: String) -> bool: return _index(k) < FIRST_STEPS)
	if (all_done() or winter and Game.day > Game.LAST_WINTER_DAY) and _fade.is_empty():
		return
	var y := 8.0
	draw_texture_rect(Kit.brush(), Rect2(-14, -6, 200, 38), false, Color(0.09, 0.07, 0.055, 0.72))
	Kit.text(self, Vector2(8, y + 14), "Na zimu" if winter else "První kroky", 19, Kit.OCHRE, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.head_font())
	y += 34.0
	var shown := 0
	for g in LIST.slice(FIRST_STEPS) if winter else LIST.slice(0, FIRST_STEPS):
		var key: String = g[0]
		var fading: float = _fade.get(key, 0.0)
		if is_done(key) and fading <= 0.0:
			continue
		if shown >= SHOWN:
			break
		shown += 1
		var a := clampf(fading, 0.0, 1.0) if is_done(key) else 1.0
		draw_texture_rect(Kit.brush(), Rect2(-10, y - 5, maxf(292.0, Kit.text_width(g[1], 18, Kit.hud_font()) + 90.0), 36), false, Color(0.09, 0.07, 0.055, 0.55 * a))
		Icons.draw(self, "check" if is_done(key) else g[2], Rect2(4, y - 1, 27, 27), a)
		Kit.text(self, Vector2(40, y + 19), g[1], 18, Color(Kit.MOSS if is_done(key) else Kit.BONE, a))
		y += 37.0
