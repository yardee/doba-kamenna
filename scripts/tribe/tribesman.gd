extends CharacterBody3D
## One person of the tribe. A task runs until it is finished or something more urgent interrupts it;
## every timer counts game seconds, so the same code works while the player sleeps in fast forward.
const Items = preload("res://scripts/core/items.gd")
const Vitals = preload("res://scripts/core/vitals.gd")
const Inventory = preload("res://scripts/core/inventory.gd")
const Humanoid = preload("res://scripts/models/humanoid.gd")
const Tool = preload("res://scripts/models/tool_model.gd")
const CaveProps = preload("res://scripts/world/cave_props.gd")
const Spear = preload("res://scripts/tribe/spear.gd")

const JOBS := {
	"drevo": "dřevo", "kamen": "kámen", "sber": "sběr", "lov": "lov", "ryby": "ryby", "ohen": "oheň", "nasleduj": "za mnou", "odpocinek": "odpočinek",
}
const STATUS := {
	"": "Rozhlíží se", "eat": "Jí", "drink": "Jde se napít", "feed": "Přikládá na oheň", "relight": "Rozdělává oheň", "cook": "Peče u ohně",
	"deliver": "Nese věci domů", "warm": "Ohřívá se", "rest": "Sedí u ohně", "sleep": "Spí", "follow": "Jde s tebou",
	"flee": "Utíká do bezpečí!", "fight": "Bojuje!", "fish": "Chytá ryby", "hunt": "Stopuje zvěř", "butcher": "Stahuje kořist",
	"dig": "Kope jámu", "siege": "Dobíjí zvíře v jámě",
}
const GATHER_STATUS := {"tree": "Kácí strom", "deadwood": "Sbírá klacky", "rock": "Hledá kámen", "flint": "Hledá pazourek", "bush": "Trhá bobule", "reed": "Trhá lýko"}
const PRIORITY := {"flee": 5, "fight": 5, "relight": 4, "eat": 3, "drink": 3, "warm": 3}
const TRIP := {"tree": 2, "deadwood": 4, "rock": 4, "flint": 4, "bush": 3, "reed": 3}
const SWINGS := {"deadwood": 2, "rock": 2, "flint": 2, "bush": 3, "reed": 2}
const PREY: Array[String] = ["zajic", "jelen"]
const WEAPONS := ["ostep", "sekera", "harpuna", "klin"]
const LOADS := ["drevo", "klacek", "maso", "ryba", "kuze", "bobule", "kamen", "pazourek", "vlakno", "kost", "maso_pecene", "ryba_pecena"]
const KILLED_BY := {"vlk": "Zabil %s vlk.", "medved": "Zabil %s medvěd.", "lev": "Zabil %s jeskynní lev.", "divocak": "Zabil %s divočák.", "mamut": "Zadupal %s mamut."}
const ALARM := {"vlk": "Vlci!", "medved": "Medvěd!", "lev": "Lev!", "divocak": "Kanec!", "mamut": "Pozor, mamut!"}

const NEED_RATE := 0.5
const TOUGHNESS := 4.0
const BED_WARMTH := 10.0
const WALK := 2.3
const HURRY := 3.6
const RUN := 5.0
const WORK_START := 5.6
const WORK_END := 18.4
const BERRIES_ENOUGH := 60
const BERRIES_FOR_WINTER := 120
const PILE_FOR_WINTER := 1200.0
const PILE_ENOUGH := 3600.0
const FIBRE_ENOUGH := 40
const FUEL_ALARM := 45.0
## Below this much water a distant beast no longer keeps anybody from the river.
const PARCHED := 25.0
const SEEN := 20.0
const BODY_SECONDS := 420.0
const DIG_RATE := 0.6
const DIG_HELP := 14.0
## Keeps out of the trunk of a mammoth in a pit.
const SIEGE_NEAR := 6.5
const SIEGE_FAR := 11.0
const SUBSTEP := 0.1
const MOVING := 0
const ARRIVED := 1
const FAILED := -1

var display_name := ""
var female := false
var index := 0
var vitals := Vitals.new()
var job := "odpocinek"
## What this person carries. Everything ends up in the stash, or with whoever searches the body.
var bag := Inventory.new(0.0)
var cloak := false
var task := ""
var tribe: Node3D
var model: Node3D

var _look := {}
var _phase := 0
var _timer := 0.0
var _clock := 0.0
var _task_time := 0.0
var _target: Node3D
var _spot := Vector3.ZERO
var _kind := ""
var _trips := 0
var _count := 0
var _goal := 0.0
var _seat := -1
var _swung := false
var _spear: Node3D

var _want := Vector3.ZERO
var _path := PackedVector3Array()
var _path_i := 0
var _path_to := Vector3.INF
var _repath_at := 0.0
var _path_fails := 0
var _best := INF
var _stalled := 0.0
var _stuck_level := 0
var _sidestep := 0.0
var _side := 1.0
var _ghost := 0.0
var _fast := false
var _speed_shown := 0.0

var _think := 0.0
var _vital_time := 0.0
var _exertion := 0.0
var _attacker: Node3D
var _attacker_until := 0.0
var _cooldown := 0.0
var _safe_time := 0.0
var _talk := 0.0
var _idle_until := 0.0
var _no_wood_until := 0.0
var _died_at := -1.0
var _shown_load := "-"
var _bundle: Node3D
var _shape: CollisionShape3D

func setup(person: Dictionary, i: int, owner_tribe: Node3D) -> void:
	_look = person
	display_name = person["name"]
	female = person["female"]
	job = person["job"]
	index = i
	tribe = owner_tribe
	name = display_name

func _ready() -> void:
	add_to_group("tribe")
	add_to_group("interactable")
	collision_layer = 2
	collision_mask = 3 | 4
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(52.0)
	_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	_shape.shape = capsule
	_shape.position.y = 0.86
	add_child(_shape)
	model = Humanoid.new()
	add_child(model)
	model.setup(_look)
	model.footstep.connect(_on_footstep)
	vitals.food = randf_range(70.0, 90.0)
	vitals.water = randf_range(65.0, 90.0)
	vitals.died.connect(_on_died)
	_think = 0.1 * index
	_idle_until = 1.0 + index * 1.5
	_face(tribe.fire_position(), 100.0)

# --- shared interfaces ---

func is_dead() -> bool:
	return vitals.dead

func take_damage(amount: float, from: Node3D) -> void:
	if vitals.dead:
		return
	var by_player := from != null and from == Game.player
	var cause := "rána"
	if by_player:
		amount *= 0.25
		tribe.speak("friendly" + display_name, "%s: „Au! To jsem já!“" % display_name, "warn", 10.0)
	elif is_instance_valid(from) and from.get("species") is String:
		cause = from.species
		_attacker = from
		_attacker_until = _clock + 8.0
		tribe.raise_alarm(from)
	_sound("hurt")
	model.play("hurt")
	vitals.hurt(amount, cause)
	if not vitals.dead and not by_player:
		_think = 0.0

func get_prompt(player: Node) -> String:
	if vitals.dead:
		return "Vzít věci (%s)" % display_name if model.visible and not bag.items.is_empty() else ""
	if player == null:
		return ""
	return "%s – %s" % [display_name, status_text().to_lower()]

func hold_time(_player: Node) -> float:
	return 0.0

func interact_radius() -> float:
	return 2.4

func interact(player: Node) -> void:
	if vitals.dead:
		for id: String in bag.items.keys():
			var moved: int = bag.transfer(id, bag.count(id), player.inventory)
			if moved > 0:
				Game.say("+%d %s" % [moved, Items.item_name(id)], "loot")
		if not bag.items.is_empty():
			Game.say("Víc už neuneseš.", "warn")
		return
	_talk = 2.5
	if Game.hud:
		Game.hud.open_tribesman(self)

func set_job(new_job: String) -> void:
	if not JOBS.has(new_job) or vitals.dead or new_job == job:
		return
	job = new_job
	_idle_until = 0.0
	if PRIORITY.get(task, 0) < 3 and not (task == "feed" and Game.fire and Game.fire.fuel < 90.0):
		_end_task()

func status_text() -> String:
	if vitals.dead:
		return "Mrtvá" if female else "Mrtvý"
	match task:
		"gather":
			return GATHER_STATUS[_kind]
		"deliver":
			return "Nese dřevo domů" if bag.has("drevo") or bag.has("klacek") else STATUS["deliver"]
		"rest":
			if vitals.food < 25.0:
				return "Má hlad"
			if job == "lov" and not _has_spear():
				return "Čeká na oštěp"
			return "Hlídá oheň" if job == "ohen" else STATUS["rest"]
		"fish":
			return "Loví harpunou" if bag.has("harpuna") else "Chytá ryby rukama"
	return STATUS.get(task, "")

## Used by the tribe to weigh a fight.
func fighting_strength() -> float:
	var s := 0.35
	if bag.has("ostep") or (Game.stash.has("ostep") and _home_distance() < 9.0):
		s = 1.15
	elif bag.has("sekera") or bag.has("harpuna"):
		s = 0.8
	return s * clampf(vitals.health / 70.0, 0.4, 1.0)

func save_data() -> Dictionary:
	var items := bag.save_data()
	if _spear:
		items["items"]["ostep"] = int(items["items"].get("ostep", 0)) + 1
	return {"name": display_name, "job": job, "vitals": vitals.save_data(), "cause": vitals.last_cause, "pos": [position.x, position.y, position.z], "yaw": rotation.y,
		"bag": items, "cloak": cloak, "died_at": _died_at}

func load_data(d: Dictionary) -> void:
	_end_task()
	_clear_spear()
	job = d.get("job", job) if JOBS.has(d.get("job", job)) else job
	vitals.load_data(d.get("vitals", {}))
	vitals.last_cause = d.get("cause", "")
	bag.load_data(d.get("bag", {}))
	cloak = bool(d.get("cloak", false))
	_died_at = float(d.get("died_at", -1.0))
	var p: Array = d.get("pos", [position.x, position.y, position.z])
	position = Vector3(p[0], p[1], p[2])
	rotation.y = float(d.get("yaw", 0.0))
	velocity = Vector3.ZERO
	_attacker = null
	_idle_until = _clock + 0.5
	if vitals.dead:
		_lie_dead()

# --- life and death ---

func _on_died(cause: String) -> void:
	_end_task()
	_clear_spear()
	if cloak:
		bag.add("plast")
		cloak = false
	_died_at = tribe.now()
	_lie_dead()
	_sound("death")
	var text := "%s zemřela." % display_name if female else "%s zemřel." % display_name
	if KILLED_BY.has(cause):
		text = "%s je po smrti. %s" % [display_name, KILLED_BY[cause] % ("ji" if female else "ho")]
	elif cause in ["hlad", "žízeň", "zima"]:
		var how: String = {"hlad": "hlady", "žízeň": "žízní", "zima": "zimou"}[cause]
		text = "%s %s %s." % [display_name, "zemřela" if female else "zemřel", how]
	Game.say(text, "danger")

func _lie_dead() -> void:
	collision_layer = 0
	velocity = Vector3.ZERO
	model.hold("")
	model.play("die")
	if _bundle:
		_bundle.visible = false

func _update_body() -> void:
	var age: float = tribe.now() - _died_at
	var ground: float = Game.world.height_at(position.x, position.z) if Game.world else position.y
	position.y = ground - 0.75 * smoothstep(BODY_SECONDS * 0.75, BODY_SECONDS, age)
	if age > BODY_SECONDS:
		model.visible = false
		remove_from_group("interactable")
		remove_from_group("tribe")
		set_physics_process(false)

# --- frame ---

func _physics_process(delta: float) -> void:
	if vitals.dead:
		_update_body()
		return
	var dt: float = delta * Game.time_scale
	_fast = Game.time_scale > 1.5
	var steps := clampi(ceili(dt / SUBSTEP), 1, 12)
	for i in steps:
		_step(dt / steps, delta)
		if vitals.dead:
			return
	_present(delta)

func _step(dt: float, real_delta: float) -> void:
	_clock += dt
	_task_time += dt
	_cooldown -= dt
	_talk -= dt
	_want = Vector3.ZERO
	_vital_time += dt
	if _vital_time >= 0.5:
		_live(_vital_time)
		_vital_time = 0.0
		if vitals.dead:
			return
	if _spear and _spear.step(dt):
		_spear_lands()
	_think -= dt
	if _think <= 0.0:
		_think = 0.5
		_consider()
	if _talk > 0.0 and PRIORITY.get(task, 0) < 3 and Game.player:
		_face(Game.player.global_position, dt)
	else:
		_run_task(dt)
	_move(dt, real_delta)

func _live(seconds: float) -> void:
	var asleep := task == "sleep" and _phase > 0
	vitals.insulation = _clothes() + (BED_WARMTH if asleep else 0.0)
	var wet: bool = Game.world != null and Game.world.water_depth(position.x, position.z) > 0.45 and position.y < 0.0
	vitals.tick(seconds, Game.temperature_at(global_position), wet, _exertion, NEED_RATE * (0.6 if asleep else 1.0))
	if (task == "rest" or asleep) and vitals.food > 30.0:
		vitals.health = minf(100.0, vitals.health + 0.25 * seconds)

func _run_task(dt: float) -> void:
	_exertion = 0.0
	match task:
		"": _choose()
		"gather": _do_gather(dt)
		"deliver": _do_deliver(dt)
		"feed": _do_feed(dt)
		"relight": _do_relight(dt)
		"cook": _do_cook(dt)
		"eat": _do_eat(dt)
		"drink": _do_drink(dt)
		"warm": _do_warm(dt)
		"rest": _do_rest(dt)
		"sleep": _do_sleep(dt)
		"follow": _do_follow(dt)
		"fish": _do_fish(dt)
		"hunt": _do_hunt(dt)
		"butcher": _do_butcher(dt)
		"dig": _do_dig(dt)
		"siege": _do_siege(dt)
		"flee": _do_flee(dt)
		"fight": _do_fight(dt)

func _start(new_task: String) -> void:
	_end_task()
	task = new_task

## The only way out of a task: everything borrowed or reserved is given back here.
func _end_task() -> void:
	if is_instance_valid(_target) and _target.get("claimed_by") == self:
		_target.claimed_by = null
	if _target and is_instance_valid(_target) and _target.has_meta("tribe_claim") and _target.get_meta("tribe_claim") == self:
		_target.remove_meta("tribe_claim")
	_target = null
	if _spear:
		_clear_spear()
		bag.add("ostep")
	tribe.leave_seat(self)
	tribe.leave_fire(self)
	_seat = -1
	if model.action in ["warm", "sleep"]:
		model.stop_action()
	task = ""
	_phase = 0
	_timer = 0.0
	_task_time = 0.0
	_trips = 0
	_count = 0
	_swung = false
	_clear_path()

# --- decisions ---

## Interrupts: things that cannot wait for the current task to end.
func _consider() -> void:
	if _watch_for_danger():
		return
	var rank: int = PRIORITY.get(task, 0)
	if rank >= 5:
		return
	if rank < 4 and task != "feed" and _fire_needs_me():
		return
	if rank >= 3 or task == "feed":
		return
	if vitals.warmth < 32.0 and _fire_lit() and task != "deliver":
		_start("warm")
	elif vitals.water < 22.0:
		_start("drink")
	elif vitals.food < 18.0 and _can_eat() and task != "cook":
		_start("eat")
	elif task == "rest" and (job == "nasleduj" and _player_awake() or job != "nasleduj" and _work_time() and _wood_wanted()):
		_end_task()

func _clothes() -> float:
	return TOUGHNESS + (float(Items.prop("plast", "insulation", 0.0)) if cloak else 0.0)

func _fire_lit() -> bool:
	return Game.fire != null and Game.fire.is_lit()

func _fire_needs_me() -> bool:
	if Game.fire == null or not tribe.tender_free(self):
		return false
	var keeper: bool = job == "ohen"
	var idle: bool = keeper or task in ["", "rest", "sleep", "warm", "cook"] or (_home_distance() < 12.0 and job != "nasleduj")
	if not idle:
		return false
	if not _fire_lit():
		if not _can_relight():
			return false
		_start("relight")
		tribe.fire_tender = self
		return true
	if Game.fire.fuel < (130.0 if keeper else FUEL_ALARM) * Game.fire.burn_rate() and _has_fuel():
		_start("feed")
		tribe.fire_tender = self
		_goal = 420.0 if keeper else 300.0
		return true
	return false

## The fire and the pile will not last the night, or in autumn the pile is too small for the snow, and too few people
## are out for wood.
func _wood_wanted() -> bool:
	if Game.fire == null or _clock < _no_wood_until:
		return false
	var have: float = tribe.fuel_seconds() + Game.fire.fuel
	var short: bool = have < (100.0 if Game.winter() < 0.05 else Game.DAY_SECONDS * 0.6) * Game.fire.burn_rate()
	if not short and (Game.day < 4 or Game.winter() > 0.5 or have >= PILE_FOR_WINTER):
		return false
	var fetching := 0
	for m in tribe.members:
		if m != self and not m.is_dead() and (m.task == "gather" and m._kind in ["deadwood", "tree"] or m.bag.has("klacek") or m.bag.has("drevo")):
			fetching += 1
	return fetching < (3 if short else 2)

func _fetch_wood() -> bool:
	if (Game.stash.has("sekera") or bag.has("sekera")) and _begin_gather("tree") or _begin_gather("deadwood"):
		return true
	_no_wood_until = _clock + 20.0
	return false

func _has_fuel() -> bool:
	return bag.has("klacek") or bag.has("drevo") or Game.stash.has("klacek") or Game.stash.has("drevo")

func _can_relight() -> bool:
	return bag.count("klacek") + Game.stash.count("klacek") >= 1 and bag.count("vlakno") + Game.stash.count("vlakno") >= 2

func _can_eat() -> bool:
	return _best_food(Game.stash) != "" or _best_food(bag) != ""

func _best_food(from: RefCounted) -> String:
	var order := ["maso_pecene", "ryba_pecena", "bobule"] if vitals.food < 60.0 else ["bobule", "ryba_pecena", "maso_pecene"]
	for id: String in order:
		if from.has(id):
			return id
	if vitals.food < 10.0 and vitals.health > 35.0 and not _fire_lit():
		for id: String in ["ryba", "maso"]:
			if from.has(id):
				return id
	return ""

func _has_spear() -> bool:
	return _spear != null or bag.has("ostep") or Game.stash.has("ostep")

func _is_loaded() -> bool:
	for id: String in bag.items:
		if not (id in ["ostep"] and job == "nasleduj"):
			return true
	return false

func _home_distance() -> float:
	return global_position.distance_to(tribe.fire_position())

func _night() -> bool:
	return Game.hour > 20.4 + index * 0.18 or Game.hour < 4.9 + index * 0.17

func _work_time() -> bool:
	return Game.hour > WORK_START and Game.hour < WORK_END

func _player_awake() -> bool:
	var p := Game.player
	return p != null and not p.is_dead() and not (Game.hud and Game.hud.has_method("is_sleeping") and Game.hud.is_sleeping())

func _in_cave(p: Vector3) -> bool:
	return Game.world != null and Game.world.is_in_cave(p)

func _choose() -> void:
	if _clock < _idle_until:
		return
	if _fire_needs_me():
		return
	if vitals.warmth < 45.0 and _fire_lit():
		_start("warm")
		return
	if bag.has("bobule") and vitals.food < 50.0:
		_start("eat")
		return
	if _is_loaded():
		_start("deliver")
		return
	var evening: bool = Game.hour >= WORK_END or Game.hour <= WORK_START
	var near_river: bool = Game.world != null and Game.world.nearest_shore(global_position).distance_to(global_position) < 16.0
	if vitals.water < 48.0 or (vitals.water < 75.0 and (near_river or (Game.hour > 16.8 and not _night()))):
		_start("drink")
		return
	if vitals.food < (72.0 if evening else 50.0):
		if _can_eat():
			_start("eat")
			return
		if _cookable() and _fire_lit():
			_start("cook")
			return
		if vitals.food < 35.0:
			if _work_time() and Game.winter() < 0.5 and _begin_gather("bush"):
				return
			tribe.speak("hunger", "%s: „Mám hlad a v zásobách nic není.“" % display_name, "warn", 160.0)
			if job != "nasleduj" and _work_time() and Game.world and vitals.warmth > 60.0 and not _wood_wanted():
				_start("fish")
				return
	if job == "nasleduj" and _player_awake() and not (_night() and _in_cave(Game.player.global_position)):
		_start("follow")
		return
	if _night():
		_start("sleep")
		return
	if not evening and _wood_wanted() and _fetch_wood():
		return
	if not evening:
		tribe.worry_about_winter(display_name)
	if job == "ohen":
		_choose_fire_keeping(evening)
		return
	if evening:
		_start("cook" if _cookable() and _fire_lit() else "rest")
		return
	match job:
		"drevo": _choose_wood()
		"kamen":
			var first := "flint" if Game.stash.count("pazourek") <= Game.stash.count("kamen") + 4 else "rock"
			if not _begin_gather(first) and not _begin_gather("rock" if first == "flint" else "flint"):
				_start("rest")
		"sber": _choose_picking()
		"lov":
			if _has_spear():
				_start("hunt")
			else:
				tribe.speak("no_spear", "%s: „Bez oštěpu na lov nejdu. Dej nějaký do zásob.“" % display_name, "warn", 150.0)
				_start("rest")
		"ryby": _start("fish")
		_: _start("cook" if _cookable() and _fire_lit() else "rest")

func _choose_fire_keeping(evening: bool) -> void:
	var low := (500.0 if Game.winter() > 0.3 else 380.0) if evening else 210.0
	if _fire_lit() and Game.fire.fuel < low and _has_fuel() and tribe.tender_free(self):
		_start("feed")
		tribe.fire_tender = self
		_goal = (Game.fire.MAX_FUEL if Game.winter() > 0.3 else 520.0) if evening else 330.0
		return
	var short: bool = tribe.fuel_seconds() < 150.0
	if short and (not evening or not _fire_lit() or Game.fire.fuel < 90.0):
		tribe.speak("no_fuel", "%s: „Dochází nám dřevo na oheň!“" % display_name, "warn", 200.0)
		if _begin_gather("deadwood"):
			return
	if not evening and Game.stash.count("vlakno") < 2 and Game.stash.has("klacek") and _begin_gather("reed"):
		return
	_start("cook" if _cookable() and _fire_lit() else "rest")

func _choose_wood() -> void:
	if tribe.fuel_seconds() > PILE_ENOUGH:
		_start("cook" if _cookable() and _fire_lit() else "rest")
		return
	if (Game.stash.has("sekera") or bag.has("sekera")) and _begin_gather("tree"):
		return
	if not Game.stash.has("sekera"):
		tribe.speak("no_axe", "%s: „Kdybych měl sekeru, porazím i strom.“" % display_name if not female else "%s: „Kdybych měla sekeru, porazím i strom.“" % display_name, "info", 900.0)
	if not _begin_gather("deadwood"):
		_start("rest")

func _choose_picking() -> void:
	var s: RefCounted = Game.stash
	var kinds: Array[String] = []
	if tribe.food_points() < 120.0:
		kinds.append("bush")
	if s.count("vlakno") < 8:
		kinds.append("reed")
	if s.count("bobule") < (BERRIES_FOR_WINTER if Game.day >= 4 else BERRIES_ENOUGH):
		kinds.append("bush")
	if s.count("vlakno") < FIBRE_ENOUGH:
		kinds.append("reed")
	if tribe.fuel_seconds() < PILE_ENOUGH:
		kinds.append("deadwood")
	for k in kinds:
		if _begin_gather(k):
			return
	_start("rest")

func _cookable() -> bool:
	return Game.stash.has("maso") or Game.stash.has("ryba")

# --- danger ---

func _watch_for_danger() -> bool:
	if Game.animals == null:
		return false
	if not is_instance_valid(_attacker) or _attacker.is_dead() or _clock > _attacker_until:
		_attacker = null
	if task == "fight" and is_instance_valid(_target) and not _target.is_dead():
		return true
	var beast := _attacker
	if beast == null:
		beast = Game.animals.nearest(global_position, SEEN, tribe.PREDATORS)
		var shared: Node3D = tribe.current_threat()
		if beast == null and shared and shared.global_position.distance_to(global_position) < 26.0:
			beast = shared
	if beast == null:
		return task == "flee"
	var d := beast.global_position.distance_to(global_position)
	if beast.get("state") == "flee" and d > 5.0:
		return task == "flee"
	var hunting_me: bool = beast.get("target") == self or beast == _attacker
	var alarmed: bool = beast == tribe.current_threat()
	var sheltered: bool = _in_cave(global_position) and _fire_lit()
	tribe.speak("alarm" + str(beast.species), "%s: „%s“" % [display_name, ALARM.get(beast.species, "Pozor!")], "danger", 60.0, true)
	var react := 13.0
	if sheltered:
		react = 7.5
	if job == "nasleduj" and Game.player:
		react = 14.0
	if vitals.water < PARCHED and not hunting_me and d > (9.0 if vitals.water > 8.0 else 5.0):
		if task == "flee":
			_end_task()
		return false
	if not (hunting_me or alarmed or d < react):
		return task == "flee"
	if sheltered and not hunting_me and d > 9.0 and not alarmed:
		return task == "flee"
	var odds: float = tribe.odds_against(beast)
	var brave := odds > 1.05 or (job == "nasleduj" and odds > 0.65)
	var cornered := d < 3.2 and (hunting_me or sheltered)
	if vitals.health > 32.0 and (brave or cornered):
		if d < SEEN:
			_start("fight")
			_target = beast
			tribe.raise_alarm(beast)
			return true
	if task != "flee":
		_start("flee")
	_target = beast
	return true

func _do_flee(_dt: float) -> void:
	_exertion = 0.9
	var beast := _target if is_instance_valid(_target) else null
	var d := beast.global_position.distance_to(global_position) if beast else INF
	var home: Vector3 = tribe.fire_position()
	if beast == null or beast.is_dead() or d > 24.0 or (_in_cave(global_position) and _home_distance() < 6.0 and d > 11.0):
		_safe_time += _dt
	else:
		_safe_time = 0.0
	if _safe_time > 4.0:
		_safe_time = 0.0
		_end_task()
		return
	if _phase == 0:
		_phase = 1
		_timer = 0.0
		var to_home := (home - global_position).normalized()
		if beast and d < 11.0 and to_home.dot((beast.global_position - global_position).normalized()) > 0.45 and _home_distance() > 8.0:
			var away := (global_position - beast.global_position).normalized()
			var side := away.rotated(Vector3.UP, 0.7 if index % 2 == 0 else -0.7)
			_spot = Game.world.random_land_point(global_position + side * 17.0, 0.0, 6.0) if Game.world else global_position + side * 15.0
			_count = 1
		else:
			_spot = _nook()
			_count = 0
		_clear_path()
	_timer += _dt
	if _count == 1 and _timer > 3.0:
		_phase = 0
		return
	var r := _go(_spot, 1.0, RUN if vitals.stamina > 5.0 else HURRY)
	if r != MOVING:
		if _count == 1 or _home_distance() > 9.0:
			_phase = 0
		elif beast:
			_exertion = 0.0
			_face(beast.global_position, _dt)

## A place behind the fire, seen from the cave mouth.
func _nook() -> Vector3:
	var bed: Array = CaveProps.BEDS[index]
	var p: Vector3 = tribe.fire_position().lerp(Vector3(bed[0], tribe.fire_position().y, bed[1]), 0.62)
	return p

func _do_fight(dt: float) -> void:
	if not is_instance_valid(_target) or _target.is_dead():
		if is_instance_valid(_target) and _target.is_dead():
			tribe.speak("won", "%s: „Máme ho!“" % display_name, "good", 30.0, true)
		_attacker = null
		_end_task()
		return
	var d := _flat_distance(_target.global_position)
	var routed: bool = _target.get("state") == "flee" and d > 5.0
	var too_far: bool = _home_distance() > 38.0 and _target.get("target") != self and d > 7.0 and job != "nasleduj"
	if routed or too_far or d > 22.0 or vitals.health < 26.0:
		var beast := _target
		_start("flee" if vitals.health < 26.0 else "")
		_target = beast if task == "flee" else null
		return
	_exertion = 0.6
	if _phase == 0:
		_phase = 1
		_grab_weapon()
	var weapon := _weapon()
	if weapon != "ostep" and Game.stash.has("ostep") and _flat_distance(_stash_position()) < 9.0 and d > 5.0:
		if _go(_stash_position(), 2.6, RUN) != MOVING:
			_grab_weapon()
		return
	_hold(weapon)
	var reach := 2.7 if weapon == "ostep" else 1.9
	if _timer > 0.0:
		_timer -= dt
		_face(_target.global_position, dt * 2.0)
		if not _swung and _timer <= 0.32:
			_swung = true
			if d < reach + 0.7:
				_target.take_damage(float(Items.prop(weapon, "damage", 7.0)) * 0.5, self)
				_sound("hit")
				if weapon != "" and bag.use_tool(weapon):
					Game.say("%s: „Zlomilo se mi to!“" % display_name, "warn")
		return
	var post := _target.global_position + _fighting_side() * (reach - 0.35)
	if d > reach or (_cooldown > 0.35 and _flat_distance(post) > 1.1 and _task_time > 1.0):
		if d > 6.0 or not _path_is_clear(post):
			_go(_target.global_position, reach - 0.3, RUN)
		else:
			_want = _flat(post - global_position).normalized() * (RUN if d > reach else 2.6)
			_keep_facing = d < reach + 1.5
			_face(_target.global_position, dt)
	else:
		_face(_target.global_position, dt * 2.0)
		if _cooldown <= 0.0:
			_cooldown = randf_range(1.25, 1.7)
			_timer = 0.62
			_swung = false
			model.play("attack")
			_sound("whoosh", -6.0)
		elif d < reach * 0.6:
			_want = _flat(global_position - _target.global_position).normalized() * 1.6
			_keep_facing = true

## Fighters spread around the beast instead of queueing in front of its jaws.
func _fighting_side() -> Vector3:
	var middle := Vector3.ZERO
	var fighters: Array = []
	for m in tribe.members:
		if m.task == "fight" and m._target == _target:
			fighters.append(m)
			middle += m.global_position
	middle /= maxi(fighters.size(), 1)
	var out := _flat(middle - _target.global_position)
	out = out.normalized() if out.length() > 0.2 else Vector3.BACK
	var place := fighters.find(self) - (fighters.size() - 1) * 0.5
	return out.rotated(Vector3.UP, place * 1.05)

func _path_is_clear(to: Vector3) -> bool:
	if Game.world == null:
		return true
	var middle := global_position.lerp(to, 0.5)
	return Game.world.is_walkable(to.x, to.z) and Game.world.is_walkable(middle.x, middle.z)

func _weapon() -> String:
	for id: String in WEAPONS:
		if bag.has(id):
			return id
	return ""

func _grab_weapon() -> void:
	if _flat_distance(_stash_position()) > 3.4 or bag.has("ostep"):
		return
	for id: String in WEAPONS:
		if Game.stash.has(id):
			Game.stash.transfer(id, 1, bag)
			return

# --- supplies ---

func _stash_position() -> Vector3:
	return Game.world.STASH_POS if Game.world else Vector3.ZERO

func _go_stash(speed := WALK) -> int:
	return _go(_stash_position(), 2.0, speed)

func _begin_gather(kind: String) -> bool:
	var found := _find_resource(kind, true)
	if found == null:
		return false
	_start("gather")
	_kind = kind
	_target = found
	found.claimed_by = self
	if kind == "tree" and not bag.has("sekera"):
		_phase = 0
	else:
		_phase = 1
	return true

func _find_resource(kind: String, first: bool) -> Node3D:
	if Game.world == null:
		return null
	var door: Vector3 = Game.world.CAVE_ENTRANCE + Vector3(0, 0, 4)
	var reach := 105.0
	if Game.hour > 16.3 or Game.hour < 5.0:
		reach = 48.0
	if Game.winter() > 0.35:
		reach = minf(reach, _cold_reach())
	if job == "ohen" and tribe.fuel_seconds() >= 25.0:
		reach = minf(reach, 55.0)
	for attempt in 6:
		var from := door if first and _home_distance() < 20.0 else global_position
		var r: Node3D = Game.world.nearest_resource(kind, from, reach if first else 17.0, self)
		if r == null:
			return null
		var unsafe: bool = Game.animals != null and Game.animals.nearest(r.global_position, 16.0, tribe.PREDATORS) != null
		if not unsafe and _path_length(r.global_position) < from.distance_to(r.global_position) * 1.9 + 24.0 and r.global_position.distance_to(door) < reach + 6.0:
			return r
		tribe.ban(r, 40.0 if unsafe else 90.0)
	return null

## How far somebody dressed like this can walk and still come back warm.
func _cold_reach() -> float:
	var loss: float = (Vitals.COMFORT_TEMPERATURE - _clothes() - Game.outdoor_temperature()) * 0.045
	if loss <= 0.02:
		return INF
	return maxf(46.0, (vitals.warmth - 42.0) / loss * WALK * 0.4)

func _path_length(to: Vector3) -> float:
	var p: PackedVector3Array = Game.world.find_path(global_position, to)
	if p.is_empty():
		return INF
	var sum := global_position.distance_to(p[0])
	for i in range(1, p.size()):
		sum += p[i - 1].distance_to(p[i])
	return sum

func _do_gather(dt: float) -> void:
	if not is_instance_valid(_target) or _target.is_depleted():
		_next_node()
		return
	match _phase:
		0:
			var r := _go_stash()
			if r == MOVING:
				return
			if r == FAILED or Game.stash.transfer("sekera", 1, bag) == 0:
				_end_task()
				return
			_phase = 1
		1:
			_hold("sekera" if _kind == "tree" else _load_item())
			var r := _go(_target.global_position, 1.35 if _kind == "tree" else 1.0, WALK)
			if r == FAILED:
				tribe.stats["failed"] += 1
				tribe.ban(_target, 240.0)
				_next_node()
			elif r == ARRIVED:
				_phase = 2
				_timer = 0.0
				_count = 0
				_swung = false
		2:
			_exertion = 0.35
			_face(_target.global_position, dt)
			_work(dt)

func _work(dt: float) -> void:
	var chopping := _kind == "tree"
	var length := 1.2 if chopping else 1.3
	if _timer <= 0.0:
		_timer = length
		_swung = false
		_hold("sekera" if chopping else "")
		model.play("chop" if chopping else "gather")
	_timer -= dt
	if not _swung and _timer <= length - (0.5 if chopping else 0.6):
		_swung = true
		_count += 1
		if chopping:
			if not bag.has("sekera"):
				_end_task()
				return
			var got: Dictionary = _target.harvest("sekera")
			if bag.use_tool("sekera"):
				Game.say("%s: „Sekera se rozpadla.“" % display_name, "warn")
			_collect(got)
		elif _count >= int(SWINGS[_kind]):
			_collect(_target.harvest(""))
		elif Game.audio:
			_sound("pickup", -14.0)

func _collect(got: Dictionary) -> void:
	if got.is_empty():
		return
	for id: String in got:
		bag.add(id, got[id])
	if bag.has("bobule") and vitals.food < 70.0:
		bag.remove("bobule", 1)
		vitals.eat("bobule")
	_phase = 3

## Goes on to another one near by, or home when the arms are full, it is getting dark or cold.
func _next_node() -> void:
	if is_instance_valid(_target) and _target.claimed_by == self:
		_target.claimed_by = null
	_target = null
	_phase = 1
	_trips += 1
	_clear_path()
	var tired: bool = vitals.warmth < 48.0 or vitals.water < 30.0 or (Game.hour > WORK_END and job != "ohen")
	var axe_gone := _kind == "tree" and not bag.has("sekera")
	# Through snow nobody drags more than one trunk at a time.
	var trips := 1 if _kind == "tree" and Game.winter() > 0.5 else int(TRIP[_kind])
	if _trips < trips and not tired and not axe_gone and _task_time < 170.0:
		var r := _find_resource(_kind, false)
		if r:
			_target = r
			r.claimed_by = self
			return
	if _is_loaded():
		_start("deliver")
	else:
		_end_task()

func _do_deliver(_dt: float) -> void:
	_hold(_load_item())
	if _phase == 0:
		var hungry_fire: bool = _fire_lit() and Game.fire.fuel < 200.0 and (bag.has("klacek") or bag.has("drevo")) and tribe.tender_free(self)
		if hungry_fire and _home_distance() < 9.0:
			_start("feed")
			tribe.fire_tender = self
			_goal = 330.0
			return
		var r := _go_stash()
		if r == FAILED:
			tribe.stats["failed"] += 1
			_end_task()
			_idle_until = _clock + 2.0
		elif r == ARRIVED:
			_phase = 1
			_timer = 1.1
			model.play("gather")
		return
	_timer -= _dt
	_face(_stash_position(), _dt)
	if not _swung and _timer < 0.5:
		_swung = true
		_unload()
		_sound("stone" if _load_item() in ["kamen", "pazourek"] else "pickup", -4.0)
	if _timer <= 0.0:
		_end_task()
		if randf() < 0.25 and job != "ohen":
			_start("rest")

func _unload() -> void:
	for id: String in bag.items.keys():
		if id == "ostep" and job == "nasleduj":
			continue
		bag.transfer(id, bag.count(id), Game.stash)
	if not cloak and Game.winter() > 0.05 and Game.stash.remove("plast", 1):
		cloak = true
		Game.say("%s: „Vzal%s jsem si plášť.“" % [display_name, "a" if female else ""], "info")

func _load_item() -> String:
	for id: String in LOADS:
		if bag.has(id):
			return id
	return ""

# --- fire ---

func _do_feed(dt: float) -> void:
	if not _fire_lit():
		_end_task()
		return
	match _phase:
		0:
			if not (bag.has("klacek") or bag.has("drevo")):
				_hold("")
				var r := _go_stash(HURRY if Game.fire.fuel < 90.0 else WALK)
				if r == MOVING:
					return
				if r == FAILED or not _take_fuel():
					_end_task()
					return
				model.play("gather")
			_phase = 1
			_timer = 0.9
		1:
			_timer -= dt
			if _timer <= 0.0 or not Game.stash or _home_distance() < 3.5:
				_hold(_load_item())
				var r := _go_fire(HURRY if Game.fire.fuel < 90.0 else WALK)
				if r == FAILED:
					_end_task()
				elif r == ARRIVED:
					_phase = 2
					_timer = 0.0
		2:
			_face(tribe.fire_position(), dt)
			_timer -= dt
			if _timer > 0.0:
				return
			var id := "drevo" if bag.has("drevo") and (Game.fire.fuel < _goal - 60.0 or not bag.has("klacek")) else "klacek"
			if _goal - Game.fire.fuel < 15.0 or not bag.has(id) or not Game.fire.add_fuel(id):
				_end_task()
				return
			bag.remove(id, 1)
			_timer = 0.95
			model.play("gather")
			_hold(_load_item())

func _take_fuel() -> bool:
	var need: float = _goal - Game.fire.fuel
	var taken := 0
	while need > 10.0 and taken < 8:
		var id := "drevo" if (need >= 70.0 and Game.stash.has("drevo")) or not Game.stash.has("klacek") else "klacek"
		if Game.stash.transfer(id, 1, bag) == 0:
			break
		need -= float(Items.prop(id, "fuel", 0.0))
		taken += 1
	return taken > 0

func _go_fire(speed := WALK) -> int:
	if _seat < 0:
		_seat = tribe.take_seat(self)
	if _seat < 0:
		return FAILED
	return _go(tribe.seat_position(_seat), 0.25, speed)

func _do_relight(dt: float) -> void:
	if _fire_lit():
		_start("feed")
		tribe.fire_tender = self
		_goal = 300.0
		return
	match _phase:
		0:
			var r := _go_stash(HURRY)
			if r == MOVING:
				return
			for need: Array in [["klacek", 3], ["vlakno", 2]]:
				Game.stash.transfer(need[0], maxi(0, int(need[1]) - bag.count(need[0])), bag)
			if r == FAILED or not bag.has("klacek") or not bag.has("vlakno", 2):
				_end_task()
				return
			_phase = 1
		1:
			_hold("klacek")
			var r := _go_fire(HURRY)
			if r == FAILED:
				_end_task()
			elif r == ARRIVED:
				_phase = 2
				_timer = 7.0
				model.play("warm")
		2:
			_exertion = 0.3
			_face(tribe.fire_position(), dt)
			model.play("warm")
			_timer -= dt
			if _timer <= 0.0:
				bag.remove("klacek", 1)
				bag.remove("vlakno", 2)
				Game.fire.ignite()
				Game.say("%s: „Oheň zase hoří!“" % display_name, "good")

func _do_cook(dt: float) -> void:
	if not _fire_lit():
		_end_task()
		return
	match _phase:
		0:
			_hold("")
			var r := _go_stash()
			if r == MOVING:
				return
			var free := 4
			for id: String in ["maso", "ryba"]:
				free -= Game.stash.transfer(id, free, bag)
			if r == FAILED or free == 4:
				_end_task()
				return
			model.play("gather")
			_phase = 1
			_timer = 1.0
		1:
			_timer -= dt
			if _timer > 0.0:
				return
			_hold("maso" if bag.has("maso") else "ryba")
			var r := _go_fire()
			if r == FAILED:
				_end_task()
			elif r == ARRIVED:
				_phase = 2
				_timer = 5.0
		2:
			_face(tribe.fire_position(), dt)
			model.play("warm")
			_timer -= dt
			if _timer > 0.0:
				return
			var raw := "maso" if bag.has("maso") else "ryba"
			var done: String = Game.fire.cook(raw) if bag.has(raw) else ""
			if done == "":
				_end_task()
				return
			bag.remove(raw, 1)
			bag.add(done, 1)
			if vitals.food < 60.0:
				bag.remove(done, 1)
				vitals.eat(done)
			_timer = 5.0
			if not bag.has("maso") and not bag.has("ryba"):
				_end_task()
			else:
				_hold("maso" if bag.has("maso") else "ryba")

# --- needs ---

func _do_eat(dt: float) -> void:
	if _phase == 0:
		_hold("")
		if _best_food(bag) == "":
			var r := _go_stash()
			if r == MOVING:
				return
			if r == FAILED or _best_food(Game.stash) == "":
				_end_task()
				_idle_until = _clock + 1.0
				return
		_phase = 1
		_timer = 0.0
	_timer -= dt
	if _timer > 0.0:
		return
	var source: RefCounted = bag if _best_food(bag) != "" else Game.stash
	var id := _best_food(source)
	var full := 96.0 - float(Items.prop(id, "food", 0.0)) * 0.7
	if id == "" or vitals.food > full or _count >= 14:
		_hold("")
		_end_task()
		return
	source.remove(id, 1)
	vitals.eat(id)
	_count += 1
	_timer = 1.75
	_hold(id)
	model.play("eat")
	_sound("eat", -6.0)

func _do_drink(dt: float) -> void:
	if Game.world == null:
		vitals.drink(100.0)
		_end_task()
		return
	if _phase == 0:
		_spot = Game.world.nearest_shore(global_position + Vector3(index * 1.7 - 2.5, 0, 0))
		if _in_cave(global_position):
			_spot = Game.world.nearest_shore(Game.world.CAVE_ENTRANCE + Vector3(index * 3.0 - 4.5, 0, 22.0))
		_spot = _quiet_shore(_spot)
		_phase = 1
	if _phase == 1:
		var r := _go(_spot, 0.7, WALK if vitals.water > 15.0 else HURRY)
		if r == FAILED:
			tribe.stats["failed"] += 1
			_end_task()
			_idle_until = _clock + 2.0
		elif r == ARRIVED:
			_phase = 2
			_timer = 0.0
			_goal = rotation.y
			_spot = global_position + _towards_water() * 3.0
		return
	_face(_spot, dt)
	_timer -= dt
	if _timer > 0.0:
		return
	if vitals.water > 92.0:
		_end_task()
		return
	vitals.drink(35.0)
	_timer = 2.1
	_hold("")
	model.play("drink")
	_sound("drink", -6.0)

## The nearest place on the bank with no beast around it, or the given one when there is none.
func _quiet_shore(at: Vector3) -> Vector3:
	if Game.animals == null:
		return at
	for side: float in [0.0, 22.0, -22.0, 40.0, -40.0]:
		var p: Vector3 = Game.world.nearest_shore(at + Vector3(side, 0, 0))
		if Game.animals.nearest(p, 17.0, tribe.PREDATORS) == null:
			return p
	return at

func _towards_water() -> Vector3:
	var best := Vector3.FORWARD
	var deepest := -1.0
	for i in 12:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
		var p := global_position + dir * 3.0
		var depth: float = Game.world.water_depth(p.x, p.z)
		if depth > deepest:
			deepest = depth
			best = dir
	return best

func _do_warm(dt: float) -> void:
	if not _fire_lit() or (vitals.warmth > 92.0 and _phase == 1):
		_end_task()
		return
	_sit(dt, HURRY if _phase == 0 else WALK)

func _sit(dt: float, speed: float) -> void:
	if _phase == 0:
		var r := _go_fire(speed)
		if r == FAILED:
			_end_task()
			_idle_until = _clock + 3.0
		elif r == ARRIVED:
			_phase = 1
			_hold("")
			_timer = randf_range(12.0, 26.0)
		return
	_face(tribe.fire_position(), dt)

func _do_rest(dt: float) -> void:
	var before := _phase
	_sit(dt, WALK)
	if _phase == 0 or task != "rest":
		return
	if before == 0:
		_count = 0 if randf() < 0.75 or vitals.warmth < 85.0 or not Game.is_night() else 1
	if _count == 0:
		model.play("warm")
	elif model.action == "warm":
		model.stop_action()
	_timer -= dt
	if _timer <= 0.0:
		if job != "odpocinek" or randf() < 0.3 or _night() or vitals.food < 50.0 or vitals.water < 50.0 or _cookable():
			_end_task()
		else:
			_count = 1 - _count
			_timer = randf_range(16.0, 30.0) if _count == 0 else randf_range(5.0, 9.0)

func _do_sleep(dt: float) -> void:
	var bed: Array = CaveProps.BEDS[index]
	var at := Vector3(bed[0], tribe.fire_position().y, bed[1])
	if _phase == 0:
		var r := _go(at, 0.35, WALK)
		if r == MOVING:
			return
		_hold("")
		_phase = 1
		_timer = 0.0
		if r == FAILED or _flat_distance(at) > 1.6:
			at = global_position
	if not _night():
		_end_task()
		_idle_until = _clock + 0.8
		return
	if job == "ohen" and _fire_lit() and Game.fire.fuel < 150.0 and _has_fuel() and tribe.tender_free(self):
		_start("feed")
		tribe.fire_tender = self
		_goal = 480.0
		return
	_timer += dt
	if _flat_distance(at) < 1.6:
		var p := global_position.lerp(at, minf(1.0, dt * 3.0))
		global_position = Vector3(p.x, global_position.y, p.z)
		rotation.y = lerp_angle(rotation.y, float(bed[2]) + PI, minf(1.0, dt * 4.0))
	if _timer > 0.6:
		model.play("sleep")

# --- following and food ---

func _do_follow(dt: float) -> void:
	if not _player_awake():
		_end_task()
		return
	var p: Vector3 = Game.player.global_position
	var d := _flat_distance(p)
	if _night() and _in_cave(p) and _in_cave(global_position):
		_start("sleep")
		return
	if _phase == 0:
		if not bag.has("ostep") and Game.stash.has("ostep") and _flat_distance(_stash_position()) < 14.0:
			if _go_stash(HURRY) == MOVING:
				return
			Game.stash.transfer("ostep", 1, bag)
		_phase = 1
	if _task_time > 25.0 and (vitals.food < 40.0 or vitals.water < 45.0) and (vitals.water < 45.0 or _can_eat()):
		_end_task()
		return
	if _help_with_pit():
		return
	_hold(_weapon())
	var back: Vector3 = Game.player.global_basis.z
	var slot := p + _flat(back).normalized().rotated(Vector3.UP, (index - 1.5) * 0.55) * 2.6
	if _count == 0:
		if d < 4.0:
			_face(p, dt * 0.5)
			if d < 1.1:
				_want = _flat(global_position - p).normalized() * 1.5
				_keep_facing = true
			return
		_count = 1
	var speed := WALK if d < 6.0 else (HURRY if d < 10.0 else RUN)
	if d < 3.2 or _go(slot if d < 14.0 else p, 0.8, speed) != MOVING:
		_count = 0
		_clear_path()

func _do_fish(dt: float) -> void:
	if Game.world == null:
		_end_task()
		return
	match _phase:
		0:
			if not bag.has("harpuna") and Game.stash.has("harpuna") and _home_distance() < 25.0:
				if _go_stash() == MOVING:
					return
				Game.stash.transfer("harpuna", 1, bag)
			_spot = Game.world.nearest_shore(Game.world.CAVE_ENTRANCE + Vector3(randf_range(-15.0, 9.0), 0, 24.0))
			_phase = 1
		1:
			_hold("harpuna" if bag.has("harpuna") else "")
			var r := _go(_spot, 0.6, WALK)
			if r == FAILED:
				tribe.stats["failed"] += 1
				_end_task()
				_idle_until = _clock + 2.0
			elif r == ARRIVED:
				_phase = 2
				_timer = randf_range(4.0, 8.0)
				_spot = global_position + _towards_water() * 3.0
		2:
			_exertion = 0.15
			_face(_spot, dt)
			if _swung:
				_goal -= dt
				if _goal <= 0.0:
					_swung = false
					_land_fish()
			_timer -= dt
			var done: bool = bag.count("ryba") >= 3 or vitals.warmth < 45.0 or vitals.water < 20.0 or not _work_time() or _task_time > 200.0
			if _timer < 0.0 and done and not _swung:
				_end_task()
			elif _timer <= 0.0:
				var armed := bag.has("harpuna")
				_timer = randf_range(8.0, 13.0)
				_hold("harpuna" if armed else "")
				model.play("attack" if armed else "gather")
				_sound("splash", -5.0)
				_swung = true
				_goal = 0.9

func _land_fish() -> void:
	var armed := bag.has("harpuna")
	var chance := (0.36 if armed else 0.13) * lerpf(1.0, 0.75, Game.winter())
	if armed and bag.use_tool("harpuna"):
		Game.say("%s: „Harpuna praskla.“" % display_name, "warn")
	if randf() > chance:
		return
	for f: Node3D in get_tree().get_nodes_in_group("fish"):
		if f.global_position.distance_to(_spot) < 6.0 and f.catch_fish():
			break
	bag.add("ryba", 1)
	_hold("ryba")
	_sound("pickup")

# --- pits ---

func _help_with_pit() -> bool:
	if Game.world == null or _task_time < 0.5:
		return false
	var beast := _beast_in_pit()
	if beast and bag.has("ostep"):
		_start("siege")
		_target = beast
		return true
	var pit: Node3D = Game.world.pits.at(Game.player.global_position, DIG_HELP)
	if pit and _diggable(pit):
		_start("dig")
		_target = pit
		return true
	return false

func _diggable(pit: Node3D) -> bool:
	return not pit.is_dug() and pit.occupant == null and pit.flat_distance(Game.player.global_position) < DIG_HELP

## A living beast in a pit near the player, unless another one runs around angry.
func _beast_in_pit() -> Node3D:
	var found: Node3D = null
	for a: Node3D in Game.animals.living if Game.animals else []:
		if a.state == "trapped" and a.global_position.distance_to(Game.player.global_position) < 30.0:
			found = a
	if found == null:
		return null
	for a: Node3D in Game.animals.living:
		if a.state in ["charge", "attack", "windup", "recover"] and a.global_position.distance_to(global_position) < 35.0:
			return null
	return found

func _do_dig(dt: float) -> void:
	if not is_instance_valid(_target) or not _player_awake() or job != "nasleduj" or not _diggable(_target):
		_end_task()
		return
	if _phase == 0:
		_spot = _target.rim_point(global_position)
		_phase = 1
	if _phase == 1:
		var r := _go(_spot, 0.9, HURRY)
		if r == FAILED:
			_end_task()
			_idle_until = _clock + 5.0
		elif r == ARRIVED:
			_phase = 2
		return
	_exertion = 0.4
	_face(_target.global_position, dt)
	_hold("hul")
	_target.work(dt * DIG_RATE)
	_timer -= dt
	if _timer <= 0.0:
		_timer = 1.2
		model.play("gather")

## Throws from a distance; the spear works loose and falls at the edge, so nobody has to climb down for it.
func _do_siege(dt: float) -> void:
	var over: bool = not is_instance_valid(_target) or _target.is_dead() or _target.state != "trapped" or not _player_awake() or job != "nasleduj" or _beast_in_pit() == null
	if over and _spear == null or _task_time > 150.0:
		_end_task()
		return
	match _phase:
		0:
			_hold("ostep")
			var d := _flat_distance(_target.global_position)
			if d < SIEGE_FAR and d > SIEGE_NEAR:
				_phase = 1
				_timer = 0.75
				_swung = false
				_clear_path()
				model.play("throw")
				return
			if d <= SIEGE_NEAR:
				if _go(_target.pit.rim_point(global_position, SIEGE_NEAR + 1.5), 0.6, HURRY) == FAILED:
					_end_task()
			elif _go(_target.global_position, SIEGE_FAR - 1.0, HURRY) == FAILED:
				_end_task()
		1:
			if is_instance_valid(_target):
				_face(_target.global_position, dt * 2.0)
			_timer -= dt
			if not _swung and _timer <= 0.39 and is_instance_valid(_target):
				_swung = true
				_throw_spear()
			if _timer <= 0.0:
				_phase = 2 if _spear else 0
				_clear_path()
		2:
			if _spear == null:
				_phase = 0
			elif _spear.landed and _go(_spear.global_position, 1.3, HURRY) != MOVING:
				_pick_up_spear()
				_phase = 0
				if not bag.has("ostep"):
					_end_task()

func _pick_up_spear() -> void:
	_clear_spear()
	bag.add("ostep")
	if bag.use_tool("ostep"):
		Game.say("%s: „Oštěp se zlomil.“" % display_name, "warn")
	_sound("pickup")
	_hold("ostep" if bag.has("ostep") else "")

func _do_hunt(dt: float) -> void:
	if Game.animals == null:
		_end_task()
		_idle_until = _clock + 5.0
		return
	if _task_time > 170.0 or not _work_time() or vitals.warmth < 45.0 or vitals.water < 22.0:
		if _spear == null:
			_end_task()
			_idle_until = _clock + 0.5
			if not _is_loaded():
				_start("rest")
			return
	match _phase:
		0:
			if not bag.has("ostep"):
				var r := _go_stash()
				if r == MOVING:
					return
				if r == FAILED or Game.stash.transfer("ostep", 1, bag) == 0:
					_end_task()
					return
			_phase = 1
			_timer = 0.0
		1:
			_hold("ostep")
			_timer -= dt
			if _timer <= 0.0:
				_timer = 1.0
				var body := _find_carcass(55.0)
				if body:
					_start("butcher")
					_target = body
					body.set_meta("tribe_claim", self)
					return
				var prey: Node3D = Game.animals.nearest(global_position, 60.0, PREY)
				if prey and Game.animals.nearest(prey.global_position, 14.0, tribe.PREDATORS) == null:
					_target = prey
					_phase = 2
					_goal = _clock + 60.0
					_clear_path()
					return
			if _spot == Vector3.ZERO or _go(_spot, 2.0, WALK) != MOVING:
				_spot = Game.world.random_land_point(Game.world.CAVE_ENTRANCE, 15.0, 65.0 if cloak or Game.winter() < 0.4 else 40.0)
		2:
			if not is_instance_valid(_target) or _target.is_dead() or _clock > _goal:
				_target = null
				_phase = 1
				_timer = 0.0
				return
			var d := _flat_distance(_target.global_position)
			var near := 13.0 if _target.species == "jelen" else 9.5
			if d < near:
				_phase = 3
				_timer = 0.75
				_swung = false
				model.play("throw")
				return
			_exertion = 0.4 if d > 26.0 else 0.1
			_go(_target.global_position, 1.0, HURRY if d > 26.0 else 1.7)
		3:
			if is_instance_valid(_target):
				_face(_target.global_position, dt * 2.0)
			_timer -= dt
			if not _swung and _timer <= 0.39:
				_swung = true
				if is_instance_valid(_target):
					_throw_spear()
			if _timer <= 0.0:
				_phase = 4
				_clear_path()
		4:
			if _spear == null:
				_phase = 1
				_timer = 0.0
				return
			if _spear.landed and _go(_spear.global_position, 1.3, HURRY) != MOVING:
				_pick_up_spear()
				_phase = 1
				_timer = 0.0

func _throw_spear() -> void:
	_sound("whoosh")
	bag.remove("ostep", 1)
	_hold("")
	_spear = Spear.new()
	get_parent().add_child(_spear)
	var from := global_position + Vector3.UP * 1.6
	var d := _flat_distance(_target.global_position)
	var moving: bool = _target is CharacterBody3D and _target.velocity.length() > 2.0
	var chance := 0.98 - d * 0.025 - (0.2 if moving else 0.0) - (0.15 if _target.species == "zajic" else 0.0)
	var lift := 2.5 if _target.pit else 0.5
	if randf() < chance:
		_spear.launch(from, _target.global_position + Vector3.UP * lift, _target, lift)
	else:
		var miss := _target.global_position + Vector3(randf_range(-1.6, 1.6), 0, randf_range(-1.6, 1.6))
		miss.y = Game.world.height_at(miss.x, miss.z) + 0.25 if Game.world else miss.y
		_spear.launch(from, miss, null)

func _spear_lands() -> void:
	var prey: Node3D = _spear._victim
	if is_instance_valid(prey) and not prey.is_dead():
		prey.take_damage(float(Items.prop("ostep", "throw_damage", 50.0)), self)
		_sound("hit")
	var p := _spear.global_position
	if Game.world:
		var pit: Node3D = Game.world.pits.at(p, 3.0)
		if pit and not pit.covered:
			_spear.global_position = pit.rim_point(global_position, SIEGE_NEAR - 1.5)
			p = _spear.global_position
		_spear.global_position.y = Game.world.height_at(p.x, p.z) + 0.35

func _clear_spear() -> void:
	if _spear:
		_spear.queue_free()
		_spear = null

func _find_carcass(reach: float) -> Node3D:
	var best: Node3D = null
	for a: Node3D in get_tree().get_nodes_in_group("animals"):
		if a.has_method("is_carcass") and a.is_carcass():
			var by = a.get_meta("tribe_claim") if a.has_meta("tribe_claim") else null
			var d := _flat_distance(a.global_position)
			if d < reach and (by == null or not is_instance_valid(by) or by == self) and Game.world and not Game.world.is_water(a.global_position.x, a.global_position.z):
				best = a
				reach = d
	return best

func _do_butcher(dt: float) -> void:
	if not is_instance_valid(_target) or not _target.is_carcass():
		_end_task()
		return
	if _phase == 0:
		_hold("ostep" if bag.has("ostep") else "")
		var r := _go(_target.global_position, 3.6 if _target.pit else 1.5, WALK)
		if r == FAILED:
			tribe.stats["failed"] += 1
			_target.set_meta("tribe_claim", tribe)
			_end_task()
		elif r == ARRIVED:
			_phase = 1
			_timer = 0.0
			_goal = 5.2
		return
	_exertion = 0.3
	_face(_target.global_position, dt)
	_goal -= dt
	_timer -= dt
	if _goal <= 0.0:
		var got: Dictionary = _target.butcher()
		for id: String in got:
			bag.add(id, int(got[id]))
		if not got.is_empty():
			Game.say("%s: „Mám maso, nesu ho domů.“" % display_name, "good")
		_start("deliver")
	elif _timer <= 0.0:
		_timer = 1.3
		_hold("klin")
		model.play("gather")

# --- moving ---

var _keep_facing := false

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func _clear_path() -> void:
	_path = PackedVector3Array()
	_path_i = 0
	_path_to = Vector3.INF
	_path_fails = 0
	_repath_at = 0.0
	_best = INF
	_stalled = 0.0

func _go(to: Vector3, stop: float, speed: float) -> int:
	var d := _flat_distance(to)
	if d <= stop:
		_clear_path()
		return ARRIVED
	var retarget := _path_to == Vector3.INF or _flat(_path_to - to).length() > maxf(1.2, d * 0.15)
	if retarget:
		if _clock < _repath_at:
			_follow_path(to, stop, speed)
			return MOVING
		_repath_at = _clock + 0.6
		_path = _route(to) if Game.world else PackedVector3Array([to])
		_path_i = 0
		_path_to = to
		_best = INF
		if _path.is_empty():
			_path_to = Vector3.INF
			_path_fails += 1
			return FAILED if _path_fails > 3 else MOVING
	return _follow_path(to, stop, speed)

## Path through the middle of the cave mouth: those going out and those coming in keep to different sides,
## and nobody scrapes along the rock beside it.
func _route(to: Vector3) -> PackedVector3Array:
	var path: PackedVector3Array = Game.world.find_path(global_position, to)
	if path.is_empty():
		return path
	var inside := _in_cave(global_position)
	var door: Vector3 = Game.world.CAVE_ENTRANCE + Vector3(-1.3 if inside else 1.3, 0, 2.2)
	var yard: float = door.z + 1.6
	for i in path.size() - 1:
		if not _in_cave(path[i]) and path[i].z < yard and absf(path[i].x) > 2.5 and absf(path[i].x) < 11.0:
			path[i] = Game.world.ground_point(path[i].x, yard)
	if inside != _in_cave(to):
		for i in path.size():
			if _in_cave(path[i]) != inside:
				if _flat(path[i] - door).length() > 1.5:
					path.insert(i, Game.world.ground_point(door.x, door.z))
				break
	var i := 0
	while i < path.size():
		var from := path[i - 1] if i > 0 else global_position
		for x: float in [-7.0, 7.0]:
			if (from.x - x) * (path[i].x - x) < 0.0:
				var z := lerpf(from.z, path[i].z, (x - from.x) / (path[i].x - from.x))
				if z < yard - 0.3 and z > -44.0 and not _in_cave(Vector3(x, 3.5, z)):
					path.insert(i, Game.world.ground_point(x, yard))
					i += 1
					break
		i += 1
	return path

func _follow_path(to: Vector3, stop: float, speed: float) -> int:
	while _path_i < _path.size() and _flat_distance(_path[_path_i]) < (0.5 if _path_i < _path.size() - 1 else 0.2):
		_path_i += 1
		_best = INF
	if _path_i >= _path.size():
		if _path.is_empty():
			return MOVING
		var close := _flat_distance(to) <= stop + 2.4
		_clear_path()
		return ARRIVED if close else FAILED
	var step := _flat(_path[_path_i] - global_position)
	if Game.world and Game.world.water_depth(global_position.x, global_position.z) > 0.3:
		speed *= 0.6
	_want = step.normalized() * speed
	if step.length() < 0.5 and not _fast:
		_want *= 0.6
	return MOVING

func _move(dt: float, real_delta: float) -> void:
	_ghost -= dt
	var gliding := _fast or _ghost > 0.0
	_update_solidity(gliding)
	if _want == Vector3.ZERO:
		_stalled = 0.0
		if gliding or (is_on_floor() and velocity.length_squared() < 0.02 and not _crowded()):
			velocity = Vector3.ZERO
			if gliding and Game.world:
				global_position.y = Game.world.height_at(global_position.x, global_position.z)
			_speed_shown = 0.0
			return
	elif not _keep_facing:
		_face(global_position + _want, dt * 1.4)
	_keep_facing = false
	if gliding:
		_glide(dt)
		return
	_watch_progress(dt)
	var want := _want
	if _sidestep > 0.0:
		_sidestep -= dt
		want = want.rotated(Vector3.UP, _side * 1.35)
	want += _separation(want)
	var v := _flat(velocity).lerp(want, 1.0 - exp(-9.0 * real_delta))
	velocity = Vector3(v.x, -0.5 if is_on_floor() else velocity.y - 18.0 * real_delta, v.z)
	move_and_slide()
	_speed_shown = _flat(get_real_velocity()).length()
	if Game.world:
		var ground: float = Game.world.height_at(global_position.x, global_position.z)
		if global_position.y < ground - 1.5:
			global_position.y = ground + 0.05
			velocity = Vector3.ZERO

func _glide(dt: float) -> void:
	var left := _want.length() * dt
	_speed_shown = _want.length() if not _fast else 0.0
	velocity = Vector3.ZERO
	if _path_i >= _path.size():
		global_position += _want * dt
	while left > 0.0 and _path_i < _path.size():
		var step := _flat(_path[_path_i] - global_position)
		var l := step.length()
		if l > left:
			global_position += step / l * left
			break
		global_position += step
		left -= l
		_path_i += 1
	if _path_i >= _path.size() and _path.size() > 0:
		_path_i = _path.size() - 1
	if Game.world:
		global_position.y = Game.world.height_at(global_position.x, global_position.z)

func _update_solidity(gliding: bool) -> void:
	var solid := not gliding and not (task == "sleep" and _phase > 0)
	if not solid:
		collision_layer = 0
	elif collision_layer == 0 and (Game.player == null or _flat_distance(Game.player.global_position) > 0.75):
		collision_layer = 2

func _crowded() -> bool:
	return Game.player != null and task != "sleep" and _seat < 0 and _flat_distance(Game.player.global_position) < 0.75

## Keeps a little distance; when somebody comes head on, both give way to their right.
func _separation(want: Vector3) -> Vector3:
	var push := Vector3.ZERO
	if task == "sleep":
		return push
	var others: Array = tribe.members.duplicate()
	if Game.player:
		others.append(Game.player)
	for o in others:
		if o == self or not is_instance_valid(o) or o.is_dead():
			continue
		var away := _flat(global_position - o.global_position)
		var d := away.length()
		var room := 1.5 if want != Vector3.ZERO else 0.8
		if d > room or absf(o.global_position.y - global_position.y) > 2.0:
			continue
		if d < 0.01:
			away = Vector3(cos(index * 2.0), 0, sin(index * 2.0))
			d = 0.01
		away /= d
		push += away * (room - d) * 1.6
		if want != Vector3.ZERO and want.normalized().dot(-away) > 0.35:
			push += want.normalized().cross(Vector3.UP) * (room - d) * 2.4
	return push.limit_length(2.0)

func _watch_progress(dt: float) -> void:
	if _want == Vector3.ZERO or _path_i >= _path.size():
		return
	var d := _flat_distance(_path[_path_i])
	if d < _best - 0.25:
		_best = d
		_stalled = 0.0
		_stuck_level = maxi(0, _stuck_level - 1) if randf() < 0.1 else _stuck_level
		return
	_stalled += dt
	if _stalled < 1.3:
		return
	_stalled = 0.0
	_best = INF
	_stuck_level += 1
	tribe.stats["unstuck"] += 1
	if _stuck_level < 3:
		_side = -_side
		_sidestep = 0.7
		_path_to = Vector3.INF
		_repath_at = 0.0
	else:
		_stuck_level = 0
		_ghost = 1.6
		tribe.stats["ghost"] += 1

func _face(at: Vector3, dt: float) -> void:
	var dir := at - global_position
	if Vector2(dir.x, dir.z).length_squared() < 0.0004:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * dt))

# --- looks and sounds ---

func _hold(id: String) -> void:
	if (id == "drevo" or id == "klacek") and task in ["deliver", "gather"]:
		id = ""
	if model.held != id:
		model.hold(id)

func _present(delta: float) -> void:
	model.set_motion(_speed_shown, true)
	model.set_cloak(cloak)
	var lift: float = 0.1 if model.action == "sleep" else tribe.log_height(global_position)
	model.position.y = lerpf(model.position.y, lift, 1.0 - exp(-14.0 * delta))
	_show_bundle()

## Wood is carried across the shoulders and put on the ground next to the work.
func _show_bundle() -> void:
	var sticks := mini(bag.count("klacek"), 7)
	var logs := mini(bag.count("drevo"), 4)
	var key := "%d/%d" % [sticks, logs]
	if key != _shown_load:
		_shown_load = key
		if _bundle:
			_bundle.queue_free()
		_bundle = null
		if sticks + logs > 0:
			_bundle = Node3D.new()
			add_child(_bundle)
			for i in logs + sticks:
				var piece: Node3D = Tool.build("drevo" if i < logs else "klacek")
				_bundle.add_child(piece)
				var a := i * 2.4
				var r := 0.0 if i == 0 else (0.075 if i < 5 else 0.12)
				piece.position = Vector3(0.05 * sin(i * 5.0), cos(a) * r, sin(a) * r)
				piece.rotation = Vector3(i * 1.1, 0.06 * sin(i * 3.0), PI * 0.5 + 0.05 * cos(i * 7.0))
	if _bundle == null:
		return
	var down: bool = model.action in ["gather", "chop", "warm", "drink", "sleep"]
	var at := Vector3(0.75, 0.12, 0.35) if down else Vector3(0.0, 1.4 if not female else 1.31, 0.2)
	_bundle.position = at
	_bundle.rotation.y = 1.2 if down else 0.0

func _sound(sound: String, db := 0.0) -> void:
	if Game.audio and is_inside_tree() and not _fast:
		Game.audio.play(sound, global_position + Vector3.UP, db)

func _on_footstep() -> void:
	if Game.player and _flat_distance(Game.player.global_position) < 14.0:
		_sound("step", -13.0)
