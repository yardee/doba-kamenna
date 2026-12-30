extends RefCounted
## Item and recipe data. Use via: const Items = preload("res://scripts/core/items.gd")

const DATA := {
	"klacek": {"name": "Klacek", "weight": 0.5, "color": Color("8a6136"), "fuel": 25.0},
	"drevo": {"name": "Dřevo", "weight": 2.0, "color": Color("6b4526"), "fuel": 90.0},
	"kamen": {"name": "Kámen", "weight": 1.5, "color": Color("8d8a82")},
	"pazourek": {"name": "Pazourek", "weight": 0.5, "color": Color("4a4f57")},
	"vlakno": {"name": "Lýko", "weight": 0.1, "color": Color("a3a35a"), "fuel": 5.0},
	"kuze": {"name": "Kůže", "weight": 1.0, "color": Color("9c6b43")},
	"kost": {"name": "Kost", "weight": 0.5, "color": Color("e6dcc3")},
	"bobule": {"name": "Bobule", "weight": 0.1, "color": Color("a3243b"), "food": 6.0, "water": 3.0},
	"maso": {"name": "Syrové maso", "weight": 0.7, "color": Color("b0453a"), "food": 10.0, "harm": 8.0, "cooks_to": "maso_pecene"},
	"maso_pecene": {"name": "Pečené maso", "weight": 0.6, "color": Color("7a3f1e"), "food": 38.0},
	"ryba": {"name": "Syrová ryba", "weight": 0.6, "color": Color("8fa7b3"), "food": 8.0, "harm": 4.0, "cooks_to": "ryba_pecena"},
	"ryba_pecena": {"name": "Pečená ryba", "weight": 0.5, "color": Color("b98548"), "food": 28.0},
	"klin": {"name": "Pěstní klín", "weight": 0.8, "color": Color("5a5f66"), "tool": true, "damage": 14.0, "reach": 2.0, "durability": 60},
	"sekera": {"name": "Kamenná sekera", "weight": 1.8, "color": Color("777a7c"), "tool": true, "damage": 24.0, "reach": 2.3, "durability": 90},
	"ostep": {"name": "Oštěp", "weight": 1.5, "color": Color("a57b4a"), "tool": true, "damage": 34.0, "reach": 3.2, "durability": 50, "throwable": true, "throw_damage": 50.0},
	"harpuna": {"name": "Kostěná harpuna", "weight": 1.2, "color": Color("d8ccb0"), "tool": true, "damage": 22.0, "reach": 3.4, "durability": 45, "throwable": true, "throw_damage": 30.0},
	"pochoden": {"name": "Pochodeň", "weight": 0.8, "color": Color("d9772b"), "tool": true, "damage": 10.0, "reach": 2.2, "burn_seconds": 180.0},
	"hul": {"name": "Kopací hůl", "weight": 1.0, "color": Color("8a6136"), "tool": true, "damage": 12.0, "reach": 2.4, "durability": 40},
	"plast": {"name": "Kožešinový plášť", "weight": 2.0, "color": Color("7d5a3a"), "wear": true, "insulation": 10.0},
	"vak": {"name": "Kožený vak", "weight": 0.5, "color": Color("86582f"), "wear": true, "capacity_bonus": 20.0},
}

const RECIPES := [
	{"id": "klin", "in": {"pazourek": 2}, "hint": "Stáhneš jím zvěř a odštípneš větve."},
	{"id": "sekera", "in": {"klacek": 1, "kamen": 1, "vlakno": 2}, "hint": "Pokácí strom."},
	{"id": "ostep", "in": {"klacek": 2, "pazourek": 1, "vlakno": 1}, "hint": "Lov i obrana. Dá se hodit."},
	{"id": "harpuna", "in": {"klacek": 1, "kost": 2, "vlakno": 2}, "hint": "Na ryby je nejlepší."},
	{"id": "pochoden", "in": {"klacek": 1, "vlakno": 2}, "hint": "Zapal ji o ohniště. Šelmy se jí bojí."},
	{"id": "hul", "in": {"klacek": 2, "vlakno": 1}, "hint": "Vykopeš s ní jámu na mamuta."},
	{"id": "plast", "in": {"kuze": 3, "vlakno": 3}, "hint": "V zimě bez něj zmrzneš."},
	{"id": "vak", "in": {"kuze": 2, "vlakno": 2}, "hint": "Uneseš víc."},
]

static func get_item(id: String) -> Dictionary:
	return DATA.get(id, {})

static func item_name(id: String) -> String:
	return DATA[id]["name"] if DATA.has(id) else id

static func prop(id: String, key: String, default_value = null):
	return DATA[id].get(key, default_value) if DATA.has(id) else default_value

static func recipe(id: String) -> Dictionary:
	for r in RECIPES:
		if r["id"] == id:
			return r
	return {}
