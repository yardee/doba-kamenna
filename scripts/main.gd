extends Node3D
## Builds the whole game from code. Order matters: later systems read earlier ones through Game.

const SYSTEMS := [
	["world", "res://scripts/world/world.gd"],
	["sky", "res://scripts/world/sky.gd"],
	["fire", "res://scripts/fire/fire.gd"],
	["animals", "res://scripts/animals/animal_manager.gd"],
	["tribe", "res://scripts/tribe/tribe.gd"],
	["player", "res://scripts/player/player.gd"],
	["audio", "res://scripts/audio/audio.gd"],
	["hud", "res://scripts/ui/hud.gd"],
]

func _ready() -> void:
	if Game.stash.items.is_empty() and Game.pending == "":
		Game.reset()
	for entry in SYSTEMS:
		if not ResourceLoader.exists(entry[1]):
			push_warning("missing system " + entry[0])
			continue
		var node: Node = load(entry[1]).new()
		node.name = entry[0].capitalize()
		Game.set(entry[0], node)
		if entry[0] == "fire":
			node.position = Game.world.FIRE_POS
		elif entry[0] == "player":
			node.position = Game.world.PLAYER_SPAWN
		add_child(node)
	var next: String = Game.pending
	Game.pending = ""
	if next == "load" and not Game.load_game():
		Game.say("Uloženou hru se nepodařilo načíst, začínáš znovu.", "warn")
	if next == "":
		get_tree().paused = true
		Game.state_changed.emit("title")
	else:
		Game.set_state("playing")
