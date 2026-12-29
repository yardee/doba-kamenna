extends Node
## Autoload "Game": clock, season, shared stash, messages, saving and references to the systems.
const Inventory = preload("res://scripts/core/inventory.gd")

signal message(text: String, kind: String)
signal day_started(day: int)
signal game_over(cause: String)
signal winter_survived
signal state_changed(state: String)

const DAY_SECONDS := 480.0
const SAVE_PATH := "user://save.json"
const FIRST_WINTER_DAY := 7
const LAST_WINTER_DAY := 14

## "title", "playing", "menu" (world runs, mouse free), "paused", "dead"
var state := "title"
## What main.gd does once the scene is built: "" shows the title, "new" or "load" starts playing.
var pending := ""
var day := 1
var hour := 8.0
var time_scale := 1.0
## False while another application is in front.
var focused := true
## Test windows usually stay in the background and have to keep running.
var pause_when_away := true
var stats := {"killed": 0, "fish": 0, "crafted": 0}
var stash := Inventory.new(0.0)

var world: Node3D
var sky: Node3D
var fire: Node3D
var player: Node3D
var tribe: Node3D
var animals: Node3D
var audio: Node
var hud: CanvasLayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pause_when_away = not Array(OS.get_cmdline_args()).any(func(a: String) -> bool: return a.contains("tests/"))

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			focused = true
		NOTIFICATION_WM_CLOSE_REQUEST:
			save_game()

func _process(delta: float) -> void:
	if state == "playing" or state == "menu":
		advance(delta * time_scale)

func advance(seconds: float) -> void:
	hour += seconds * 24.0 / DAY_SECONDS
	while hour >= 24.0:
		hour -= 24.0
		day += 1
		day_started.emit(day)
		if day == LAST_WINTER_DAY + 1:
			winter_survived.emit()

func set_state(s: String) -> void:
	if state == s:
		return
	state = s
	get_tree().paused = s == "paused" or s == "title"
	state_changed.emit(s)

func is_night() -> bool:
	return hour < 5.5 or hour > 20.5

## 0 at deep night, 1 at full day.
func daylight() -> float:
	return smoothstep(5.0, 7.5, hour) * (1.0 - smoothstep(18.5, 21.0, hour))

## 0 in summer, 1 in the middle of winter.
func winter() -> float:
	var d := day + hour / 24.0
	return smoothstep(FIRST_WINTER_DAY - 2.0, FIRST_WINTER_DAY + 1.0, d) * (1.0 - smoothstep(LAST_WINTER_DAY - 0.5, LAST_WINTER_DAY + 1.5, d))

func season_name() -> String:
	if day < FIRST_WINTER_DAY - 2:
		return "Pozdní léto"
	if day < FIRST_WINTER_DAY:
		return "Podzim"
	return "Zima" if day <= LAST_WINTER_DAY else "Jaro"

func outdoor_temperature() -> float:
	return lerpf(6.0, 19.0, daylight()) - winter() * 20.0

## What a body at pos feels, including the shelter of the cave and the heat of the fire.
func temperature_at(pos: Vector3) -> float:
	var t := outdoor_temperature()
	if world and world.is_in_cave(pos):
		t = lerpf(t, 9.0, 0.6)
	if fire:
		t += fire.heat_at(pos)
	return t

func say(text: String, kind := "info") -> void:
	message.emit(text, kind)

func end_game(cause: String) -> void:
	if state == "dead":
		return
	delete_save()
	set_state("dead")
	game_over.emit(cause)

func new_game() -> void:
	delete_save()
	_rebuild("new")

func continue_game() -> void:
	_rebuild("load")

func to_title() -> void:
	_rebuild("")

func _rebuild(next: String) -> void:
	reset()
	pending = next
	state = "title"
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func reset() -> void:
	day = 1
	hour = 8.0
	time_scale = 1.0
	stats = {"killed": 0, "fish": 0, "crafted": 0}
	stash = Inventory.new(0.0)
	stash.load_data({"items": {"klacek": 6, "bobule": 12, "pazourek": 1, "maso_pecene": 2}})

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func save_game() -> bool:
	if state == "title" or state == "dead" or not is_instance_valid(player) or player.is_dead():
		return false
	var data := {"version": 1, "day": day, "hour": hour, "stats": stats, "stash": stash.save_data()}
	for key in ["world", "fire", "player", "tribe", "animals"]:
		var node: Node = get(key)
		if node and node.has_method("save_data"):
			data[key] = node.save_data()
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	return true

func load_game() -> bool:
	if not has_save():
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return false
	day = int(data.get("day", 1))
	hour = float(data.get("hour", 8.0))
	stats = data.get("stats", stats)
	stash.load_data(data.get("stash", {}))
	for key in ["world", "fire", "player", "tribe", "animals"]:
		var node: Node = get(key)
		if node and data.has(key) and node.has_method("load_data"):
			node.load_data(data[key])
	return true
