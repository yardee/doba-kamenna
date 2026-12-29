extends Node3D
## Wildlife population: who lives where, when it comes and goes, shared senses, fish and small effects.

const Species = preload("res://scripts/animals/species.gd")
const Animal = preload("res://scripts/animals/animal.gd")
const Fish = preload("res://scripts/animals/fish.gd")
const Model = preload("res://scripts/models/animal_model.gd")
const Effects = preload("res://scripts/animals/effects.gd")

const MAX_LAND := 18
## Peaceful animals leave this much of the cap to the predators.
const MAX_PEACEFUL := 14
const MAX_CARCASSES := 8
const HOSTILE_PLAYER := 60.0
const HOSTILE_CAVE := 45.0
const FISH_COUNT := 18
const PATHS_PER_FRAME := 2
const NEAR := 55.0
const MID := 95.0
const HIDE := 170.0
const LION_HOURS := 7.0
const MEADOWS := [Vector2(-52, 44), Vector2(62, 62), Vector2(-20, 88), Vector2(-88, 20), Vector2(88, 24)]
## Seconds of game time before a wiped out group is replaced.
const RETURN_AFTER := {"zajic": 45.0, "jelen": 110.0, "divocak": 170.0, "medved": 420.0, "vlk": 150.0, "lev": 480.0, "mamut": 1900.0}

var living: Array[Node3D] = []
var carcasses: Array[Node3D] = []
var fish: Array[Node3D] = []
## Living player and tribe members, refreshed a few times a second.
var people: Array[Node3D] = []
var groups: Array[Dictionary] = []
var clock := 0.0
## Turned off by tests that stage their own encounters.
var auto_spawn := true

var _paths_left := PATHS_PER_FRAME
var _frame := 0
var _slow := 0.0
var _people_in := 0.0
var _last_pos := {}
var _velocity := {}
var _ready_at := {}
var _hints := {}
var _next_group := 1
var _lion_day := 0
var _lion_hour := 0.0
var _lion_rolled := 0
var _wolf_rest_until := 0.0
var _howl_in := 60.0
var _danger := 0.0
var _effects: Effects

func _ready() -> void:
	Model.preload_all()
	_effects = Effects.new()
	add_child(_effects)
	_populate()
	for i in FISH_COUNT:
		var f := Fish.new()
		f.setup(self, i)
		add_child(f)
		fish.append(f)

func _player() -> Node3D:
	return Game.player if is_instance_valid(Game.player) and Game.player.is_inside_tree() else null

func _player_pos() -> Vector3:
	var p := _player()
	return p.global_position if p else Game.world.PLAYER_SPAWN

# --- the loop ---

func _physics_process(delta: float) -> void:
	_frame += 1
	_paths_left = PATHS_PER_FRAME
	clock += delta
	_track_people(delta)
	var scaled := delta * maxf(1.0, Game.time_scale)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.5
		_slow_tick(scaled / delta * 0.5)
	var center := _player_pos()
	var rush := minf(Game.time_scale, 3.0) if Game.time_scale > 1.0 else 1.0
	for i in range(living.size() - 1, -1, -1):
		if i >= living.size():
			continue
		var a := living[i] as Animal
		a.lod_debt += delta
		var every := 1 if a.lod == 0 else (3 if a.lod == 1 else 10)
		if (_frame + i) % every != 0:
			continue
		var step := a.lod_debt * (rush if a.lod > 0 else 1.0)
		a.lod_debt = 0.0
		var d := a.global_position.distance_to(center)
		a.lod = 0 if d < NEAR else (1 if d < MID else 2)
		if a.visible != (d < HIDE):
			a.visible = d < HIDE
			a.model.process_mode = Node.PROCESS_MODE_INHERIT if a.visible else Node.PROCESS_MODE_DISABLED
		a.tick(minf(step, 0.5))
	_danger = lerpf(_danger, _measure_danger(), 1.0 - exp(-delta * 3.0))

func _track_people(delta: float) -> void:
	_people_in -= delta
	if _people_in <= 0.0:
		_people_in = 0.25
		people.clear()
		for g: String in ["player", "tribe"]:
			for n in get_tree().get_nodes_in_group(g):
				if n is Node3D and n.has_method("is_dead") and not n.is_dead():
					people.append(n)
	for i in range(people.size() - 1, -1, -1):
		if not is_instance_valid(people[i]) or people[i].is_dead():
			people.remove_at(i)
			continue
		var p := people[i]
		var id := p.get_instance_id()
		var at := p.global_position
		var v: Vector3 = (at - _last_pos.get(id, at)) / delta
		v.y = 0.0
		_last_pos[id] = at
		if v.length() < 25.0:
			_velocity[id] = (_velocity.get(id, Vector3.ZERO) as Vector3).lerp(v, 1.0 - exp(-delta * 9.0))

func velocity_of(n: Node3D) -> Vector3:
	if n.is_in_group("animals"):
		return (n as CharacterBody3D).velocity
	return _velocity.get(n.get_instance_id(), Vector3.ZERO)

func speed_of(n: Node3D) -> float:
	return velocity_of(n).slide(Vector3.UP).length()

func take_path_budget() -> bool:
	_paths_left -= 1
	return _paths_left >= 0

func crowd_at(pos: Vector3, r: float) -> int:
	var n := 0
	for p in people:
		if p.global_position.distance_squared_to(pos) < r * r:
			n += 1
	return n

## Each warning text appears at most once per day and species.
func may_hint(topic: String) -> bool:
	if int(_hints.get(topic, 0)) == Game.day:
		return false
	_hints[topic] = Game.day
	return true

# --- difficulty ---

## 0 on the first day, 1 in the middle of winter.
func pressure() -> float:
	return clampf((Game.day - 1) / 12.0 + Game.winter() * 0.35, 0.0, 1.0)

func is_calm_day() -> bool:
	return Game.day == 1 or Game.day == 2 and Game.hour < 19.0

func wolf_boldness() -> float:
	if is_calm_day():
		return 0.0
	if Game.is_night():
		return 1.0 + 0.3 * pressure()
	return 0.25 + 0.65 * Game.winter()

# --- population ---

## Wanted groups now: species -> [number of groups, members in each].
func wanted() -> Dictionary:
	var d := Game.day
	var w := Game.winter()
	var out := {"mamut": [1, 2]}
	out["zajic"] = [2 if w > 0.5 else 4, 1]
	out["jelen"] = [1, 4] if d == 1 else ([1, 3] if w > 0.5 else [2, 3])
	out["divocak"] = [0 if d == 1 else 1, 1 if d < 4 else 2]
	out["medved"] = [1 if d >= 3 and w < 0.35 else 0, 1]
	out["lev"] = [1 if _lion_day == d and Game.hour > _lion_hour and Game.hour < _lion_hour + LION_HOURS else 0, 1]
	var wolves := 0
	if not is_calm_day() and _game_time() > _wolf_rest_until:
		wolves = 1 if Game.is_night() or w > 0.6 and (Game.hour < 7.5 or Game.hour > 16.0) else 0
	out["vlk"] = [wolves, 2 if d < 4 else (3 if d < 7 else (5 if w > 0.5 and d >= 10 else 4))]
	return out

func _game_time() -> float:
	return (Game.day - 1 + Game.hour / 24.0) * Game.DAY_SECONDS

func _roll_lion() -> void:
	if _lion_rolled == Game.day:
		return
	_lion_rolled = Game.day
	if Game.day >= 5 and randf() < 0.28 + 0.3 * Game.winter():
		_lion_day = Game.day
		_lion_hour = randf_range(4.0, 17.0)

func _populate() -> void:
	for species: String in wanted():
		var w: Array = wanted()[species]
		for i in int(w[0]):
			_spawn_group(species, w[1], true)

func _slow_tick(seconds: float) -> void:
	for i in range(carcasses.size() - 1, -1, -1):
		if i < carcasses.size():
			(carcasses[i] as Animal).tick_carcass(seconds)
	if not auto_spawn:
		return
	_roll_lion()
	_despawn()
	_distant_howl(seconds)
	var want := wanted()
	for species: String in want:
		var have: Array[Dictionary] = []
		for g in groups:
			if g["species"] == species and not g.get("leave", false):
				have.append(g)
		if have.size() > int(want[species][0]):
			_send_away(have[-1])
		elif have.size() < int(want[species][0]) and _game_time() >= float(_ready_at.get(species, 0.0)):
			var size := int(want[species][1])
			if living.size() + size > (MAX_LAND if Species.is_predator(species) else MAX_PEACEFUL):
				if Species.is_predator(species):
					_make_room()
				continue
			_spawn_group(species, size, false)
			return

func _make_room() -> void:
	for g in groups:
		if g["species"] in ["zajic", "jelen"] and not g.get("leave", false):
			var first := _first_alive(g)
			if first and first.global_position.distance_to(_player_pos()) > MID * 0.7:
				_send_away(g)
				_ready_at[g["species"]] = _game_time() + 150.0
				return

func _first_alive(g: Dictionary) -> Node3D:
	for m: Node3D in g["members"]:
		if is_instance_valid(m) and not m.is_dead():
			return m
	return null

func _send_away(g: Dictionary) -> void:
	g["leave"] = true
	g["move_in"] = 1.0e9
	var first := _first_alive(g)
	if first == null:
		return
	var best := first.global_position
	var best_score := -INF
	for i in 10:
		var p: Vector3 = Game.world.random_land_point(Vector3.ZERO, 85.0, 128.0)
		var score: float = p.distance_to(_player_pos()) - 0.6 * p.distance_to(first.global_position)
		if score > best_score:
			best_score = score
			best = p
	g["home"] = best

func _despawn() -> void:
	var center := _player_pos()
	for i in range(living.size() - 1, -1, -1):
		var a := living[i] as Animal
		if a.group.get("leave", false) and a.state != "feed" and not a.state in ["charge", "attack", "windup"]:
			var d := a.global_position.distance_to(center)
			if d > 105.0 or d > 70.0 and not _in_view(a.global_position):
				living.remove_at(i)
				_leave_group(a)
				a.queue_free()

func _in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3.UP)

func _leave_group(a: Node3D) -> void:
	var g: Dictionary = a.group
	if g.is_empty():
		return
	(g["members"] as Array).erase(a)
	if (g["members"] as Array).is_empty():
		groups.erase(g)

func _hostile(species: String) -> bool:
	return species in ["vlk", "medved", "lev", "divocak"]

func _spawn_group(species: String, size: int, initial: bool) -> void:
	var at := _spawn_point(species, initial)
	if at == Vector3.INF:
		return
	var g := _new_group(species, at)
	for i in size:
		var p := at
		if i > 0:
			p = Game.world.random_land_point(at, 1.5, 6.0)
			if not _allowed(species, p):
				p = at
		_add(species, p, g)
	g["start"] = size
	if initial:
		return
	if species == "vlk":
		_far_sound("howl", at)
		if may_hint("howl"):
			Game.say("V dálce vyjí vlci. Drž se u ohně.", "warn")
	elif species == "lev":
		_far_sound("roar", at)
		if may_hint("roar"):
			Game.say("Krajem se nese lví řev. Měj po ruce pochodeň.", "warn")

func _far_sound(sound_name: String, at: Vector3) -> void:
	if Game.audio:
		Game.audio.play(sound_name, at + Vector3.UP * 2.0, 2.0)

func _new_group(species: String, at: Vector3) -> Dictionary:
	var g := {"id": _next_group, "species": species, "members": [], "home": at, "move_in": randf_range(20.0, 80.0), "mode": "roam",
		"target": null, "attackers": [], "next_attack": 3.0, "start": 1, "rest": randf_range(3.0, 10.0), "turn": 1.0 if randf() < 0.5 else -1.0}
	_next_group += 1
	groups.append(g)
	return g

func _add(species: String, at: Vector3, g: Dictionary) -> Animal:
	var a := Animal.new()
	a.setup(species, at, self)
	a.group = g
	a.home = g["home"]
	(g["members"] as Array).append(a)
	a.died.connect(_on_died)
	add_child(a)
	living.append(a)
	return a

## Puts one animal exactly at pos; joins a group of the same species closer than 30 m, otherwise starts a new one.
func spawn(species: String, pos: Vector3) -> Node3D:
	if not Species.DATA.has(species):
		return null
	var at: Vector3 = Game.world.ground_point(pos.x, pos.z)
	for g in groups:
		if g["species"] == species and species != "zajic" and not g.get("leave", false):
			var first := _first_alive(g)
			if first and first.global_position.distance_to(at) < 30.0:
				g["start"] = int(g["start"]) + 1
				return _add(species, at, g)
	return _add(species, at, _new_group(species, at))

func _allowed(species: String, p: Vector3) -> bool:
	var w := Game.world
	var from_player := p.distance_to(_player_pos())
	var from_cave := minf(p.distance_to(w.CAVE_ENTRANCE), p.distance_to(w.FIRE_POS))
	if _hostile(species):
		if from_player < HOSTILE_PLAYER or from_cave < HOSTILE_CAVE:
			return false
		for m in people:
			if m.global_position.distance_to(p) < 40.0:
				return false
		return true
	if species == "mamut":
		return from_player > 60.0 and from_cave > 60.0
	return from_player > 26.0 and from_cave > 18.0

func _spawn_point(species: String, initial: bool) -> Vector3:
	var w := Game.world
	var center := _player_pos()
	for i in 40:
		var p: Vector3
		if species == "mamut":
			var m: Vector2 = MEADOWS[0 if initial and i < 20 else randi() % MEADOWS.size()]
			p = w.random_land_point(w.ground_point(m.x, m.y), 0.0, 14.0)
		elif _hostile(species):
			p = w.random_land_point(center, 62.0, 105.0)
		elif species == "jelen":
			p = w.random_land_point(center, 40.0 if initial else 55.0, 75.0 if initial else 105.0)
		else:
			p = w.random_land_point(center, 28.0, 70.0)
		if _allowed(species, p) and (initial or p.distance_to(center) > 95.0 or not _in_view(p)):
			return p
	return Vector3.INF

## Where a group moves next. Wolves are drawn to people at night, deer to water, the rest keeps its distance from the cave.
func pick_pasture(species: String, from: Vector3) -> Vector3:
	var w := Game.world
	if species == "vlk" and wolf_boldness() > 0.6:
		if Game.fire and not Game.fire.is_lit() and randf() < 0.5 + 0.4 * pressure():
			return w.random_land_point(w.CAVE_ENTRANCE + Vector3(0, 0, 7), 0.0, 7.0)
		if randf() < 0.45 + 0.4 * pressure():
			var c: Vector3 = _player_pos() if randf() < 0.5 and not w.is_in_cave(_player_pos()) else w.CAVE_ENTRANCE + Vector3(0, 0, 8)
			return w.random_land_point(c, 16.0, 34.0)
		return w.random_land_point(from, 20.0, 55.0)
	if species == "lev":
		return w.random_land_point(_player_pos(), 30.0, 60.0)
	for i in 12:
		var p: Vector3
		if species == "jelen" and randf() < 0.3:
			p = w.nearest_shore(from + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)))
		elif species == "mamut":
			p = w.random_land_point(from, 10.0, 28.0)
			if p.distance_to(w.CAVE_ENTRANCE) < 60.0 or w.gen.forest(p.x, p.z) > 0.25:
				continue
		else:
			p = w.random_land_point(from, 14.0, 42.0)
		var keep := {"zajic": 14.0, "jelen": 26.0}.get(species, 45.0) as float
		if p.distance_to(w.CAVE_ENTRANCE) > keep:
			return p
	return from

func _on_died(a: Node3D) -> void:
	living.erase(a)
	carcasses.append(a)
	var species: String = a.species
	var g: Dictionary = a.group
	if _first_alive(g) == null:
		_ready_at[species] = _game_time() + float(RETURN_AFTER[species]) * (lerpf(1.0, 3.5, Game.winter()) if species == "jelen" else 1.0)
		groups.erase(g)
	if species == "vlk" and (_first_alive(g) == null or g.get("leave", false)):
		_wolf_rest_until = _game_time() + (200.0 if Game.winter() > 0.5 else 300.0)
	if carcasses.size() > MAX_CARCASSES:
		(carcasses[0] as Animal).vanish()

## A pack that killed a person drags itself away and nobody replaces it for most of a day.
func wolves_sated(g: Dictionary) -> void:
	_send_away(g)
	_wolf_rest_until = _game_time() + 400.0

func forget(a: Node3D) -> void:
	carcasses.erase(a)
	(a.group.get("members", []) as Array).erase(a)

## Wolves are heard long before they are met.
func _distant_howl(seconds: float) -> void:
	if not Game.is_night():
		return
	_howl_in -= seconds
	if _howl_in <= 0.0:
		_howl_in = randf_range(70.0, 160.0)
		var away := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * 120.0
		if Game.audio:
			Game.audio.play("howl", _player_pos() + away + Vector3.UP * 8.0, -4.0)

# --- queries ---

func nearest(pos: Vector3, max_dist: float, filter: Array[String] = []) -> Node3D:
	return _closest(living, pos, max_dist, filter)

func nearest_carcass(pos: Vector3, max_dist: float, filter: Array[String] = []) -> Node3D:
	return _closest(carcasses, pos, max_dist, filter)

func _closest(list: Array[Node3D], pos: Vector3, max_dist: float, filter: Array[String]) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist * max_dist
	for a in list:
		if filter.is_empty() or a.species in filter:
			var d := a.global_position.distance_squared_to(pos)
			if d < best_d:
				best_d = d
				best = a
	return best

func predator_near(pos: Vector3, radius: float) -> bool:
	var r := radius * radius
	for a in living:
		if (a.is_predator() or a.state in ["charge", "attack", "windup"]) and a.global_position.distance_squared_to(pos) < r:
			return true
	return false

## 0..1, how close the player is to being attacked right now.
func danger_level() -> float:
	return _danger

func _measure_danger() -> float:
	var p := _player()
	if p == null:
		return 0.0
	var worst := 0.0
	for a in living:
		if a.target != p:
			continue
		var level: float = {"attack": 1.0, "windup": 1.0, "charge": 0.95, "recover": 0.85, "circle": 0.7, "stalk": 0.4, "warn": 0.45}.get(a.state, 0.0)
		var d: float = a.global_position.distance_to(p.global_position)
		worst = maxf(worst, level * (1.0 - smoothstep(22.0, 50.0, d)))
	return worst

# --- effects ---

func splash(pos: Vector3, size: float) -> void:
	_effects.splash(pos, size)

func blood_burst(pos: Vector3, amount: float) -> void:
	_effects.blood_burst(pos, amount)

func blood_spot(pos: Vector3) -> void:
	_effects.blood_spot(pos)

# --- save ---

func save_data() -> Dictionary:
	var list := []
	for a: Node3D in living + carcasses:
		var d: Dictionary = a.save_data()
		d["group"] = int(a.group.get("id", 0))
		d["leave"] = bool(a.group.get("leave", false))
		list.append(d)
	return {"list": list, "ready_at": _ready_at.duplicate(), "hints": _hints.duplicate(), "lion_day": _lion_day, "lion_rolled": _lion_rolled, "lion_hour": _lion_hour,
		"wolf_rest": _wolf_rest_until}

func load_data(d: Dictionary) -> void:
	for a: Node3D in living + carcasses:
		remove_child(a)
		a.queue_free()
	living.clear()
	carcasses.clear()
	groups.clear()
	_ready_at = (d.get("ready_at", {}) as Dictionary).duplicate()
	_hints = (d.get("hints", {}) as Dictionary).duplicate()
	_lion_day = int(d.get("lion_day", 0))
	_lion_rolled = int(d.get("lion_rolled", 0))
	_lion_hour = float(d.get("lion_hour", 0.0))
	_wolf_rest_until = float(d.get("wolf_rest", 0.0))
	var by_id := {}
	var moved := _relocations(d.get("list", []))
	for e: Dictionary in d.get("list", []):
		var species: String = e.get("species", "")
		if not Species.DATA.has(species):
			continue
		var at := Vector3(e["pos"][0], e["pos"][1], e["pos"][2])
		var dead := bool(e.get("dead", false))
		var id := int(e.get("group", 0))
		if not dead and moved.has(id):
			var den: Vector3 = moved[id]
			if den == Vector3.INF:
				continue
			at = Game.world.random_land_point(den, 0.0, 5.0)
			e["home"] = [den.x, den.y, den.z]
		if not by_id.has(id):
			by_id[id] = _new_group(species, at)
			by_id[id]["leave"] = bool(e.get("leave", false))
			var h: Array = e["home"]
			by_id[id]["home"] = Vector3(h[0], h[1], h[2])
			by_id[id]["start"] = 0
		var a := _add(species, at, by_id[id])
		a.load_data(e)
		if dead:
			living.erase(a)
			carcasses.append(a)
		else:
			by_id[id]["start"] = int(by_id[id]["start"]) + 1
	for i in range(groups.size() - 1, -1, -1):
		if _first_alive(groups[i]) == null:
			groups.remove_at(i)

## Packs saved too close to the player start the loaded game somewhere else, but together: group id -> new place.
func _relocations(list: Array) -> Dictionary:
	var out := {}
	for e: Dictionary in list:
		var species: String = e.get("species", "")
		var id := int(e.get("group", 0))
		if out.has(id) or bool(e.get("dead", false)) or not _hostile(species):
			continue
		if not _allowed(species, Vector3(e["pos"][0], e["pos"][1], e["pos"][2])):
			out[id] = _spawn_point(species, true)
	return out
