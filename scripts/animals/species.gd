extends RefCounted
## Tuning table of all land animals. Distances in metres, times in seconds.
## body: [half width, half length, height of the back]. reach is measured from the animal's centre to the victim's centre.

const DATA := {
	"zajic": {"name": "Zajíc", "gen": "zajíce", "hp": 10.0, "damage": 0.0, "body": [0.14, 0.26, 0.32], "walk": 0.9, "run": 8.0, "turn": 9.0,
		"sight": 16.0, "hearing": 14.0, "fov": 0.75, "skin_time": 1.5, "loot": {"maso": 2, "kost": 1}, "radius": 2.2, "clear": 0.0},
	"jelen": {"name": "Jelen", "gen": "jelena", "hp": 60.0, "damage": 0.0, "body": [0.28, 0.85, 1.35], "walk": 1.4, "run": 10.5, "turn": 5.0,
		"sight": 32.0, "hearing": 22.0, "fov": 0.7, "skin_time": 2.5, "loot": {"maso": 8, "kuze": 2, "kost": 4}, "radius": 2.6, "clear": 0.3},
	"divocak": {"name": "Divočák", "gen": "divočáka", "hp": 80.0, "damage": 16.0, "body": [0.3, 0.7, 0.95], "walk": 1.3, "run": 7.5, "turn": 2.6,
		"sight": 15.0, "hearing": 18.0, "fov": 0.5, "skin_time": 2.5, "loot": {"maso": 6, "kuze": 1, "kost": 3}, "radius": 2.5, "clear": 0.3,
		"windup": 0.0, "dash": 7.5, "reach": 1.65, "recover": 1.5},
	"vlk": {"name": "Vlk", "gen": "vlka", "hp": 45.0, "damage": 11.0, "body": [0.2, 0.65, 0.8], "walk": 1.5, "run": 7.8, "turn": 6.0,
		"sight": 38.0, "hearing": 30.0, "fov": 0.55, "skin_time": 2.5, "loot": {"maso": 3, "kuze": 2, "kost": 2}, "radius": 2.4, "clear": 0.2,
		"windup": 0.55, "dash": 8.5, "reach": 1.6, "recover": 0.9},
	"medved": {"name": "Medvěd", "gen": "medvěda", "hp": 220.0, "damage": 34.0, "body": [0.45, 1.0, 1.35], "walk": 1.4, "run": 7.6, "turn": 2.8,
		"sight": 26.0, "hearing": 24.0, "fov": 0.5, "skin_time": 3.5, "loot": {"maso": 14, "kuze": 4, "kost": 6}, "radius": 2.9, "clear": 0.5,
		"windup": 0.25, "dash": 4.2, "reach": 2.2, "recover": 1.3},
	"lev": {"name": "Jeskynní lev", "gen": "lva", "hp": 160.0, "damage": 30.0, "body": [0.34, 1.0, 1.2], "walk": 1.6, "run": 9.5, "turn": 3.8,
		"sight": 50.0, "hearing": 32.0, "fov": 0.6, "skin_time": 3.0, "loot": {"maso": 8, "kuze": 3, "kost": 4}, "radius": 2.8, "clear": 0.4,
		"windup": 0.45, "dash": 9.0, "reach": 2.0, "recover": 1.1},
	"mamut": {"name": "Mamut", "gen": "mamuta", "hp": 600.0, "damage": 55.0, "body": [1.05, 2.1, 3.2], "walk": 1.5, "run": 6.8, "turn": 1.5,
		"sight": 24.0, "hearing": 20.0, "fov": 0.5, "skin_time": 5.0, "loot": {"maso": 40, "kuze": 8, "kost": 16}, "radius": 4.2, "clear": 1.0,
		"windup": 0.0, "dash": 6.0, "reach": 4.1, "recover": 2.2},
}
const PREDATORS: Array[String] = ["vlk", "medved", "lev"]

static func is_predator(species: String) -> bool:
	return species in PREDATORS
