extends "res://scripts/ui/menu.gd"
## Death, or the spring after the first winter.
const Art = preload("res://scripts/ui/cave_art.gd")

const CAUSES := {
	"hlad": "Zabil tě hlad.", "žízeň": "Zabila tě žízeň.", "zima": "Umrzl jsi.", "mráz": "Umrzl jsi.",
	"zkažené jídlo": "Otrávilo tě syrové jídlo.", "utonutí": "Utopil ses.", "voda": "Utopil ses.", "pád": "Zabil tě pád.", "jáma": "Nabodl ses na kůly ve vlastní jámě.", "zranění": "Podlehl jsi zraněním.",
	"vlk": "Roztrhali tě vlci.", "medved": "Zabil tě medvěd.", "medvěd": "Zabil tě medvěd.", "lev": "Zabil tě jeskynní lev.",
	"jeskynní lev": "Zabil tě jeskynní lev.", "mamut": "Ušlapal tě mamut.", "divocak": "Zabil tě divočák.", "divočák": "Zabil tě divočák.",
}

class Scene extends Control:
	var won := false
	func _draw() -> void:
		var c := size * 0.5
		if won:
			Icons.draw(self, "sun", Rect2(c - Vector2(70, 70), Vector2(140, 140)))
			Art.figure(self, "deer", Vector2(c.x - 280, c.y - 50), 0.8, Color(0.80, 0.47, 0.20))
			Art.figure(self, "bison", Vector2(c.x + 290, c.y - 48), 0.86, Color(0.62, 0.26, 0.14), true)
			Art.figure(self, "hand", Vector2(c.x - 390, c.y - 44), 0.85, Color(0.85, 0.54, 0.24))
			Art.figure(self, "hand", Vector2(c.x + 390, c.y - 44), 0.85, Color(0.85, 0.54, 0.24), true)
		else:
			Art.figure(self, "hand", Vector2(c.x - 48, c.y - 50), 1.0, Color(0.58, 0.16, 0.09))
			for i in 3:
				Art.figure(self, "hand", Vector2(c.x - 170 - i * 92, c.y - 24 + i * 5), 0.7, Color(0.42, 0.24, 0.15, 0.75 - i * 0.2))
				Art.figure(self, "hand", Vector2(c.x + 170 + i * 92, c.y - 24 + i * 5), 0.7, Color(0.42, 0.24, 0.15, 0.75 - i * 0.2), true)

var won := false
var cause := ""

func _init() -> void:
	hides_hud = true
	closable = false

## A shield swallows the clicks of a player who was still swinging when this appeared.
func open(owner_hud: CanvasLayer) -> void:
	state = "paused" if won else ""
	dim = 0.6 if won else 0.82
	super(owner_hud)
	var shield := Control.new()
	shield.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shield)
	var guard := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	guard.tween_interval(1.2)
	guard.tween_callback(shield.queue_free)
	if not won:
		modulate.a = 0.0
		var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.tween_property(self, "modulate:a", 1.0, 2.2)

static func cause_text(c: String) -> String:
	var key := c.strip_edges().to_lower()
	if CAUSES.has(key):
		return CAUSES[key]
	return "Příčina: %s" % c if c != "" else "Pravěk nezná slitování."

func build() -> void:
	var box := panel(Vector2(960, 590), 46)
	var art := Scene.new()
	art.won = won
	art.custom_minimum_size.y = 128
	box.add_child(art)
	_center(box, Kit.heading("Přežil jsi zimu" if won else "Tvůj příběh končí", 54, Kit.OCHRE if won else Color("d2573a")))
	var alive := 0
	if Game.tribe:
		alive = Game.tribe.alive_count()
	var spring := "Do údolí se vrací zvěř. " + ("Tlupa žije díky tobě." if alive > 0 else "Zbyl jsi sám, ale žiješ.")
	_center(box, Kit.label(spring if won else cause_text(cause), 23))
	var grid := Kit.hbox(18)
	grid.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(Kit.spacer(false, 4))
	box.add_child(grid)
	for s in [["sun", Game.day, "den v divočině", "dny v divočině", "dní v divočině"], ["ostep", int(Game.stats.get("killed", 0)), "úlovek", "úlovky", "úlovků"],
			["ryba", int(Game.stats.get("fish", 0)), "ryba", "ryby", "ryb"], ["klin", int(Game.stats.get("crafted", 0)), "výrobek", "výrobky", "výrobků"],
			["nasleduj", alive, "živý z tlupy", "živí z tlupy", "živých z tlupy"]]:
		var cell := Kit.vbox(0)
		cell.custom_minimum_size.x = 152
		grid.add_child(cell)
		var icon: Control = Icon.new().setup(s[0], 58)
		icon.size_flags_horizontal = SIZE_SHRINK_CENTER
		cell.add_child(icon)
		_center(cell, Kit.label(str(s[1]), 34, Kit.BONE, Kit.bold_font()))
		_center(cell, Kit.label(Kit.form(s[1], s[2], s[3], s[4]), 17, Kit.BONE_DIM))
	box.add_child(Kit.spacer())
	var row := Kit.hbox(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var px := Vector2(250, 56)
	if won:
		row.add_child(Kit.button("Hrát dál", hud.finish_celebration, 23, px))
	else:
		row.add_child(Kit.button("Nová hra", hud.start_new, 23, px))
	row.add_child(Kit.button("Konec do menu", hud.leave_to_title, 23, px))

func _center(box: Control, l: Label) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
