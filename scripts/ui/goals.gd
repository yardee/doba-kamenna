extends Control
## First steps that tick themselves off. Progress lives in Game.stats["goals"] as a bit mask, so it is saved with the game.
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
]
const SHOWN := 4

var _fade := {}
var _last_water := -1.0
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

func complete(key: String) -> void:
	if is_done(key):
		return
	Game.stats["goals"] = mask() | (1 << _index(key))
	_fade[key] = 2.6
	Kit.sound("ui")
	queue_redraw()
	if all_done():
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
	var v = Game.player.get("vitals")
	if v:
		if _last_water >= 0.0 and v.water - _last_water >= 8.0:
			complete("drink")
		_last_water = v.water

func _draw() -> void:
	if all_done() and _fade.is_empty():
		return
	var y := 8.0
	draw_texture_rect(Kit.brush(), Rect2(-14, -6, 200, 38), false, Color(0.09, 0.07, 0.055, 0.72))
	Kit.text(self, Vector2(8, y + 14), "První kroky", 19, Kit.OCHRE, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.head_font())
	y += 34.0
	var shown := 0
	for g in LIST:
		var key: String = g[0]
		var fading: float = _fade.get(key, 0.0)
		if is_done(key) and fading <= 0.0:
			continue
		if shown >= SHOWN:
			break
		shown += 1
		var a := clampf(fading, 0.0, 1.0) if is_done(key) else 1.0
		draw_texture_rect(Kit.brush(), Rect2(-10, y - 5, 292, 36), false, Color(0.09, 0.07, 0.055, 0.55 * a))
		Icons.draw(self, "check" if is_done(key) else g[2], Rect2(4, y - 1, 27, 27), a)
		Kit.text(self, Vector2(40, y + 19), g[1], 18, Color(Kit.MOSS if is_done(key) else Kit.BONE, a))
		y += 37.0
