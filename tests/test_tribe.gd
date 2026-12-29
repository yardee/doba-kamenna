extends Node
## Long run of the real game: godot --headless --fixed-fps 60 --path . tests/test_tribe.tscn -- days=3 scale=1 [day=1] [jobs=drevo,ohen,sber,lov] [stash=sekera:1,ostep:2] [noanimals] [seed=1]

var opt := {"days": "2", "scale": "1", "day": "1", "jobs": "", "stash": "", "seed": "1"}
var main: Node3D
var log_at := 0.0
var end_day := 0
var fire_out := 0.0
var emptiest := 9999.0
var total := 0.0
var spent := {}
var still := {}
var worst_still := {}
var messages := {}
var t0 := 0
var seen_stuck := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	seed(int(opt["seed"]))
	Game.reset()
	Game.day = int(opt["day"])
	Game.pending = "new"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	Game.message.connect(func(t: String, k: String) -> void:
		messages[t] = int(messages.get(t, 0)) + 1
		if opt.has("talk"):
			print("   [%d %05.2f] %s: %s" % [Game.day, Game.hour, k, t]))
	if opt.has("noanimals") and Game.animals:
		Game.animals.queue_free()
		Game.animals = null
	if opt["jobs"] != "":
		var jobs: PackedStringArray = opt["jobs"].split(",")
		for i in 4:
			Game.tribe.members[i].set_job(jobs[i])
	if opt["stash"] != "":
		for e: String in opt["stash"].split(","):
			Game.stash.add(e.split(":")[0], int(e.split(":")[1]))
	end_day = Game.day + int(opt["days"])
	log_at = Game.tribe.now()
	t0 = Time.get_ticks_msec()

func _process(_d: float) -> void:
	if Game.state != "playing" and Game.state != "dead":
		Game.hud.close_menus()

func _physics_process(delta: float) -> void:
	Game.time_scale = float(opt["scale"])
	var dt := delta * Game.time_scale
	total += dt
	if Game.player:
		var v = Game.player.vitals
		v.food = 90.0
		v.water = 90.0
		v.warmth = 90.0
		v.health = 100.0
	if not Game.fire.is_lit():
		fire_out += dt
	emptiest = minf(emptiest, Game.fire.fuel)
	var tries: int = Game.tribe.stats["unstuck"]
	if tries != seen_stuck:
		seen_stuck = tries
		for m in Game.tribe.members:
			if m._sidestep > 0.65 or m._ghost > 1.5:
				print("   stuck %s %s at %s wp %s" % [m.display_name, m.task, m.global_position, m._path_to])
	for m in Game.tribe.members:
		if m.is_dead():
			continue
		var key: String = m.display_name
		if not spent.has(key):
			spent[key] = {}
			still[key] = [m.global_position, 0.0]
			worst_still[key] = [0.0, "", Vector3.ZERO]
		spent[key][m.task] = float(spent[key].get(m.task, 0.0)) + dt
		var travelling: bool = m._want != Vector3.ZERO and m.task != "sleep"
		if m.global_position.distance_to(still[key][0]) > 0.5 or not travelling:
			still[key] = [m.global_position, 0.0]
		else:
			still[key][1] += dt
			if still[key][1] > worst_still[key][0]:
				worst_still[key] = [still[key][1], m.task, m.global_position]
	if Game.tribe.now() >= log_at:
		log_at += Game.DAY_SECONDS / 4.0
		_report()
	if Game.day >= end_day or Game.tribe.alive_count() == 0:
		_finish()

func _report() -> void:
	var people := ""
	for m in Game.tribe.members:
		var v = m.vitals
		people += "  %s[%s] h%d f%d w%d t%d %s" % [m.display_name, m.job, v.health, v.food, v.water, v.warmth, m.task if not v.dead else "DEAD " + v.last_cause]
	print("[%d ms] day %d %05.2f fire %d stash %s\n     %s" % [Time.get_ticks_msec() - t0, Game.day, Game.hour, Game.fire.fuel, str(Game.stash.items), people])

func _finish() -> void:
	set_physics_process(false)
	_report()
	print("game s %.0f, real s %.1f, fire out %.0f s, lowest fuel %.0f, tribe stats %s" % [total, (Time.get_ticks_msec() - t0) / 1000.0, fire_out, emptiest, Game.tribe.stats])
	for k in spent:
		var line := ""
		for t in spent[k]:
			line += "%s %d%%  " % [t if t != "" else "idle", roundi(100.0 * spent[k][t] / total)]
		print(k, ": ", line, " longest standstill while walking %.1f s in %s at %s" % worst_still[k])
	print("messages: ", messages)
	get_tree().quit()
