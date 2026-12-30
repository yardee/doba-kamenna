extends "res://scripts/ui/menu.gd"

const KEYS := [
	["W A S D", "chůze"], ["Myš", "rozhlížení"], ["Shift", "běh (ubírá dech)"], ["Mezerník", "skok"],
	["E", "sebrat, použít, mluvit; někdy je potřeba držet"], ["Levé tlačítko", "úder nebo použití nástroje"],
	["Pravé tlačítko", "míření; levým pak hodíš oštěp nebo harpunu"], ["1 – 6", "výběr nástroje"],
	["Q", "sníst nejlepší jídlo z vaku"], ["Tab", "vak a výroba"], ["Esc", "zavřít nabídku, pauza"],
]
const TIPS := [
	"Hořící oheň drží šelmy od jeskyně. Nenech ho vyhasnout.",
	"Hořící pochodeň šelmy zastraší, i když jsi daleko od ohně. Zapálíš ji u ohniště.",
	"Syrové maso škodí. Upeč ho na ohništi.",
	"Mamuta skolí jáma: vykopej ji kopací holí, zaraz kůly, zakryj větvemi a nalákej ho přes ni.",
	"Od sedmého dne je zima. Bez pláště daleko nedojdeš.",
]
var _return: Callable

func _init() -> void:
	state = ""
	hides_hud = true
	dim = 0.72

func close() -> void:
	hud.close_controls()

func build() -> void:
	var box := panel(Vector2(860, 700), 44)
	title_row(box, "nasleduj", "Ovládání", "Esc zpět")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 3)
	box.add_child(grid)
	for k in KEYS:
		var key := Kit.label(k[0], 18, Color("fff6df"), Kit.bold_font())
		key.custom_minimum_size = Vector2(190, 36)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		key.add_theme_stylebox_override("normal", Kit.brush_box(Color(0.10, 0.075, 0.06, 0.8), 12))
		grid.add_child(key)
		var what := Kit.label(k[1], 19)
		what.size_flags_vertical = SIZE_SHRINK_CENTER
		grid.add_child(what)
	for t in TIPS:
		box.add_child(Kit.label("·  " + t, 17, Color("e6b877")))
	box.add_child(Kit.spacer())
	var b := Kit.button("Zpět", close, 21, Vector2(220, 48))
	b.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.add_child(b)
