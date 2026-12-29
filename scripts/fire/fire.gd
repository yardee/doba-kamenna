extends Node3D
## The hearth: fuel, warnings, relighting, cooking and heat. fire_visual.gd draws it.
const Items = preload("res://scripts/core/items.gd")
const Visual = preload("res://scripts/fire/fire_visual.gd")

signal went_out
signal lit

const MAX_FUEL := 600.0
const START_FUEL := 240.0
## A freshly rubbed flame lasts at least this long, enough to fetch more wood.
const IGNITE_FUEL := 60.0
const WINTER_BURN := 2.0
const HEAT := 26.0
const HEAT_RADIUS := 9.0
const RELIGHT := {"klacek": 1, "vlakno": 2}
const RELIGHT_SECONDS := 6.0
const LOW := 90.0
const CRITICAL := 30.0
const EMBER_COOLING := 45.0
const SMOULDER_SECONDS := 150.0

var fuel := START_FUEL

var _burning := true
var _warned_low := false
var _warned_critical := false
var _visual: Visual
var _shown := 0.0
var _since_out := 1000.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("interactable")
	_visual = Visual.new()
	add_child(_visual)
	_add_collision()
	_snap_visual()
	Game.state_changed.connect(_on_state_changed)

func _on_state_changed(state: String) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE if state == "paused" else Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	if Game.state == "playing" or Game.state == "menu":
		_burn(delta * Game.time_scale)
	_shown = lerpf(_shown, strength(), 1.0 - exp(-delta * 1.8))
	if not _burning and _shown < 0.01:
		_shown = 0.0
	_push_visual(true)

func _burn(seconds: float) -> void:
	if not _burning:
		_since_out += seconds
		return
	fuel = maxf(0.0, fuel - seconds * burn_rate())
	if fuel <= 0.0:
		extinguish()
	elif fuel < CRITICAL and not _warned_critical:
		_warned_critical = true
		_warned_low = true
		Game.say("Oheň dohasíná! Rychle přilož.", "danger")
	elif fuel < LOW and not _warned_low:
		_warned_low = true
		Game.say("Oheň slábne. Přines dřevo nebo klacky.", "warn")

func burn_rate() -> float:
	return lerpf(1.0, WINTER_BURN, Game.winter())

func is_lit() -> bool:
	return _burning

## Size of the flames, 0 when out, 1 for a big fire.
func strength() -> float:
	if not _burning:
		return 0.0
	return lerpf(0.13, 1.0, pow(clampf(fuel / 480.0, 0.0, 1.0), 0.65))

## Only adds; the caller removes the item. False when it does not burn or the hearth is full.
func add_fuel(item_id: String) -> bool:
	var value: float = Items.prop(item_id, "fuel", 0.0)
	if value <= 0.0 or fuel >= MAX_FUEL - 1.0:
		return false
	fuel = minf(MAX_FUEL, fuel + value)
	_rearm_warnings()
	if _burning:
		_visual.flare_up(clampf(value / 90.0, 0.2, 0.9))
	_sound("fuel", linear_to_db(clampf(value / 60.0, 0.35, 1.0)))
	return true

func ignite() -> void:
	if _burning:
		return
	_burning = true
	fuel = maxf(fuel, IGNITE_FUEL)
	_rearm_warnings()
	_visual.flare_up(0.7)
	_sound("ignite")
	lit.emit()

func extinguish() -> void:
	if not _burning:
		return
	_burning = false
	_since_out = 0.0
	_sound("fire_out")
	Game.say("Oheň vyhasl. Šelmy se už nemají čeho bát.", "danger")
	went_out.emit()

func heat_at(pos: Vector3) -> float:
	if not _burning:
		return 0.0
	var origin := global_position if is_inside_tree() else position
	var near := 1.0 - smoothstep(1.2, HEAT_RADIUS, origin.distance_to(pos))
	return HEAT * near * lerpf(0.55, 1.0, smoothstep(0.0, 180.0, fuel))

## Returns the cooked item id, or "" when the fire is out or the item cannot be cooked. The caller swaps the items.
func cook(item_id: String) -> String:
	if not _burning:
		return ""
	var result: String = Items.prop(item_id, "cooks_to", "")
	if result != "":
		_sound("sizzle")
	return result

## True when the given inventories together hold what friction lighting needs.
func can_relight(sources: Array) -> bool:
	for id in RELIGHT:
		var have := 0
		for s in sources:
			have += s.count(id)
		if have < RELIGHT[id]:
			return false
	return true

## Takes the ingredients from the inventories in order and lights the fire.
func relight(sources: Array) -> bool:
	if _burning or not can_relight(sources):
		return false
	for id in RELIGHT:
		var need: int = RELIGHT[id]
		for s in sources:
			var take := mini(need, s.count(id))
			if take > 0:
				s.remove(id, take)
				need -= take
	ignite()
	return true

func get_prompt(player) -> String:
	if _burning:
		return "Ohniště"
	return "Rozdělat oheň třením" if can_relight(_sources(player)) else "Vyhaslé ohniště"

func hold_time(player) -> float:
	return RELIGHT_SECONDS if not _burning and can_relight(_sources(player)) else 0.0

func interact_radius() -> float:
	return 2.6

func interact(player) -> void:
	if _burning:
		if Game.hud:
			Game.hud.open_fire(self)
	elif relight(_sources(player)):
		Game.say("Jiskra chytla, oheň zase hoří. Přilož, než dohoří.", "good")
	else:
		Game.say("Na rozdělání ohně potřebuješ 1 klacek a 2 lýka.", "warn")

func save_data() -> Dictionary:
	return {"fuel": fuel, "lit": _burning, "since_out": _since_out}

func load_data(d: Dictionary) -> void:
	fuel = clampf(float(d.get("fuel", START_FUEL)), 0.0, MAX_FUEL)
	_burning = bool(d.get("lit", true)) and fuel > 0.0
	_since_out = float(d.get("since_out", 1000.0))
	_warned_low = fuel < LOW
	_warned_critical = fuel < CRITICAL
	_snap_visual()

func _sources(player) -> Array:
	var bag = player.get("inventory") if player else null
	return [bag, Game.stash] if bag else [Game.stash]

func _rearm_warnings() -> void:
	if fuel > LOW + 15.0:
		_warned_low = false
	if fuel > CRITICAL + 10.0:
		_warned_critical = false

func _sound(sound: String, volume_db := 0.0) -> void:
	if Game.audio and is_inside_tree():
		Game.audio.play(sound, global_position + Vector3.UP * 0.3, volume_db)

func _snap_visual() -> void:
	if _visual == null:
		return
	_shown = strength()
	_push_visual(false)

func _push_visual(animate: bool) -> void:
	_visual.strength = _shown
	_visual.ember = lerpf(0.55, 1.0, _shown) if _burning else 0.6 * exp(-_since_out * 3.0 / EMBER_COOLING)
	_visual.smoulder = 0.0 if _burning else 1.0 - smoothstep(10.0, SMOULDER_SECONDS, _since_out)
	_visual.set_logs(fuel / MAX_FUEL, animate)

func _add_collision() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.85
	cylinder.height = 0.6
	shape.shape = cylinder
	shape.position.y = 0.1
	body.add_child(shape)
	add_child(body)
