extends RefCounted
## Decisions of one animal. The owner (animal.gd, untyped here because of the cyclic reference) moves and strikes.

const Species = preload("res://scripts/animals/species.gd")

const TORCH_RESPECT := 6.5
const WOLF_RING := 5.6
const LONGEST_FLIGHT := 30.0

var a: CharacterBody3D
## Turned off by tests that only want the body to walk.
var think_off := false
var _timer := 0.0
var _calm_until := 0.0
var _time := 0.0
var _zig := 1.0
var _zig_in := 0.0
var _flee_from: Node3D
var _flee_point := Vector3.ZERO
var _flee_dir := Vector3.ZERO
var _flee_for := 0.0
var _flee_stop := 30.0
var _provoked := 0.0
var _charges := 0
var _bluffed := false
var _circle_sign := 1.0
var _circle_for := 0.0
var _unreachable := 0.0
var _chase_time := 0.0
var _warned_at := -100.0
var _meal: Node3D
var _meal_bite := 0.0
var _feed_left := 0.0

func _init(owner: CharacterBody3D) -> void:
	a = owner
	_circle_sign = 1.0 if randf() < 0.5 else -1.0
	_timer = randf() * 4.0

func think(dt: float) -> void:
	if think_off:
		return
	_time += dt
	a.hunger = minf(1.0, a.hunger + dt / 260.0)
	_provoked = maxf(0.0, _provoked - dt)
	if not is_instance_valid(a.target):
		a.target = null
	if a.state in ["windup", "attack", "trapped"]:
		return
	if a.state == "recover":
		if a.state_time < float(a.data.get("recover", 0.8)):
			_recover()
			return
		_after_recover()
	if a.state == "flee":
		_think_flee(dt)
		return
	if a.in_fire_ring():
		_leave_fire()
		return
	match a.species:
		"zajic", "jelen": _think_prey(dt)
		"divocak": _think_boar(dt)
		"vlk": _think_wolf(dt)
		"medved": _think_bear(dt)
		"lev": _think_lion(dt)
		"mamut": _think_mammoth(dt)

# --- senses ---

## 0 when unnoticed, otherwise how clearly (1 = right here).
func notices(p: Node3D) -> float:
	var to: Vector3 = p.global_position - a.global_position
	var d := to.length()
	var pace: float = a.manager.speed_of(p) if p.is_in_group("player") or p.is_in_group("tribe") else 3.0
	var hearing: float = float(a.data["hearing"]) * (0.28 + 0.27 * clampf(pace / 3.0, 0.0, 1.0) + 0.75 * smoothstep(3.6, 5.5, pace))
	var still := 0.85 if a.is_predator() else 0.62
	var sight: float = float(a.data["sight"]) * lerpf(still, 1.0, clampf(pace / 3.0, 0.0, 1.0))
	if not a.is_predator():
		sight *= lerpf(0.55, 1.0, Game.daylight())
	to.y = 0.0
	if to.normalized().dot(a.forward()) < -float(a.data["fov"]):
		sight = 0.0
	if a.state == "graze":
		sight *= 0.7
	if d > 4.0 and Game.world.is_in_cave(p.global_position) and not Game.world.is_in_cave(a.global_position):
		var lit: bool = Game.fire != null and Game.fire.is_lit()
		if lit or a.global_position.z < Game.world.CAVE_ENTRANCE.z:
			sight = 0.0
		if lit:
			hearing *= 0.6
	var r := maxf(maxf(sight, hearing), 5.0)
	return 0.0 if d >= r else 1.0 - d / r

func _nearest_person(limit: float) -> Node3D:
	var best: Node3D = null
	var best_d := limit
	for p: Node3D in a.manager.people:
		var d: float = a.global_position.distance_to(p.global_position)
		if d < best_d and notices(p) > 0.0:
			best_d = d
			best = p
	return best

func _nearest_threat() -> Node3D:
	var best := _nearest_person(100.0)
	var best_d: float = a.global_position.distance_to(best.global_position) if best else 100.0
	for o: Node3D in a.manager.living:
		if o.is_predator() and o.state != "feed":
			var d: float = a.global_position.distance_to(o.global_position)
			if d < best_d and d < float(a.data["sight"]) * 0.6 and notices(o) > 0.0:
				best_d = d
				best = o
	return best

func _dist(n: Node3D) -> float:
	return a.flat_distance(n.global_position)

func _alive(n: Variant) -> bool:
	return is_instance_valid(n) and n is Node3D and not n.is_dead()

func _has_torch(p: Node3D) -> bool:
	return p.has_method("is_torch_lit") and p.is_torch_lit()

func _torch_near(pos: Vector3) -> bool:
	for p: Node3D in a.manager.people:
		if _has_torch(p) and p.global_position.distance_squared_to(pos) < 20.0:
			return true
	return false

## Behind a burning hearth, in deep water, down in a pit or up on something nobody can climb.
func _out_of_reach(p: Node3D) -> bool:
	var at := p.global_position
	var f: Vector3 = Game.world.FIRE_POS
	if a.is_predator() and Game.fire and Game.fire.is_lit() and Vector2(at.x - f.x, at.z - f.z).length() < a.FIRE_RING + 0.6:
		return true
	if a.species != "mamut" and Game.world.pits.holding(at):
		return true
	return Game.world.water_depth(at.x, at.z) > 0.85 or at.y - Game.world.height_at(at.x, at.z) > 1.9

func _face(p: Vector3) -> void:
	var d: Vector3 = p - a.global_position
	d.y = 0.0
	a.halt()
	a.face_dir = d.normalized()

# --- shared behaviour ---

func on_escape() -> void:
	var foe := _nearest_person(40.0)
	_provoked = 0.0
	if foe and a.species == "mamut":
		_enrage(foe, 25.0)
	elif foe and a.is_predator():
		_provoked = 10.0
		_start_charge(foe)
	else:
		a.go_to(Game.world.random_land_point(a.global_position, 8.0, 20.0), float(a.data["walk"]) * 2.0)
		_calm_until = _time + 10.0

func on_blocked() -> void:
	if a.state == "flee":
		_flee_dir = Vector3.ZERO
		a.cornered += 1.0
	else:
		a.halt()
		_timer = minf(_timer, 0.4)

func on_strike(hit: bool) -> void:
	if hit:
		_unreachable = 0.0
	if a.species == "vlk":
		a.group["bites"] = int(a.group.get("bites", 0)) + int(hit)

func on_attack_done() -> void:
	_charges += 1
	if a.species == "vlk" and a in a.group.get("attackers", []):
		a.group["attackers"].erase(a)
		var wait := lerpf(3.0, 1.7, a.manager.pressure()) * (2.6 if _alive(a.target) and _has_torch(a.target) else 1.0)
		a.group["next_attack"] = wait * randf_range(0.8, 1.25)

func _recover() -> void:
	if a.species in ["vlk", "lev"] and _alive(a.target):
		var away: Vector3 = a.global_position - a.target.global_position
		away.y = 0.0
		away = away.normalized().rotated(Vector3.UP, 0.7 * _circle_sign)
		if a.open_distance(away, 2.6) > 1.0:
			a.head(away, 4.5)
			return
	a.halt()

func _after_recover() -> void:
	a.set_state("calm")
	match a.species:
		"vlk": a.set_state("circle")
		"divocak", "mamut", "medved":
			if _alive(a.target):
				a.set_state("charge")
		"lev":
			_circle_for = randf_range(2.6, 4.6)
			a.set_state("circle")

func on_death(culprit: Node3D) -> void:
	for m: Node3D in a.group.get("members", []):
		if m == a or not is_instance_valid(m) or m.is_dead():
			continue
		m.brain.on_mate_lost(a, culprit)

func on_mate_lost(mate: Node3D, culprit: Node3D) -> void:
	match a.species:
		"jelen", "zajic":
			flee(culprit if culprit else mate)
		"mamut":
			if _alive(culprit):
				_enrage(culprit, 60.0)
		"divocak":
			if _alive(culprit) and randf() < 0.5:
				provoke(culprit)
			else:
				flee(culprit if culprit else mate)
		"vlk":
			_pack_morale(culprit)

func on_hurt(culprit: Node3D, amount: float) -> void:
	if culprit == null:
		culprit = _nearest_person(40.0)
	if culprit == null or culprit == a:
		return
	match a.species:
		"zajic", "jelen":
			flee(culprit)
			_alarm(culprit)
		"divocak":
			if a.hp < a.max_hp * 0.28:
				flee(culprit)
			else:
				provoke(culprit)
		"vlk":
			if _out_of_reach(culprit) or a.hp < a.max_hp * 0.34 or a.group.get("leave", false):
				flee(culprit, 24.0)
				_pack_morale(culprit)
			elif a.group.get("mode") != "hunt":
				_start_hunt(culprit)
			elif culprit != a.group.get("target") and randf() < 0.35:
				a.group["target"] = culprit
		"medved":
			if a.hp < a.max_hp * 0.2 or _out_of_reach(culprit) and amount > 5.0:
				flee(culprit)
			elif not a.state in ["attack", "windup"]:
				_provoked = 20.0
				_start_charge(culprit)
		"lev":
			if a.hp < a.max_hp * 0.36 or _out_of_reach(culprit):
				flee(culprit)
				a.group["leave"] = true
			elif not a.state in ["attack", "windup"]:
				_provoked = 15.0
				a.target = culprit
				if a.state in ["calm", "graze", "stalk", "feed", "alert", "warn"]:
					_start_charge(culprit)
		"mamut":
			_enrage(culprit, 45.0)
			for m: Node3D in a.group.get("members", []):
				if m != a and _alive(m):
					m.brain._enrage(culprit, 45.0)

func _alarm(threat: Node3D) -> void:
	for m: Node3D in a.group.get("members", []):
		if m != a and _alive(m) and m.state != "flee" and m.global_position.distance_to(a.global_position) < 30.0:
			m.brain.flee(threat)

func flee(threat: Node3D, stop_at := 0.0) -> void:
	if a.is_dead() or threat == a:
		return
	_flee_from = threat
	_flee_point = threat.global_position
	_flee_dir = Vector3.ZERO
	_flee_for = 0.0
	_flee_stop = stop_at if stop_at > 0.0 else {"zajic": 30.0, "jelen": 48.0, "divocak": 36.0}.get(a.species, 60.0) as float
	a.cornered = 0.0
	a.target = null
	if a.state != "flee":
		a.model.stop_action()
	a.set_state("flee")
	_steer_flee()

func _think_flee(dt: float) -> void:
	_flee_for += dt
	if is_instance_valid(_flee_from):
		_flee_point = _flee_from.global_position
	var d: float = a.flat_distance(_flee_point)
	if d > _flee_stop and _flee_for > 2.0 or _flee_for > 16.0 and d > 9.0 or _flee_for > LONGEST_FLIGHT:
		a.set_state("calm")
		a.halt()
		_timer = randf_range(1.0, 3.0)
		_calm_until = _time + 2.0
		if not a.group.is_empty() and a.group.get("mode", "") != "hunt" and a.global_position.distance_to(a.home) > 30.0:
			a.group["home"] = a.global_position
			a.home = a.global_position
		return
	_zig_in -= dt
	_steer_flee()

func _steer_flee() -> void:
	var run: float = a.data["run"]
	var tired := smoothstep(6.0, 11.0, _flee_for)
	var pace := run * lerpf(1.0, 0.66, tired)
	if a.cornered > 2.0:
		a.cornered = 0.0
		var away: Vector3 = (a.global_position - _flee_point).normalized()
		a.go_to(Game.world.random_land_point(a.global_position + away * 14.0, 0.0, 12.0), pace)
		_flee_dir = Vector3.ONE
		_zig_in = 1.6
		return
	if _flee_dir == Vector3.ONE and _zig_in > 0.0 and a.moving:
		return
	var dir := _best_escape()
	if a.species == "zajic":
		if _zig_in <= 0.0:
			_zig = -_zig
			_zig_in = randf_range(0.32, 0.7)
		var side := dir.rotated(Vector3.UP, _zig * randf_range(0.55, 0.95))
		if a.open_distance(side, 2.7) > 2.0:
			dir = side
	_flee_dir = dir
	a.head(dir, pace)

func _best_escape() -> Vector3:
	var away: Vector3 = a.global_position - _flee_point
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else a.forward()
	var fwd: Vector3 = a.forward()
	var best := away
	var best_score := -INF
	for i in 14:
		var dir := away.rotated(Vector3.UP, TAU * i / 14.0)
		var free: float = a.open_distance(dir, 10.4) / 10.4
		var score: float = dir.dot(away) + free * 1.7 + dir.dot(fwd) * 0.45
		if free < 0.2:
			score -= 2.0
		for p: Node3D in a.manager.people:
			var to: Vector3 = p.global_position - a.global_position
			to.y = 0.0
			if to.length() < 16.0:
				score -= maxf(0.0, dir.dot(to.normalized())) * (1.0 - to.length() / 16.0) * 1.5
		if score > best_score:
			best_score = score
			best = dir
	return best

func _leave_fire() -> void:
	a.target = null
	a.set_state("calm")
	var out: Vector3 = Game.world.CAVE_ENTRANCE + Vector3(randf_range(-6, 6), 0, 14)
	if not a.moving or a.goal.z < -32.0:
		a.go_to(Game.world.random_land_point(out, 0.0, 6.0), float(a.data["run"]) * 0.8)

## Grazing, resting and strolling around home, together with the rest of the herd.
func _wander(dt: float, walk_radius: float, graze_chance: float) -> void:
	if not a.group.is_empty():
		_tend_group(dt)
		a.home = a.group["home"]
	_timer -= dt
	if a.moving:
		if a.state != "calm":
			a.set_state("calm")
		if _timer < -25.0:
			a.halt()
		return
	if a.state == "graze":
		a.model.play("eat")
	if _timer > 0.0:
		return
	var far: bool = a.flat_distance(a.home) > walk_radius
	if far or randf() < 0.45:
		a.set_state("calm")
		var hurry: bool = a.flat_distance(a.home) > walk_radius * 2.0
		a.go_to(Game.world.random_land_point(a.home, 1.5, walk_radius * 0.8), float(a.data["walk"]) * (2.0 if hurry else 1.0))
		_timer = 1.0
	elif randf() < graze_chance:
		a.set_state("graze")
		_timer = randf_range(5.0, 12.0)
	else:
		a.set_state("calm")
		_timer = randf_range(2.0, 6.0)

func _leads() -> bool:
	for m: Node3D in a.group.get("members", []):
		if _alive(m):
			return m == a
	return true

func _tend_group(dt: float) -> void:
	if not _leads():
		return
	a.group["move_in"] = float(a.group.get("move_in", 60.0)) - dt
	if float(a.group["move_in"]) <= 0.0:
		a.group["move_in"] = randf_range(50.0, 110.0) * (0.4 if a.is_predator() else 1.0)
		a.group["home"] = a.manager.pick_pasture(a.species, a.group["home"])

# --- prey ---

func _think_prey(dt: float) -> void:
	var hare: bool = a.species == "zajic"
	var threat := _nearest_threat()
	if threat:
		var d := _dist(threat)
		var pace: float = a.manager.speed_of(threat)
		var bolt := (5.5 if hare else 11.0) + (6.0 if hare else 9.0) * smoothstep(2.6, 5.5, pace)
		if threat.is_in_group("animals"):
			bolt = 9.0 if hare else 15.0
		if d < bolt:
			flee(threat)
			if not hare:
				_alarm(threat)
			return
		if a.state != "alert" and _time > _calm_until:
			a.set_state("alert")
			_face(threat.global_position)
			a.model.play("alert")
			return
		if a.state == "alert":
			_face(threat.global_position)
			if a.state_time > 2.2 and a.model.action == "":
				a.model.play("alert")
			if a.state_time > 5.5:
				_calm_until = _time + 6.0
				var away: Vector3 = (a.global_position - threat.global_position).normalized()
				a.home = a.global_position + away * 14.0
				if not a.group.is_empty():
					a.group["home"] = Game.world.random_land_point(a.home, 0.0, 6.0)
				a.set_state("calm")
				a.go_to(Game.world.random_land_point(a.home, 0.0, 5.0), float(a.data["walk"]) * 1.8)
				_timer = 1.0
			return
	elif a.state == "alert":
		a.set_state("calm")
		_timer = 0.5
	_wander(dt, 6.0 if hare else 11.0, 0.8)

# --- boar ---

func provoke(culprit: Node3D) -> void:
	_provoked = 14.0
	_charges = 0
	_start_charge(culprit)

func _start_charge(victim: Node3D) -> void:
	a.target = victim
	_chase_time = 0.0
	_unreachable = 0.0
	a.model.stop_action()
	a.set_state("charge")

func _warn(p: Node3D, text: String) -> void:
	a.set_state("warn")
	a.target = p
	_face(p.global_position)
	a.model.play("alert")
	a.sound("trumpet" if a.species == "mamut" else "growl", 1.0)
	if p.is_in_group("player") and a.manager.may_hint(a.species):
		Game.say(text, "warn")

func _think_boar(dt: float) -> void:
	match a.state:
		"charge":
			var victim: Node3D = a.target
			_run_down(dt, 2.6, 26.0, 7.0)
			if a.state != "charge" and _charges >= 3 and _provoked < 6.0 and _alive(victim):
				flee(victim)
			return
		"warn":
			if not _alive(a.target) or _dist(a.target) > 11.0:
				a.set_state("calm")
				_calm_until = _time + 3.0
				return
			_face(a.target.global_position)
			if a.state_time > 1.5:
				if _dist(a.target) < 7.0:
					_provoked = 8.0
					_charges = 1
					_start_charge(a.target)
				elif a.state_time > 3.5:
					a.set_state("calm")
					_calm_until = _time + 4.0
					a.go_to(Game.world.random_land_point(a.global_position + (a.global_position - a.target.global_position).normalized() * 12.0, 0.0, 5.0), 2.4)
			return
	var p := _nearest_threat()
	if p and _dist(p) < 8.0 and _time > _calm_until:
		_warn(p, "Divočák tě varuje. Ustup, nebo uskoč stranou, až vyrazí.")
		return
	_wander(dt, 9.0, 0.7)

## Shared by everything that charges: runs at the target with a wide turning circle, so a late side step makes it miss.
func _run_down(dt: float, launch: float, give_up_distance: float, give_up_time: float) -> void:
	var t: Node3D = a.target
	_chase_time += dt
	if not _alive(t):
		a.target = null
		a.set_state("calm")
		a.hunger = 0.0
		_calm_until = _time + 8.0
		return
	var d := _dist(t)
	_unreachable = _unreachable + dt if _out_of_reach(t) else maxf(0.0, _unreachable - dt)
	if d > give_up_distance or _chase_time > give_up_time or _unreachable > 2.5:
		if _provoked < 1.0 or _unreachable > 2.5 or d > give_up_distance * 1.6:
			_chase_time = 0.0
			a.target = null
			a.set_state("calm")
			a.halt()
			_calm_until = _time + 10.0
			return
	var to: Vector3 = t.global_position - a.global_position
	to.y = 0.0
	var aligned: float = to.normalized().dot(a.forward())
	if d < launch and aligned > 0.8:
		a.begin_attack(t)
		return
	var lead: Vector3 = t.global_position + a.manager.velocity_of(t) * clampf(d / 12.0, 0.0, 0.5)
	if d < launch * 1.6 and aligned < 0.35:
		var on: Vector3 = a.forward().rotated(Vector3.UP, signf(a.forward().cross(to).y) * 0.5)
		if a.open_distance(on, 2.6) > 1.0:
			a.head(on, float(a.data["run"]) * 0.7)
			return
	if d < 9.0 and a.is_clear(a.global_position, lead):
		a.head((lead - a.global_position).slide(Vector3.UP).normalized(), a.data["run"])
	else:
		a.go_to(lead, a.data["run"])

# --- wolves ---

func _start_hunt(victim: Node3D) -> void:
	var g: Dictionary = a.group
	g["mode"] = "hunt"
	g["target"] = victim
	g["attackers"] = []
	g["next_attack"] = 2.8
	g["mode_time"] = 0.0
	g["safe_time"] = 0.0
	g["met"] = false
	g["bites"] = 0

func _stop_hunt(rest: float, sated := false) -> void:
	var g: Dictionary = a.group
	g["mode"] = "roam"
	g["target"] = null
	g["attackers"] = []
	g["rest"] = rest
	for m: Node3D in g["members"]:
		if _alive(m):
			if sated:
				m.hunger = 0.0
			m.target = null
			if m.state in ["circle", "stalk", "charge"]:
				m.set_state("calm")
				m.halt()

func _pack_morale(culprit: Node3D) -> void:
	var g: Dictionary = a.group
	var alive := 0
	for m: Node3D in g.get("members", []):
		if _alive(m):
			alive += 1
	var start := int(g.get("start", 1))
	if alive > 0 and alive * (3 if Game.winter() > 0.5 else 2) <= start or alive == 1 and start > 1:
		_stop_hunt(80.0)
		g["leave"] = true
		for m: Node3D in g["members"]:
			if _alive(m) and culprit and is_instance_valid(culprit):
				m.brain.flee(culprit, 55.0)

func _pack_brain(dt: float) -> void:
	var g: Dictionary = a.group
	g["rest"] = maxf(0.0, float(g.get("rest", 0.0)) - dt)
	if g.get("mode", "roam") == "roam":
		if g.get("leave", false) or float(g["rest"]) > 0.0:
			return
		var scout: Node3D = (g["members"] as Array).pick_random()
		var victim: Node3D = scout.brain._find_victim(a.manager.wolf_boldness()) if _alive(scout) else null
		if victim:
			_start_hunt(victim)
		return
	if g.get("leave", false):
		if not (g["members"] as Array).any(func(m: Node3D) -> bool: return _alive(m) and m.state in ["windup", "attack"]):
			_stop_hunt(80.0)
		return
	g["mode_time"] = float(g["mode_time"]) + dt
	g["next_attack"] = float(g["next_attack"]) - dt * float(g["met"])
	var t: Variant = g["target"]
	if not _alive(t):
		_stop_hunt(50.0, true)
		if is_instance_valid(t) and t is Node3D and t.is_in_group("animals"):
			for m: Node3D in g["members"]:
				if _alive(m):
					m.brain.feed_on(t)
		else:
			a.manager.wolves_sated(g)
		return
	var prey: bool = t.is_in_group("animals")
	if _out_of_reach(t):
		g["safe_time"] = float(g["safe_time"]) + dt
		(g["attackers"] as Array).clear()
		g["next_attack"] = maxf(float(g["next_attack"]), 1.2)
		var other := _find_victim(1.0, true)
		if other and other != t:
			g["target"] = other
			g["safe_time"] = 0.0
			return
	else:
		g["safe_time"] = maxf(0.0, float(g["safe_time"]) - dt * 2.0)
	var d := _dist(t)
	if float(g["safe_time"]) > 22.0 or float(g["mode_time"]) > (40.0 if prey else 120.0) or d > 65.0:
		_stop_hunt(40.0)
		g["home"] = a.manager.pick_pasture("vlk", a.global_position)
		return
	if prey:
		return
	if d < 11.0 and not g["met"]:
		g["met"] = true
		a.sound("howl", 0.0)
		if t.is_in_group("player") and a.manager.may_hint("vlk"):
			Game.say("Vlci tě obkličují. Drž se čelem k nim, nebo utíkej k ohni.", "danger")
	var attackers: Array = g["attackers"]
	for i in range(attackers.size() - 1, -1, -1):
		if not _alive(attackers[i]) or attackers[i].state == "flee":
			attackers.remove_at(i)
	if g["met"] and attackers.size() < _attackers_at_once() and float(g["next_attack"]) <= 0.0:
		var bold := _boldest(t)
		if bold:
			attackers.append(bold)

## From the fifth day a pack of three or more comes from two sides.
func _attackers_at_once() -> int:
	return 2 if Game.day >= 5 and (a.group["members"] as Array).filter(_alive).size() >= 3 else 1

## Prefers the wolf standing behind the victim's back.
func _boldest(t: Node3D) -> Node3D:
	var best: Node3D = null
	var best_score := -INF
	var back := t.global_basis.z
	for m: Node3D in a.group["members"]:
		if not _alive(m) or not m.state in ["circle", "calm"] or m in a.group["attackers"]:
			continue
		var to: Vector3 = m.global_position - t.global_position
		to.y = 0.0
		if to.length() > 12.0:
			continue
		var score: float = to.normalized().dot(back) + randf() * 0.9 - to.length() * 0.08 + m.hp / m.max_hp * 0.4
		if score > best_score:
			best_score = score
			best = m
	return best

func _find_victim(boldness: float, only_people := false) -> Node3D:
	var best: Node3D = null
	var best_score := 0.0
	if boldness > 0.0:
		for p: Node3D in a.manager.people:
			var n := notices(p) * boldness
			if n <= 0.0 or _out_of_reach(p):
				continue
			var score: float = n * (1.0 if p.is_in_group("player") else 0.8) * (0.4 if _has_torch(p) else 1.0) * ([1.4, 1.4, 0.85, 0.55, 0.4][mini(a.manager.crowd_at(p.global_position, 9.0), 4)])
			if score > best_score and score > 0.12:
				best_score = score
				best = p
	if best == null and not only_people and a.hunger > 0.6:
		for o: Node3D in a.manager.living:
			if o.species in ["jelen", "zajic"]:
				var n := notices(o)
				if n > best_score:
					best_score = n
					best = o
	return best

func _think_wolf(dt: float) -> void:
	var g: Dictionary = a.group
	if _leads():
		_pack_brain(dt)
	a.may_enter_cave = Game.fire == null or not Game.fire.is_lit()
	if g.get("mode") != "hunt":
		if a.state == "feed":
			_think_feed(dt)
			return
		if a.state in ["circle", "charge", "stalk"]:
			a.set_state("calm")
			a.halt()
		if _leads() and not g.get("leave", false) and Game.is_night() and randf() < dt / 45.0:
			a.sound("howl", 0.0)
			a.model.play("alert")
		_wander(dt, 10.0, 0.0)
		return
	if not _alive(g["target"]):
		return
	var t: Node3D = g["target"]
	a.target = t
	if t.is_in_group("animals"):
		if a.state != "charge":
			_start_charge(t)
		_run_down(dt, 2.3, 60.0, 30.0)
		return
	if a in g["attackers"] and not _out_of_reach(t):
		_press_attack(t)
		return
	_circle_prey(t)

func _press_attack(t: Node3D) -> void:
	if a.state != "charge":
		a.set_state("charge")
	if _has_torch(t) and _dist(t) < 4.5 and a.state_time > 0.4 and randf() < 0.05:
		on_attack_done()
		a.set_state("circle")
		return
	if a.state_time > 6.0:
		on_attack_done()
		a.set_state("circle")
		return
	var d := _dist(t)
	if d < 3.4:
		a.begin_attack(t)
	elif a.is_clear(a.global_position, t.global_position):
		a.head((t.global_position - a.global_position).slide(Vector3.UP).normalized(), a.data["run"])
	else:
		a.go_to(t.global_position, a.data["run"])

func _circle_prey(t: Node3D) -> void:
	if a.state != "circle":
		a.set_state("circle")
	var members: Array = a.group["members"]
	var alive := 0
	var slot := 0
	for m: Node3D in members:
		if m == a:
			slot = alive
		if _alive(m):
			alive += 1
	var center := t.global_position
	var ring := WOLF_RING + 0.9 * sin(_time * 0.6 + slot * 2.0)
	if _has_torch(t):
		ring += 3.0
	if _out_of_reach(t):
		ring = 9.0
		if Game.world.is_in_cave(center) or center.z < -38.0:
			center = Game.world.CAVE_ENTRANCE + Vector3(0, 0, 9)
	var d: float = a.flat_distance(center)
	if d > ring + 7.0:
		a.go_to(center, 7.4 if d > ring + 12.0 or a.manager.speed_of(t) > 3.5 else 4.4)
		return
	var turning := float(a.group.get("turn", 1.0))
	var angle: float = a.manager.clock * 0.42 * turning + TAU * slot / maxf(alive, 1)
	var pace := 2.3
	for i in 5:
		var at := center + Vector3(cos(angle), 0, sin(angle)) * ring
		at.y = Game.world.height_at(at.x, at.z)
		if a.can_stand(at):
			var gap: float = a.flat_distance(at)
			if gap < 0.7 and a.manager.speed_of(t) < 1.0:
				_face(center)
				return
			pace = clampf(1.4 + gap * 0.9, 1.4, 6.5)
			if _through(t, at):
				var tangent: Vector3 = (a.global_position - center).slide(Vector3.UP).normalized().rotated(Vector3.UP, PI * 0.5 * _circle_sign)
				if a.open_distance(tangent, 2.6) > 1.0:
					a.head(tangent, pace)
					return
			a.go_to(at, pace)
			return
		ring = maxf(3.6, ring - 0.8)
		angle += 0.35
	_face(center)

## True when the straight way to a point leads right past the victim.
func _through(t: Node3D, at: Vector3) -> bool:
	var p: Vector3 = a.global_position
	return Geometry3D.get_closest_point_to_segment(t.global_position, p, Vector3(at.x, t.global_position.y, at.z)).distance_to(t.global_position) < 3.2

func feed_on(carcass: Node3D) -> void:
	_meal = carcass
	_feed_left = randf_range(16.0, 26.0)
	_meal_bite = 5.0
	a.target = null
	a.hunger = 0.0
	a.set_state("feed")

func _think_feed(dt: float) -> void:
	if not is_instance_valid(_meal) or not _meal.is_carcass() or _feed_left <= 0.0:
		a.set_state("calm")
		a.model.stop_action()
		return
	var angle: float = float(a.get_instance_id() % 628) * 0.01
	var gap: float = float(_meal.data["body"][0]) + float(a.data["body"][1]) + 0.1
	var at := _meal.global_position + Vector3(cos(angle), 0, sin(angle)) * gap
	if a.flat_distance(at) > 0.8:
		if not a.moving:
			a.go_to(at, 2.4)
			if a.state_time > 14.0:
				_feed_left = 0.0
		return
	_feed_left -= dt
	_face(_meal.global_position)
	a.model.play("eat")
	_meal_bite -= dt
	if _meal_bite <= 0.0:
		_meal_bite = 6.0
		if not _meal.bite_off():
			_feed_left = minf(_feed_left, 3.0)

# --- bear ---

func _think_bear(dt: float) -> void:
	if a.state == "charge":
		var t: Node3D = a.target
		if _alive(t):
			if _has_torch(t) and _dist(t) < TORCH_RESPECT:
				_balk(t)
				return
			if not _bluffed and _provoked <= 0.0 and _dist(t) < 6.0 and Game.day < 7:
				_bluffed = true
				a.set_state("warn")
				a.halt()
				a.model.play("alert")
				a.sound("roar")
				return
		_run_down(dt, 2.9, 27.0, 10.0)
		return
	if a.state == "feed":
		_think_feed(dt)
		if a.state == "feed" and not _nearest_person(9.0):
			return
	var p := _nearest_person(20.0)
	if a.state == "warn":
		if not _alive(a.target) or _dist(a.target) > 21.0:
			a.set_state("calm")
			_bluffed = false
			_calm_until = _time + 5.0
			return
		_face(a.target.global_position)
		var d := _dist(a.target)
		if a.model.action == "":
			a.model.play("alert")
			a.sound("growl", 2.0)
		if _has_torch(a.target) or _out_of_reach(a.target):
			if a.state_time > 5.0:
				_retreat(a.target)
			return
		var too_close: bool = a.state_time > 1.8 and d < 7.5 or a.state_time > 4.5 and d < 14.0
		if too_close and (_provoked > 0.0 or not _backs_off(a.target)):
			a.sound("roar", 2.0)
			_start_charge(a.target)
		elif a.state_time > 8.0:
			_retreat(a.target)
		return
	if p and _time > _calm_until and not _out_of_reach(p):
		_warn(p, "Medvěd tě varuje. Pomalu ustup a nepřibližuj se k němu.")
		return
	if a.hunger > 0.85:
		var prey: Node3D = a.manager.nearest(a.global_position, 14.0, ["jelen", "zajic"] as Array[String])
		if prey and a.state == "calm" and a.target == null and randf() < 0.02:
			_provoked = 1.0
			_start_charge(prey)
			return
	_wander(dt, 14.0, 0.45)

## Walking away calms a bear; sprinting (above 5 m/s) triggers the chase.
func _backs_off(p: Node3D) -> bool:
	var v: Vector3 = a.manager.velocity_of(p).slide(Vector3.UP)
	var away: Vector3 = (p.global_position - a.global_position).slide(Vector3.UP).normalized()
	return v.dot(away) > 0.5 and v.length() < 5.0

## Stops short of a burning torch and thinks it over.
func _balk(t: Node3D) -> void:
	a.set_state("warn")
	a.target = t
	_face(t.global_position)
	a.model.play("alert")
	a.sound("growl", 2.0)

func _retreat(from: Node3D) -> void:
	var away: Vector3 = (a.global_position - from.global_position).slide(Vector3.UP).normalized()
	a.home = Game.world.random_land_point(a.global_position + away * 26.0, 0.0, 10.0)
	if not a.group.is_empty():
		a.group["home"] = a.home
	a.set_state("calm")
	a.target = null
	_bluffed = false
	_calm_until = _time + 14.0
	a.go_to(a.home, float(a.data["walk"]) * 2.0)
	_timer = 2.0

# --- lion ---

func _think_lion(dt: float) -> void:
	var t: Node3D = a.target
	match a.state:
		"stalk":
			_stalk(dt)
			return
		"charge":
			if _alive(t):
				if _has_torch(t) and _dist(t) < TORCH_RESPECT and _provoked <= 0.0:
					_circle_for = randf_range(5.0, 8.0)
					a.set_state("circle")
					a.sound("growl", 2.0)
					if randf() < 0.45:
						_retreat(t)
					return
			_run_down(dt, 4.6, 45.0, 14.0)
			if a.state == "calm" and is_instance_valid(t) and t.is_dead() and t.is_in_group("animals"):
				feed_on(t)
			return
		"circle":
			_circle_for -= dt
			if not _alive(t) or _dist(t) > 40.0:
				a.set_state("calm")
				a.target = null
				if is_instance_valid(t) and t is Node3D and t.is_dead():
					a.hunger = 0.0
					if t.is_in_group("animals"):
						feed_on(t)
				return
			if _out_of_reach(t):
				_unreachable += dt
				if _unreachable > 9.0:
					_unreachable = 0.0
					_retreat(t)
					return
			elif _circle_for <= 0.0:
				a.sound("roar", 0.0)
				_start_charge(t)
				return
			_prowl(t, 9.0)
			return
		"feed":
			_think_feed(dt)
			var near := _nearest_person(9.0)
			if near and a.state == "feed":
				_start_charge(near)
				a.sound("roar", 2.0)
			return
	if a.group.get("leave", false) or a.hunger < 0.45 or _time < _calm_until:
		var near := _nearest_person(9.0)
		if near and not _out_of_reach(near) and not _has_torch(near) and a.state == "calm" and not a.group.get("leave", false):
			_warn(near, "Lev je nasycený, ale tebe si všiml. Zmiz mu z očí.")
		elif a.state == "warn":
			_face(near.global_position if near else a.global_position + a.forward())
			if near == null:
				a.set_state("calm")
			elif a.state_time > 3.0:
				_start_charge(near)
			return
		_wander(dt, 14.0, 0.0)
		return
	var victim := _find_victim(1.0)
	if victim:
		a.target = victim
		_unreachable = 0.0
		_chase_time = 0.0
		a.set_state("stalk")
		return
	_wander(dt, 16.0, 0.0)

func _stalk(dt: float) -> void:
	var t: Node3D = a.target
	_chase_time += dt
	if not _alive(t) or _out_of_reach(t) and a.state_time > 12.0 or _dist(t) > 65.0:
		a.target = null
		a.set_state("calm")
		_calm_until = _time + 12.0
		if not a.group.is_empty():
			a.group["home"] = a.manager.pick_pasture("lev", a.global_position)
		return
	var d := _dist(t)
	var to_me: Vector3 = (a.global_position - t.global_position).slide(Vector3.UP).normalized()
	var watched: bool = t.is_in_group("player") and (-t.global_basis.z).dot(to_me) > 0.75
	if d < 15.0 or a.state_time > 40.0 and d < 24.0:
		if _out_of_reach(t):
			_prowl(t, 13.0)
			return
		_face(t.global_position)
		a.sound("roar", 4.0)
		a.model.play("alert")
		if t.is_in_group("player") and a.manager.may_hint("lev"):
			Game.say("Lev! Uskoč stranou, když skočí. Bojí se pochodně a ohně.", "danger")
		a.set_state("circle")
		_circle_for = 1.0
		_prowl_hold = 1.0
		return
	if watched and d < 28.0 and fmod(a.state_time, 5.0) < 2.2:
		_face(t.global_position)
		return
	a.go_to(t.global_position, float(a.data["walk"]) * (1.0 if d < 26.0 else 2.2))

var _prowl_hold := 0.0

func _prowl(t: Node3D, ring: float) -> void:
	if _prowl_hold > 0.0:
		_prowl_hold -= 0.14
		_face(t.global_position)
		return
	var off: Vector3 = (a.global_position - t.global_position).slide(Vector3.UP)
	var out := off.normalized()
	var dir := out.rotated(Vector3.UP, PI * 0.5 * _circle_sign) + out * clampf((ring - off.length()) * 0.25, -0.9, 0.9)
	dir = dir.normalized()
	if a.open_distance(dir, 2.6) < 1.2:
		_circle_sign = -_circle_sign
		dir = dir.bounce(out) if absf(dir.dot(out)) < 0.9 else -dir
		if a.open_distance(dir, 2.6) < 1.2:
			_face(t.global_position)
			return
	a.head(dir, 3.2)

# --- mammoth ---

func _enrage(culprit: Node3D, seconds: float) -> void:
	if not _alive(culprit):
		return
	if _provoked <= 0.0:
		a.sound("trumpet", 4.0)
		a.model.play("alert")
	_provoked = seconds
	if a.state in ["attack", "windup", "recover"]:
		a.target = culprit
		return
	_start_charge(culprit)

func _think_mammoth(dt: float) -> void:
	if a.state == "charge":
		_run_down(dt, 5.2, 50.0, 20.0)
		return
	if a.state == "warn":
		if not _alive(a.target) or a.state_time > 3.2:
			a.set_state("calm")
			_calm_until = _time + 7.0
			if _alive(a.target) and _dist(a.target) < 12.0:
				var away: Vector3 = (a.global_position - a.target.global_position).slide(Vector3.UP).normalized()
				a.go_to(Game.world.random_land_point(a.global_position + away * 14.0, 0.0, 5.0), 1.9)
				_timer = 2.0
			a.target = null
		else:
			_face(a.target.global_position)
		return
	var p := _nearest_person(9.0)
	if p and _time > _calm_until:
		_warn(p, "Mamut troubí. Dokud ho nezraníš, nechá tě být.")
		return
	_wander(dt, 13.0, 0.75)
