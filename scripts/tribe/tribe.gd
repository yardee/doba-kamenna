extends Node3D
## The four people of the cave: shared knowledge, seats by the fire, spoken warnings and saving.
const Tribesman = preload("res://scripts/tribe/tribesman.gd")
const Items = preload("res://scripts/core/items.gd")

const PEOPLE := [
	{"name": "Bor", "job": "drevo", "female": false, "beard": true, "height": 1.8, "skin": Color("a9784f"), "hair": Color("241911"), "fur": Color("6b4a2e")},
	{"name": "Ura", "job": "ohen", "female": true, "beard": false, "height": 1.63, "skin": Color("c1916b"), "hair": Color("7c3a1c"), "fur": Color("94714a")},
	{"name": "Tama", "job": "sber", "female": true, "beard": false, "height": 1.68, "skin": Color("a06f4a"), "hair": Color("1d1512"), "fur": Color("5a3823")},
	{"name": "Kel", "job": "odpocinek", "female": false, "beard": true, "height": 1.72, "skin": Color("b68862"), "hair": Color("8b8377"), "fur": Color("857663")},
]
const SEAT_ANGLES := [-95.0, -48.0, -142.0, 172.0, 128.0, 84.0]
const SEAT_RADIUS := 1.75
const PREDATORS: Array[String] = ["vlk", "medved", "lev"]
const STRENGTH := {"vlk": 0.9, "medved": 3.0, "lev": 3.2, "divocak": 1.3, "mamut": 99.0}
const PACK_RADIUS := 15.0

var members: Array = []
## The person already carrying fuel to the fire, so that the others do not rush there too.
var fire_tender: Node3D
var threat: Node3D
var threat_until := 0.0
var stats := {"unstuck": 0, "ghost": 0, "failed": 0}

## Centre and half length vector of the logs around the fire; people step over them.
var logs: Array[Array] = []

var _seats: Array[Dictionary] = []
var _bans := {}
var _said := {}
var _last_talk := -100000

func _ready() -> void:
	for a: float in SEAT_ANGLES:
		var offset := Vector3(sin(deg_to_rad(a)), 0.0, cos(deg_to_rad(a))) * SEAT_RADIUS
		_seats.append({"offset": offset, "by": null})
	for i in PEOPLE.size():
		var t := Tribesman.new()
		t.setup(PEOPLE[i], i, self)
		var seat: Vector3 = seat_position(i)
		t.position = seat
		members.append(t)
		add_child(t)
	for a: CharacterBody3D in members:
		for b: CharacterBody3D in members:
			if a != b:
				a.add_collision_exception_with(b)

	_find_logs()

func _find_logs() -> void:
	if Game.world == null or Game.world.get("props") == null:
		return
	for body: Node in Game.world.props.find_children("*", "StaticBody3D", true, false):
		for c: Node in body.get_children():
			if c is CollisionShape3D and c.shape is BoxShape3D and c.shape.size.y < 0.5:
				logs.append([body.global_position, body.global_basis.x * c.shape.size.x * 0.5])
				for m: CharacterBody3D in members:
					m.add_collision_exception_with(body)

## How high a foot has to go at this place because of a log, 0 elsewhere.
func log_height(p: Vector3) -> float:
	var best := 0.0
	for l in logs:
		var half: Vector3 = l[1]
		var to: Vector3 = p - l[0]
		to.y = 0.0
		var k := clampf(to.dot(half) / half.length_squared(), -1.0, 1.0)
		best = maxf(best, 0.4 * smoothstep(0.62, 0.2, (to - half * k).length()))
	return best

func alive_count() -> int:
	var n := 0
	for m in members:
		if is_instance_valid(m) and not m.is_dead():
			n += 1
	return n

## Game seconds since the first midnight; keeps running across saves.
func now() -> float:
	return (Game.day + Game.hour / 24.0) * Game.DAY_SECONDS

func _process(_delta: float) -> void:
	var t := now()
	for r: Node in _bans.keys():
		if t >= _bans[r]:
			if is_instance_valid(r) and r.claimed_by == self:
				r.claimed_by = null
			_bans.erase(r)

## Nobody goes for this resource for a while. Works through the claim, so nearest_resource() skips it.
func ban(resource: Node3D, seconds: float) -> void:
	resource.claimed_by = self
	_bans[resource] = now() + seconds

func fire_position() -> Vector3:
	return Game.world.FIRE_POS if Game.world else Vector3.ZERO

func seat_position(i: int) -> Vector3:
	var p: Vector3 = fire_position() + _seats[i]["offset"]
	return Game.world.ground_point(p.x, p.z) if Game.world else p

func take_seat(who: Node3D) -> int:
	var best := -1
	var best_d := INF
	for i in _seats.size():
		var by = _seats[i]["by"]
		if by != null and is_instance_valid(by) and by != who:
			continue
		var d := seat_position(i).distance_to(who.global_position)
		if i == who.index:
			d -= 4.0
		if Game.player and Game.player.global_position.distance_to(seat_position(i)) < 0.8:
			d += 6.0
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		_seats[best]["by"] = who
	return best

func leave_seat(who: Node3D) -> void:
	for s in _seats:
		if s["by"] == who:
			s["by"] = null

func leave_fire(who: Node3D) -> void:
	if fire_tender == who:
		fire_tender = null

func tender_free(who: Node3D) -> bool:
	return not is_instance_valid(fire_tender) or fire_tender == who or fire_tender.is_dead()

## One topic is mentioned at most once per cooldown (game seconds) and people never talk over each other.
func speak(topic: String, text: String, kind: String, cooldown: float, urgent := false) -> void:
	var t := now()
	var ms := Time.get_ticks_msec()
	if t < float(_said.get(topic, -INF)) or (ms - _last_talk < 5000 and not urgent):
		return
	_said[topic] = t + cooldown
	_last_talk = ms
	Game.say(text, kind)

## In autumn people say once a day what they still lack for the snow.
func worry_about_winter(who: String) -> void:
	if Game.day < Game.FIRST_WINTER_DAY - 3 or Game.day > Game.FIRST_WINTER_DAY + 1:
		return
	var bags: Array = [Game.stash]
	var hunter := false
	for m in members:
		if is_instance_valid(m) and not m.is_dead():
			bags.append(m.bag)
			hunter = hunter or m.job == "lov"
	if Game.player and Game.player.get("inventory"):
		bags.append(Game.player.inventory)
	var axe := bags.any(func(b: RefCounted) -> bool: return b.has("sekera"))
	var text := ""
	if not axe and not hunter:
		text = "Blíží se zima. Potřebujeme sekeru na dřevo a lovce s oštěpem."
	elif not axe:
		text = "Blíží se zima. Bez sekery dřevo na oheň nenanosíme."
	elif not hunter:
		text = "Blíží se zima. Někdo by měl jít na lov, dokud je zvěř."
	if text != "":
		speak("winter", "%s: „%s“" % [who, text], "warn", Game.DAY_SECONDS)

func raise_alarm(animal: Node3D) -> void:
	threat = animal
	threat_until = now() + 6.0

func current_threat() -> Node3D:
	if not is_instance_valid(threat) or threat.is_dead() or now() > threat_until:
		threat = null
	return threat

## Everybody near the beast against the beast and its pack. Above 1 it is worth fighting.
func odds_against(animal: Node3D) -> float:
	var at := animal.global_position
	var ours := 0.0
	for m in members:
		if is_instance_valid(m) and not m.is_dead() and m.vitals.health > 30.0 and m.global_position.distance_to(at) < 24.0:
			ours += m.fighting_strength()
	var p := Game.player
	if p and not p.is_dead() and p.global_position.distance_to(at) < 18.0:
		ours += 1.4 if p.get("equipped") in ["ostep", "sekera", "pochoden"] else 0.6
	var theirs := 0.0
	for a: Node3D in get_tree().get_nodes_in_group("animals"):
		if not a.is_dead() and STRENGTH.has(a.species) and a.species in [animal.species, "medved", "lev"] and a.global_position.distance_to(at) < PACK_RADIUS:
			theirs += STRENGTH[a.species]
	return ours / maxf(theirs, 0.1)

func food_points(cooked_only := false) -> float:
	var sum := 0.0
	for id in ["bobule", "maso_pecene", "ryba_pecena"]:
		sum += Game.stash.count(id) * float(Items.prop(id, "food", 0.0))
	if not cooked_only:
		for id in ["maso", "ryba"]:
			sum += Game.stash.count(id) * 28.0
	return sum

func fuel_seconds() -> float:
	return Game.stash.count("klacek") * 25.0 + Game.stash.count("drevo") * 90.0

func save_data() -> Dictionary:
	var list := []
	for m in members:
		list.append(m.save_data())
	return {"members": list}

func load_data(d: Dictionary) -> void:
	threat = null
	fire_tender = null
	for r: Node in _bans.keys():
		if is_instance_valid(r) and r.claimed_by == self:
			r.claimed_by = null
	_bans.clear()
	var list: Array = d.get("members", [])
	for i in mini(list.size(), members.size()):
		members[i].load_data(list[i])
