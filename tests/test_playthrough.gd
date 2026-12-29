extends SceneTree
## A bot that plays the real game from day 1 to spring without cheats: it walks, looks, presses keys and clicks menus.
## godot --headless --fixed-fps 60 --path . -s tests/test_playthrough.gd -- strategy=competent seed=1
## strategy: competent, casual, neglectful, idle, loner. Other options: days=15, saves=1 (save + continue on the way), log=1 (all messages).
## stage=night|spot|fight|fish|stash|shore runs the staged measurements instead. Every result line starts with "PT ".
## The save file is backed up and restored; to run several at once give each its own HOME.
const Items = preload("res://scripts/core/items.gd")
const Crafting = preload("res://scripts/core/crafting.gd")

const HUNTING := ["circle", "charge", "stalk", "attack", "windup", "recover", "warn"]
const CLICK := 18
const SAVE_AT := [1.6, 2.95, 4.5, 6.9, 8.4, 11.6, 14.2]

var opt := {"strategy": "competent", "seed": "1", "days": "15", "saves": "0", "log": "0", "stage": ""}
var game: Node
var player: Node3D
var world: Node3D
var over := false
var won := false
var mode := "idle"
var spent := {}
var totals := {}
var counts := {}
var wounds := {}
var fights: Array = []
var tribe_deaths: Array = []
var fire_out: Array = []
var problems := {}
var lowest := {}
var saves_done := 0
var jobs_given := false
var run_mode := false
## Ticks between two looks at the enemy; 0 fights without a human delay and side steps every lunge.
var clumsy := 0
var _skip := {}
var _busy_until := {}
var _backup := ""
var _had_backup := false
var _loading := false

func _initialize() -> void:
	await process_frame
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	game = root.get_node("Game")
	_had_backup = game.has_save()
	if _had_backup:
		_backup = FileAccess.get_file_as_string("user://save.json")
	seed(int(opt["seed"]))
	game.message.connect(_on_message)
	game.winter_survived.connect(func() -> void: note("winter_survived", {"alive": game.tribe.alive_count()}))
	game.day_started.connect(_on_day)
	game.new_game()
	await _adopt()
	clumsy = int(opt.get("clumsy", "0"))
	if opt["stage"] == "fight":
		await _staged_fight()
	elif opt["stage"] == "stash":
		await _staged_stash()
	elif opt["stage"] == "shore":
		await _staged_shore()
	elif opt["stage"] == "fish":
		await _staged_fishing()
	elif opt["stage"] != "":
		await _staged()
	else:
		await _play()
		_day_line("end")
		note("result", {"strategy": opt["strategy"], "seed": int(opt["seed"]), "won": won, "dead": player.is_dead(), "cause": player.vitals.last_cause if player.is_dead() else "",
			"day": game.day, "hour": snappedf(game.hour, 0.1), "alive": game.tribe.alive_count(), "tribe_deaths": tribe_deaths, "fire_out": fire_out, "wounds": wounds,
			"counts": counts, "seconds": rounded(totals), "stats": game.stats, "problems": problems, "fights": fights.size()})
	_restore()
	quit(0)

func _restore() -> void:
	if _had_backup:
		FileAccess.open("user://save.json", FileAccess.WRITE).store_string(_backup)
	else:
		game.delete_save()

func _adopt() -> void:
	while game.player == null or not is_instance_valid(game.player) or game.state != "playing" or not game.player.is_inside_tree():
		await process_frame
	player = game.player
	world = game.world
	player.damaged.connect(func(amount: float) -> void:
		var c: String = player.vitals.last_cause
		wounds[c] = snappedf(wounds.get(c, 0.0) + amount, 0.1))
	game.fire.went_out.connect(func() -> void: fire_out.append(when()))
	for i in 30:
		await physics_frame

# --- records -----------------------------------------------------------------

func when() -> String:
	return "%d/%04.1f" % [game.day, game.hour]

func note(what: String, d := {}) -> void:
	d["t"] = when()
	print("PT ", what, " ", JSON.stringify(d))

func rounded(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = roundi(d[k])
	return out

func count(key: String, n := 1) -> void:
	counts[key] = int(counts.get(key, 0)) + n

func trouble(key: String) -> void:
	problems[key] = int(problems.get(key, 0)) + 1

func _on_message(text: String, kind: String) -> void:
	count("msg_" + kind)
	if opt["log"] == "1":
		print("   ", when(), " ", text)
	if text.contains("je po smrti") or text.contains("zemřel"):
		tribe_deaths.append(when() + " " + text)

func _on_day(_d: int) -> void:
	if not _loading:
		_day_line("day")

func _day_line(what: String) -> void:
	var s = game.stash
	var tv := []
	for m in game.tribe.members:
		if is_instance_valid(m) and not m.is_dead():
			tv.append("%s:%s h%d f%d w%d t%d%s" % [m.display_name, m.job, m.vitals.health, m.vitals.food, m.vitals.water, m.vitals.warmth, " plast" if m.cloak else ""])
	var v = player.vitals
	note(what, {"me": "h%d f%d w%d t%d" % [v.health, v.food, v.water, v.warmth], "low": rounded(lowest), "fire": roundi(game.fire.fuel), "food": roundi(game.tribe.food_points()),
		"fuel": roundi(game.tribe.fuel_seconds()), "stash": s.items.duplicate(), "bag": player.inventory.items.duplicate(), "tribe": tv, "spent": rounded(spent), "worn": player.worn})
	spent = {}
	lowest = {}

## One physics tick. False when the game is over for the player.
func tick() -> bool:
	await physics_frame
	if over:
		return false
	var dt: float = game.time_scale / 60.0
	if game.state == "playing" or game.state == "menu":
		var m := "sleep" if player.sleeping else mode
		spent[m] = spent.get(m, 0.0) + dt
		totals[m] = totals.get(m, 0.0) + dt
	for k: String in ["health", "food", "water", "warmth"]:
		lowest[k] = minf(lowest.get(k, 100.0), player.vitals.get(k))
	if player.is_dead() or game.state == "dead":
		over = true
	if game.state == "paused" and game.hud._screen and game.hud._screen.get("won"):
		won = true
		note("ending", {"screen": "won", "alive": game.tribe.alive_count()})
		game.hud.finish_celebration()
		over = true
	return not over

func ticks(n: int) -> bool:
	for i in n:
		if not await tick():
			return false
	return true

# --- hands and eyes ------------------------------------------------------------

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func mouse(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)

func press(code: Key) -> void:
	key(code, true)
	await ticks(3)
	key(code, false)
	await ticks(3)

func click(n := 4) -> void:
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(n)
	mouse(MOUSE_BUTTON_LEFT, false)

func release() -> void:
	for k: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]:
		key(k, false)

func aim(p: Vector3) -> void:
	var to: Vector3 = p - player.view.camera.global_position
	player.view.yaw = atan2(-to.x, -to.z)
	player.view.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.1, 0.9)

func flat(p: Vector3) -> float:
	return Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()

func home() -> Vector3:
	return world.FIRE_POS + Vector3(1.2, 0, 1.9)

func at_home() -> bool:
	return flat(world.FIRE_POS) < 7.5

func safe_here() -> bool:
	return game.fire.is_lit() and flat(world.FIRE_POS) < 12.0

func danger() -> Node3D:
	if safe_here():
		return null
	var best: Node3D
	var best_d := 32.0
	for a: Node3D in game.animals.living:
		if a.target == player and a.state in HUNTING and flat(a.global_position) < best_d:
			best = a
			best_d = flat(a.global_position)
	return best

## Steers along find_path. "ok", "danger", "stuck", "nopath", "moved" or "over".
func walk(to: Vector3, stop := 1.0, run := false, guard := true, follow: Node3D = null) -> String:
	var path: PackedVector3Array = world.find_path(player.global_position, to)
	if path.is_empty():
		trouble("nopath")
		return "nopath"
	var i := 0
	var best := INF
	var stalled := 0
	var stuck := 0
	var side := 0
	var t := 0
	var sprinting := false
	key(KEY_W, true)
	while true:
		if not await tick():
			release()
			return "over"
		t += 1
		if guard and t % 10 == 0 and danger():
			release()
			return "danger"
		if follow and t % 45 == 0:
			if not is_instance_valid(follow) or follow.global_position.distance_to(to) > 3.0:
				release()
				return "moved"
		if flat(to) <= stop:
			release()
			return "ok"
		while i < path.size() and flat(path[i]) < 0.7:
			i += 1
			best = INF
		var goal: Vector3 = path[i] if i < path.size() else to
		var d := flat(goal)
		if i >= path.size() and (d < 0.25 or stalled > 40):
			release()
			return "ok" if flat(to) < stop + 1.6 else "stuck"
		var dir := goal - player.global_position
		player.view.yaw = lerp_angle(player.view.yaw, atan2(-dir.x, -dir.z), 0.25)
		player.view.pitch = -0.15
		var fast: bool = run and player.vitals.stamina > (12.0 if sprinting else 60.0)
		if fast != sprinting:
			sprinting = fast
			key(KEY_SHIFT, fast)
		if side > 0:
			side -= 1
			if side == 0:
				key(KEY_A, false)
				key(KEY_D, false)
				path = world.find_path(player.global_position, to)
				i = 0
				best = INF
		if d < best - 0.12:
			best = d
			stalled = 0
		else:
			stalled += 1
			if stalled > 70:
				stalled = 0
				stuck += 1
				if stuck > 5:
					trouble("stuck")
					var touching := []
					for c in player.get_slide_collision_count():
						var body: Node3D = player.get_slide_collision(c).get_collider()
						if absf(player.get_slide_collision(c).get_normal().y) < 0.7:
							touching.append("%s %s" % [body.display_name if body.is_in_group("tribe") else body.get_parent().name + "/" + body.name, body.global_position.snappedf(0.1)])
					note("stuck", {"at": str(player.global_position.snappedf(0.1)), "to": str(to.snappedf(0.1)), "touching": touching})
					release()
					return "stuck"
				key(KEY_SPACE, true)
				key(KEY_A if stuck % 2 == 0 else KEY_D, true)
				side = 35
				await tick()
				key(KEY_SPACE, false)
	return "over"

## Looks at a thing and uses E on it, holding as long as it takes.
func use(n: Node3D) -> bool:
	for tries in 14:
		if not is_instance_valid(n):
			return false
		aim(n.global_position + Vector3.UP * 0.3)
		if not await ticks(7):
			return false
		if is_instance_valid(n) and player.look_target() == n:
			break
		if tries == 6 and is_instance_valid(n):
			await walk(n.global_position, 0.9, false, false)
		if tries == 13:
			trouble("cannot_target")
			return false
	key(KEY_E, true)
	await ticks(4)
	var limit := 480
	while not over and is_instance_valid(player._hold_target) and limit > 0:
		limit -= 1
		if limit % 10 == 0 and danger():
			break
		await tick()
	var done: bool = player._hold_target == null
	key(KEY_E, false)
	await ticks(3)
	return done and not over

func go_use(n: Node3D, stop := 1.3) -> bool:
	var r := await walk(n.global_position, stop)
	return r == "ok" and is_instance_valid(n) and await use(n)

func screen() -> Control:
	return game.hud._screen

func open_menu(n: Node3D, stop := 1.9) -> bool:
	for i in 3:
		if not await go_use(n, stop):
			return false
		if game.hud.is_menu_open():
			await ticks(CLICK)
			return true
	trouble("menu_not_open")
	return false

func close_menu() -> void:
	if game.hud.is_menu_open() and not over:
		await press(KEY_ESCAPE)
		await ticks(8)

func stash_node() -> Node3D:
	for n: Node3D in get_nodes_in_group("interactable"):
		if n.has_method("refresh") and n.get_prompt(player) == "Zásoby tlupy":
			return n
	return null

# --- chores --------------------------------------------------------------------

func have(id: String) -> int:
	return player.inventory.count(id) + game.stash.count(id)

func deposit(keep := {}) -> void:
	mode = "home"
	if await open_menu(stash_node(), 2.1):
		screen()._dump()
		await ticks(CLICK)
		for id: String in player.inventory.items.keys():
			var extra: int = player.inventory.count(id) - int(keep.get(id, 0))
			if keep.has(id) and extra > 0 and Items.prop(id, "tool", false) or id == "plast" and extra > 1:
				screen()._move(player.inventory, game.stash, id, extra if id != "plast" else extra - 1)
				await ticks(CLICK)
		await close_menu()

func take(id: String, n: int) -> bool:
	if game.stash.count(id) == 0:
		return false
	if not await open_menu(stash_node(), 2.1):
		return false
	screen()._move(game.stash, player.inventory, id, n)
	await ticks(CLICK)
	await close_menu()
	return player.inventory.has(id)

func craft(id: String) -> bool:
	mode = "craft"
	if not Crafting.can_craft(id, [player.inventory]) and not at_home():
		if await walk(home(), 1.2) != "ok":
			return false
	await press(KEY_TAB)
	if screen() == null or not screen().has_method("_craft"):
		trouble("no_bag_menu")
		return false
	await ticks(CLICK * 2)
	var before: int = game.stats["crafted"]
	screen()._craft(id)
	await ticks(CLICK)
	await press(KEY_TAB)
	await ticks(8)
	var ok: bool = int(game.stats["crafted"]) > before
	if ok:
		count("craft_" + id)
	return ok

func feed_fire(goal: float) -> bool:
	mode = "fire"
	if not game.fire.is_lit():
		if not game.fire.can_relight([player.inventory, game.stash]):
			return false
		if await walk(home(), 1.0) != "ok" or not await use(game.fire):
			return false
		count("relit")
	if not await open_menu(game.fire, 2.1):
		return false
	var guard := 40
	while not over and game.fire.fuel < goal and guard > 0 and game.hud.is_menu_open():
		guard -= 1
		var id := "drevo" if have("drevo") > 0 and goal - game.fire.fuel > 50.0 else "klacek"
		if have(id) == 0:
			id = "drevo" if have("drevo") > 0 else ""
		if id == "":
			break
		screen()._feed(id, 1)
		await ticks(CLICK)
	count("fed")
	await close_menu()
	return true

func cook_all() -> void:
	mode = "food"
	if not await open_menu(game.fire, 2.1):
		return
	for id: String in ["maso", "ryba"]:
		if have(id) > 0 and game.hud.is_menu_open():
			screen()._cook(id, have(id))
			await ticks(CLICK)
	count("cooked")
	await close_menu()

func drink() -> void:
	mode = "water"
	var shore: Vector3 = world.nearest_shore(player.global_position)
	if at_home():
		shore = world.nearest_shore(world.CAVE_ENTRANCE + Vector3(0, 0, 25))
	if await walk(shore, 0.8, run_mode) != "ok":
		return
	count("drinks")
	for i in 7:
		if player.vitals.water > 82.0 or danger() or over:
			return
		if player.current_prompt != "Napít se z řeky":
			for k in 12:
				aim(player.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 12.0) * 2.0 + Vector3.DOWN * 0.5)
				await ticks(7)
				if player.current_prompt == "Napít se z řeky":
					break
		if player.current_prompt != "Napít se z řeky":
			await walk(shore, 0.2)
			if i > 3:
				trouble("cannot_drink")
				if int(problems["cannot_drink"]) == 1:
					note("cannot_drink", {"at": str(player.global_position.snappedf(0.1)), "shore": str(shore.snappedf(0.1)), "prompt": player.current_prompt, "swimming": player.swimming, "action": player.model.action})
				return
			continue
		await press(KEY_E)
		var wait := 0
		while player.model.action == "drink" and wait < 240 and not over:
			wait += 1
			await tick()

func edible(inv) -> String:
	for id: String in ["maso_pecene", "ryba_pecena", "bobule"]:
		if inv.has(id):
			return id
	return ""

func eat_from_bag(goal := 85.0) -> void:
	mode = "food"
	for i in 14:
		if over or player.vitals.food >= goal or edible(player.inventory) == "" or danger():
			return
		await press(KEY_Q)
		count("meals")
		await ticks(20)
		while player._meal > 0.0 and not over:
			await tick()

## Eats, first from the bag, then from the stash, then cooks, then picks berries, then hunts.
func get_food() -> void:
	mode = "food"
	if edible(player.inventory) != "":
		await eat_from_bag()
		return
	if have("maso") + have("ryba") > 0 and game.fire.is_lit():
		await cook_all()
		await eat_from_bag()
		return
	var id := edible(game.stash)
	if id != "":
		await take(id, 12 if id == "bobule" else 2)
		await eat_from_bag()
		return
	if game.winter() < 0.5 and await gather("bush", 80.0):
		await eat_from_bag()
		return
	if await hunt() or await fish():
		return
	mode = "food"
	await ticks(60)

func gather(kind: String, reach := 70.0) -> bool:
	var r: Node3D = null
	var best := reach
	for n: Node3D in world.by_kind.get(kind, []):
		if n.is_depleted() or not n.reachable or is_instance_valid(n.claimed_by) or _skip.get(n, 0.0) > stamp():
			continue
		var d := flat(n.global_position)
		if d < best:
			best = d
			r = n
	if r == null:
		return false
	if kind == "tree":
		return await chop(r)
	var got := await go_use(r, 1.2)
	if not got and not over and not danger():
		_skip[r] = stamp() + 200.0
	count("pick_" + kind)
	return got

func chop(tree: Node3D) -> bool:
	if await walk(tree.global_position, 1.7) != "ok":
		_skip[tree] = stamp() + 200.0
		return false
	await wield("sekera")
	for i in 9:
		if over or danger() or tree.is_depleted() or not player.inventory.has("sekera"):
			break
		aim(tree.global_position + Vector3.UP)
		await ticks(3)
		await click()
		await ticks(8)
		while player._swing != "" and not over:
			await tick()
		while player.vitals.stamina < 12.0 and not over:
			await tick()
	count("trees")
	await ticks(20)
	return tree.is_depleted()

func wield(id: String) -> void:
	var slot: int = player.hotbar.find(id)
	if slot >= 0 and player.equipped != id:
		await press([KEY_1, KEY_2, KEY_3, KEY_4, KEY_5][slot])

func stamp() -> float:
	return (game.day * 24.0 + game.hour) * 20.0

func pick_loose() -> void:
	for n: Node3D in get_nodes_in_group("loose"):
		if is_instance_valid(n) and flat(n.global_position) < 45.0 and not over and _skip.get(n, 0.0) < stamp():
			if n.get("state") != null and n.state in [0, 2]:
				await ticks(90)
			if is_instance_valid(n) and not await go_use(n, 1.2) and is_instance_valid(n):
				_skip[n] = stamp() + 60.0
			if danger():
				return

func has_blade() -> bool:
	return player.inventory.has("klin")

func hunt(reach := 95.0) -> bool:
	if not player.inventory.has("ostep") or not has_blade():
		return false
	mode = "hunt"
	for c: Node3D in game.animals.carcasses:
		if is_instance_valid(c) and c.is_carcass() and flat(c.global_position) < 40.0 and not c.loot.is_empty() and not c.spoiled and world.water_depth(c.global_position.x, c.global_position.z) < 0.5 and _skip.get(c, 0.0) < stamp():
			if await go_use(c, 1.5):
				count("skinned")
				return true
			_skip[c] = stamp() + 100.0
			return false
	var prey: Node3D
	var best := reach
	for a: Node3D in game.animals.living:
		if not a.species in ["jelen", "zajic"] or _skip.get(a, 0.0) > stamp():
			continue
		var d := flat(a.global_position) + (25.0 if a.species == "zajic" else 0.0)
		if d < best and game.animals.nearest(a.global_position, 28.0, ["vlk", "medved", "lev"] as Array[String]) == null:
			best = d
			prey = a
	if prey == null:
		return false
	count("hunts")
	await wield("ostep")
	var until := stamp() + 55.0
	while stamp() < until and not over and is_instance_valid(prey) and not prey.is_dead():
		if danger():
			mouse(MOUSE_BUTTON_RIGHT, false)
			return false
		if not player.inventory.has("ostep"):
			await pick_loose()
			mode = "hunt"
			if not player.inventory.has("ostep"):
				break
			await wield("ostep")
		var d := flat(prey.global_position)
		if d > (14.0 if prey.species == "jelen" else 10.0) or player.vitals.stamina < 15.0:
			var r := await walk(prey.global_position, 13.0 if prey.species == "jelen" else 9.0, d > 40.0, true, prey)
			if r in ["danger", "over", "nopath", "stuck"]:
				break
			continue
		mouse(MOUSE_BUTTON_RIGHT, true)
		await ticks(18)
		if not is_instance_valid(prey) or over:
			break
		d = player.global_position.distance_to(prey.global_position)
		aim(prey.global_position + prey.velocity * (0.36 + d / 26.0) + Vector3.UP * ((0.8 if prey.species == "jelen" else 0.2) + maxf(0.0, d - 12.0) * 0.12))
		await ticks(2)
		await click()
		count("throws")
		await ticks(45)
		mouse(MOUSE_BUTTON_RIGHT, false)
	mouse(MOUSE_BUTTON_RIGHT, false)
	await pick_loose()
	mode = "hunt"
	if is_instance_valid(prey) and prey.is_dead() and not over:
		count("kills_" + prey.species)
		if flat(prey.global_position) < 90.0 and prey.is_carcass() and await go_use(prey, 1.4):
			count("skinned")
			return true
	elif is_instance_valid(prey):
		_skip[prey] = stamp() + 60.0
	return false

func fish() -> bool:
	var tool_id := "harpuna" if player.inventory.has("harpuna") else ("ostep" if player.inventory.has("ostep") else "")
	if tool_id == "":
		return false
	mode = "fish"
	var target: Node3D
	var best := INF
	for f: Node3D in get_nodes_in_group("fish"):
		if f.is_available():
			var s: Vector3 = world.nearest_shore(f.global_position)
			var d := flat(s) + 8.0 * s.distance_to(f.global_position)
			if d < best and d < 110.0:
				best = d
				target = f
	if target == null:
		return false
	if await walk(world.nearest_shore(target.global_position), 0.6) != "ok":
		return false
	await wield(tool_id)
	var before := int(game.stats["fish"])
	for i in 20:
		if over or danger() or not player.inventory.has(tool_id):
			return false
		var near: Node3D
		for f: Node3D in get_nodes_in_group("fish"):
			if f.is_available() and flat(f.global_position) < 3.2:
				near = f
		if near == null:
			await ticks(40)
			continue
		aim(near.global_position)
		await ticks(8)
		aim(near.global_position)
		await click()
		count("stabs")
		await ticks(55)
		if int(game.stats["fish"]) > before:
			return true
	return int(game.stats["fish"]) > before

func assign(member: Node3D, job: String) -> bool:
	mode = "tribe"
	if member.is_dead() or member.job == job:
		return true
	if not await open_menu(member, 1.7):
		return false
	if screen() and screen().has_method("_assign"):
		screen()._assign(job)
		count("jobs")
		await ticks(CLICK)
		return true
	await close_menu()
	return false

func sleep() -> void:
	mode = "home"
	if not game.fire.is_lit():
		return
	if not await open_menu(game.fire, 2.1):
		return
	var why: String = game.hud.sleep_blocker()
	if why != "":
		count("sleep_refused")
		await close_menu()
		await ticks(120)
		return
	game.hud.start_sleep()
	count("nights")
	while not over and game.hud.is_sleeping():
		await tick()
	if game.hour > 6.5 or game.hour < 5.5:
		count("woken")
	await ticks(60)

func defend() -> void:
	var foe := danger()
	if foe == null:
		return
	mode = "defend"
	var start := stamp()
	var hp: float = player.vitals.health
	var species: String = foe.species
	var how := "run"
	var armed: bool = player.inventory.has("ostep") or player.inventory.has("sekera")
	if foe.species == "medved" and foe.state == "warn":
		how = "back off"
		var away: Vector3 = (player.global_position - foe.global_position).slide(Vector3.UP).normalized()
		await walk(world.random_land_point(player.global_position + away * 26.0, 0, 6), 2.0, false, false)
	elif armed and not game.fire.is_lit():
		how = "fight"
		await fight()
	elif flat(world.FIRE_POS) < 45.0 or not armed:
		await walk(home(), 1.5, true, false)
	elif armed and (species in ["vlk", "divocak", "lev"] or flat(foe.global_position) < 6.0):
		how = "fight"
		await fight()
	else:
		await walk(home(), 1.5, true, false)
	fights.append(species)
	count("met_" + species)
	note("defend", {"species": species, "how": how, "from": roundi(hp), "to": roundi(player.vitals.health), "seconds": roundi(stamp() - start), "dead": player.is_dead(), "at_home": roundi(flat(world.FIRE_POS))})

func fight() -> void:
	await wield("ostep" if player.inventory.has("ostep") else "sekera")
	var reach := 3.0 if player.equipped == "ostep" else 2.1
	var quiet := 0
	for t in 60 * 70:
		if not await tick() or quiet > 90:
			break
		var foe := danger()
		if foe == null:
			quiet += 1
			release()
			continue
		quiet = 0
		var d := flat(foe.global_position)
		if clumsy == 0 or t % clumsy == 0:
			aim(foe.global_position + Vector3.UP * 0.5)
		var lunging: bool = clumsy == 0 and foe.state in ["attack", "windup"] and d < 5.0
		key(KEY_D, lunging)
		key(KEY_S, not lunging and d < 1.8)
		if d < reach and player._swing == "" and player.vitals.stamina > 8.0 and (clumsy == 0 or t % clumsy == clumsy - 1):
			await click(2)
		if player.vitals.health < 30.0 and game.fire.is_lit() and flat(world.FIRE_POS) < 90.0:
			release()
			await walk(home(), 1.5, true, false)
			break
	release()

# --- strategies ------------------------------------------------------------------

func _play() -> void:
	note("start", {"strategy": opt["strategy"], "seed": int(opt["seed"])})
	while not over and game.day <= int(opt["days"]):
		if opt["saves"] == "1" and saves_done < SAVE_AT.size() and game.day + game.hour / 24.0 >= SAVE_AT[saves_done]:
			saves_done += 1
			await _save_and_continue()
		if danger():
			await defend()
			continue
		if game.hud.is_menu_open():
			await close_menu()
		match opt["strategy"]:
			"competent": await _competent()
			"casual": await _casual()
			"neglectful": await _neglectful()
			"idle": await _idle()
			"loner": await _loner()
		mode = "idle"
		if not await tick():
			break
	release()
	if player.is_dead():
		await create_timer(4.0).timeout

func _needs(water_at: float, food_at: float, warmth_at: float) -> bool:
	var v = player.vitals
	if v.water < water_at:
		await drink()
		return true
	if v.warmth < warmth_at and game.fire.is_lit():
		mode = "warm"
		if not at_home():
			await walk(home(), 1.2, true)
		while v.warmth < 85.0 and not over and game.fire.is_lit() and v.water > 15.0 and v.food > 10.0 and not danger():
			await tick()
		return true
	if v.food < food_at:
		await get_food()
		return true
	return false

func _member(n: String) -> Node3D:
	for m: Node3D in game.tribe.members:
		if is_instance_valid(m) and m.display_name == n and not m.is_dead():
			return m
	return null

func _tribe_cloaks() -> int:
	var n := 0
	for m in game.tribe.members:
		if is_instance_valid(m) and not m.is_dead() and m.cloak:
			n += 1
	return n

func _spears_out() -> int:
	var n := 0
	for m in game.tribe.members:
		if is_instance_valid(m) and not m.is_dead():
			n += m.bag.count("ostep") + (1 if m._spear else 0)
	return n

func _axes_out() -> int:
	var n := 0
	for m in game.tribe.members:
		if is_instance_valid(m) and not m.is_dead():
			n += m.bag.count("sekera")
	return n

## What a planning player still wants to make, first things first: [id, enough].
func _plan() -> String:
	var alive: int = game.tribe.alive_count()
	if have("sekera") + _axes_out() < 1:
		return "sekera"
	if have("klin") < 1:
		return "klin"
	if have("ostep") + _spears_out() < 2:
		return "ostep"
	if have("plast") + _tribe_cloaks() < 1 and have("kuze") >= 3:
		return "plast"
	if have("klin") < 2:
		return "klin"
	if have("ostep") + _spears_out() < 3:
		return "ostep"
	if have("harpuna") < 1 and have("kost") >= 2:
		return "harpuna"
	if have("plast") + _tribe_cloaks() < alive + 1 and have("kuze") >= 3:
		return "plast"
	if game.day >= 2 and have("pochoden") < 1:
		return "pochoden"
	if have("sekera") + _axes_out() < 2:
		return "sekera"
	return ""

const SOURCE := {"klacek": "deadwood", "pazourek": "flint", "kamen": "rock", "vlakno": "reed"}

func _make(id: String) -> bool:
	if Crafting.can_craft(id, [player.inventory, game.stash]):
		if not await craft(id):
			return false
		if id in ["ostep", "sekera", "klin"] and player.inventory.count(id) > 1 or id == "sekera" or id == "plast" and player.inventory.count(id) > 1:
			await deposit({"ostep": 1, "klin": 1, "harpuna": 1, "sekera": 0, "pochoden": 1})
		return true
	mode = "gather"
	var parts: Dictionary = Items.recipe(id)["in"]
	for part: String in parts:
		if have(part) < int(parts[part]) and SOURCE.has(part):
			return await gather(SOURCE[part], 90.0)
	return false

func _evening() -> bool:
	if game.hour > 18.6 or game.hour < 5.0:
		if player.vitals.water < 60.0 and game.hour > 12.0 and game.hour < 20.0:
			await drink()
			return true
		if not at_home():
			mode = "home"
			await walk(home(), 1.2, true)
			return true
		if player.vitals.food < 70.0 and (edible(player.inventory) != "" or edible(game.stash) != ""):
			await get_food()
			return true
		if game.fire.fuel < 480.0 and have("klacek") + have("drevo") > 0:
			await feed_fire(560.0)
			return true
		if game.fire.is_lit():
			await sleep()
			return true
		if await feed_fire(300.0):
			return true
	return false

func _competent() -> void:
	run_mode = true
	if not jobs_given:
		jobs_given = true
		await assign(_member("Kel"), "ryby")
		return
	var cold := 55.0 if player.worn != "plast" else 40.0
	if await _needs(45.0, 50.0, cold):
		return
	if await _evening():
		return
	if game.fire.fuel < 170.0 and have("klacek") + have("drevo") > 1:
		await feed_fire(420.0)
		return
	if player.inventory.weight() > 21.0:
		if await walk(home(), 1.2) == "ok":
			await deposit({"ostep": 1, "klin": 1, "harpuna": 1, "sekera": 0, "pochoden": 1})
		return
	if player.inventory.count("ostep") == 0 and game.stash.has("ostep") and await take("ostep", 1):
		return
	if not has_blade() and game.stash.has("klin") and await take("klin", 1):
		return
	var kel := _member("Kel")
	if kel and kel.job == "ryby" and game.stash.has("ostep") and at_home() and game.day < 7:
		await assign(kel, "lov")
		return
	if at_home() and have("maso") + have("ryba") > 0 and game.fire.is_lit():
		await cook_all()
		return
	var next := _plan()
	if next != "" and _busy_until.get(next, 0.0) < stamp():
		if await _make(next):
			return
		_busy_until[next] = stamp() + 40.0
	var points: float = game.tribe.food_points()
	var fuel: float = game.tribe.fuel_seconds()
	var hides: bool = have("plast") + _tribe_cloaks() < game.tribe.alive_count() + 1
	mode = "gather"
	if fuel < 500.0 and await gather("deadwood", 60.0):
		return
	if (hides or points < 500.0) and game.winter() < 0.6 or points < 150.0:
		if await hunt():
			if player.inventory.weight() > 8.0 and await walk(home(), 1.2) == "ok":
				await deposit({"ostep": 1, "klin": 1, "harpuna": 1, "sekera": 0, "pochoden": 1})
			return
	mode = "gather"
	if points < 700.0 and await fish():
		return
	mode = "gather"
	if game.winter() < 0.4 and points < 400.0 and await gather("bush", 60.0):
		return
	if fuel < 3000.0 and await gather("deadwood", 45.0):
		return
	if not at_home():
		mode = "home"
		await walk(home(), 1.2)
	mode = "idle"
	await ticks(120)

## Follows the first goals in their order, later reacts to warnings only.
func _casual() -> void:
	if await _needs(30.0, 30.0, 30.0):
		return
	var g = game.hud._overlay.goals
	mode = "gather"
	if not g.is_done("sticks"):
		await gather("deadwood")
	elif not g.is_done("klin"):
		if not await _make("klin"):
			await ticks(30)
	elif not g.is_done("feed"):
		await feed_fire(game.fire.fuel + 20.0)
	elif not g.is_done("spear"):
		if not await _make("ostep"):
			await ticks(30)
	elif not g.is_done("drink"):
		await drink()
	elif not g.is_done("food"):
		await gather("bush")
	elif not g.is_done("job"):
		await assign(_member("Kel"), "drevo")
	elif game.hour > 20.5 or game.hour < 5.0:
		mode = "home"
		if not at_home():
			await walk(home(), 1.2, true)
		elif not game.fire.is_lit() and not await feed_fire(200.0):
			await ticks(120)
		elif game.fire.fuel < 200.0 and have("klacek") + have("drevo") > 0:
			await feed_fire(300.0)
		else:
			await sleep()
	elif game.fire.fuel < 90.0 and have("klacek") + have("drevo") > 0:
		await feed_fire(250.0)
	elif player.inventory.weight() > 24.0:
		if await walk(home(), 1.2) == "ok":
			await deposit({"ostep": 1, "klin": 1})
	elif player.worn == "" and have("kuze") >= 3 and at_home() and _busy_until.get("plast", 0.0) < stamp():
		if not await _make("plast"):
			_busy_until["plast"] = stamp() + 60.0
	elif player.inventory.has("ostep") and randf() < 0.4:
		await hunt(60.0)
	elif randf() < 0.4:
		await gather(["deadwood", "bush", "flint", "reed"].pick_random(), 45.0)
	else:
		mode = "wander"
		await walk(world.random_land_point(player.global_position, 10.0, 40.0), 2.0)

## Explores all day and night; drinks, but never eats, feeds the fire or talks to anybody.
func _neglectful() -> void:
	if player.vitals.water < 25.0:
		await drink()
		return
	mode = "wander"
	await walk(world.random_land_point(Vector3.ZERO, 5.0, 100.0), 2.0, false)

## Lives off the tribe: drinks, eats what is in the stash, sleeps. Never works.
func _idle() -> void:
	if player.vitals.water < 35.0:
		await drink()
	elif player.vitals.food < 40.0 and (edible(player.inventory) != "" or edible(game.stash) != ""):
		await get_food()
	elif not at_home():
		await walk(home(), 1.2, true)
	elif game.hud.is_bedtime() and game.fire.is_lit():
		await sleep()
	else:
		mode = "idle"
		await ticks(60)

## Keeps fed and spends the nights outside with a spear.
func _loner() -> void:
	if await _needs(35.0, 40.0, 0.0):
		return
	mode = "gather"
	if not player.inventory.has("klin"):
		await _make("klin")
	elif not player.inventory.has("ostep"):
		await _make("ostep")
	elif not await hunt():
		mode = "wander"
		await walk(world.random_land_point(Vector3(0, 0, 40), 5.0, 60.0), 2.0)

# --- save and continue -------------------------------------------------------------

func snapshot() -> Dictionary:
	var p: Vector3 = player.global_position
	var s := {"day": game.day, "hour": game.hour, "stats": JSON.stringify(rounded(game.stats)), "stash": JSON.stringify(game.stash.save_data(), "", true), "fire.fuel": game.fire.fuel, "fire.lit": game.fire.is_lit(),
		"me.x": p.x, "me.z": p.z, "me.inv": JSON.stringify(player.inventory.save_data(), "", true), "me.equipped": player.equipped, "me.worn": player.worn, "me.insulation": player.vitals.insulation,
		"me.torch_left": player.torch_left, "me.torch_lit": player.is_torch_lit(), "me.wetness": player.wetness, "loose": get_nodes_in_group("loose").size(), "snow": world.snow, "temp": game.temperature_at(p)}
	for k: String in ["health", "food", "water", "warmth", "stamina"]:
		s["me." + k] = player.vitals.get(k)
	for m in game.tribe.members:
		if not is_instance_valid(m):
			continue
		var n: String = m.display_name
		s[n + ".job"] = m.job
		s[n + ".dead"] = m.is_dead()
		s[n + ".cloak"] = m.cloak
		var bag: Dictionary = m.save_data()["bag"]["items"]
		s[n + ".bag"] = JSON.stringify(bag, "", true)
		s[n + ".x"] = m.global_position.x
		s[n + ".z"] = m.global_position.z
		for k: String in ["health", "food", "water", "warmth"]:
			s[n + "." + k] = m.vitals.get(k)
	var kinds := {}
	for a: Node3D in game.animals.living:
		kinds[a.species] = int(kinds.get(a.species, 0)) + 1
	for k: String in kinds:
		s["animals." + k] = kinds[k]
	s["carcasses"] = game.animals.carcasses.size()
	var gone := 0
	for r in world.resources:
		gone += 1 if r.is_dirty() else 0
	s["resources_dirty"] = gone
	return s

func _save_and_continue() -> void:
	var before := snapshot()
	if not game.save_game():
		trouble("save_failed")
		return
	_loading = true
	var old := player
	game.continue_game()
	while game.player == old or not is_instance_valid(game.player):
		await process_frame
	await _adopt()
	_loading = false
	_skip.clear()
	var after := snapshot()
	var diff := {}
	for k: String in before.keys() + after.keys():
		var a: Variant = before.get(k)
		var b: Variant = after.get(k)
		var same: bool = absf(float(a) - float(b)) < (2.5 if k.ends_with("food") or k.ends_with("water") or k.ends_with("warmth") or k.ends_with("stamina") or k.ends_with(".x") or k.ends_with(".z") or k == "fire.fuel" else 0.6) if a is float and b is float else a == b
		if not same:
			diff[k] = [a, b]
	note("continued", {"diff": diff})

# --- staged wolves --------------------------------------------------------------------

## How long until wolves bite a player who just stands there. stage=spot stages a pack 10 m away, stage=night waits for natural ones.
func _staged() -> void:
	var day := int(opt["days"])
	var kind: String = opt.get("species", "vlk")
	game.day = day
	game.hour = float(opt.get("hour", "21.0"))
	var at := Vector3(40, 0, 60)
	if opt.get("where", "far") == "door":
		at = world.CAVE_ENTRANCE + Vector3(0, 0, 14)
	elif opt.get("where", "far") == "cave":
		at = home()
	player.global_position = world.ground_point(at.x, at.z) + Vector3.UP * 0.3
	if opt.get("fire", "1") == "0":
		game.fire.extinguish()
	await ticks(20)
	if opt["stage"] == "spot":
		for k in int(opt.get("n", "3")):
			game.animals.spawn(kind, world.ground_point(at.x - 4 + k * 4.0, at.z - float(opt.get("dist", "10"))))
	var first := {}
	var closest := INF
	var health: float = player.vitals.health
	var t := 0
	var limit := int(float(opt.get("seconds", "160")) * 60.0)
	var states := {}
	while t < limit and not over:
		t += 1
		if not await tick():
			break
		for a: Node3D in game.animals.living:
			if a.species != kind:
				continue
			closest = minf(closest, flat(a.global_position))
			if not first.has("seen"):
				first["seen"] = t / 60
			if (a.group.get("mode") == "hunt" and a.group.get("target") == player or a.target == player) and not first.has("hunted"):
				first["hunted"] = t / 60
			if t % 60 == 0:
				var s: String = a.state + ("/leaving" if a.group.get("leave", false) else "")
				states[s] = int(states.get(s, 0)) + 1
		if wounds.has(kind) and not first.has("bitten"):
			first["bitten"] = t / 60
	note("stage", {"stage": opt["stage"], "species": kind, "day": day, "seed": int(opt["seed"]), "where": opt.get("where", "far"), "fire": opt.get("fire", "1"), "after": first, "closest": snappedf(closest, 0.1), "from": roundi(health),
		"to": roundi(player.vitals.health), "dead": player.is_dead(), "cause": player.vitals.last_cause, "seconds": t / 60, "wolf_seconds": states, "boldness": snappedf(game.animals.wolf_boldness(), 0.01)})

## A spear against a staged group in the open: species=vlk n=4 days=6 clumsy=25.
func _staged_fight() -> void:
	game.day = int(opt["days"])
	game.hour = float(opt.get("hour", "22.0"))
	player.global_position = world.ground_point(40, 60) + Vector3.UP * 0.3
	player.inventory.add(opt.get("tool", "ostep"), 1)
	await ticks(20)
	for k in int(opt.get("n", "3")):
		var a: Node3D = game.animals.spawn(opt.get("species", "vlk"), world.ground_point(36 + k * 2.5, 46))
		a.hunger = 1.0
	var waited := 0
	while danger() == null and waited < 3600 and not over:
		waited += 1
		await tick()
	var start := stamp()
	var met := danger() != null
	for round_ in 4:
		if danger() and not over:
			await fight()
			await ticks(120)
	note("fight", {"species": opt.get("species", "vlk"), "n": int(opt.get("n", "3")), "day": int(opt["days"]), "clumsy": clumsy, "seed": int(opt["seed"]), "met": met, "to": roundi(player.vitals.health), "dead": player.is_dead(),
		"cause": player.vitals.last_cause, "killed": game.stats["killed"], "seconds": roundi(stamp() - start), "wounds": wounds})

## Catches per minute with a given tool, walking to the shore nearest to a fish each time.
func _staged_fishing() -> void:
	player.inventory.add(opt.get("tool", "harpuna"), 3)
	player.inventory.remove("klin", 1)
	var tries := 0
	while spent.get("fish", 0.0) < float(opt.get("seconds", "180")) and not over:
		tries += 1
		if danger():
			await defend()
		await fish()
	note("fishing", {"tool": opt.get("tool", "harpuna"), "seed": int(opt["seed"]), "seconds": roundi(spent.get("fish", 0.0)), "tries": tries, "stabs": counts.get("stabs", 0), "caught": game.stats["fish"], "problems": problems})

## Walks between the fire and the stash while everybody sits by the fire.
func _staged_stash() -> void:
	game.day = int(opt["days"])
	game.hour = 11.0
	for m in game.tribe.members:
		m.set_job("odpocinek")
	await ticks(600)
	var stuck := 0
	for i in 24:
		if await walk(home(), 1.0, false, false) == "stuck":
			stuck += 1
		if await walk(stash_node().global_position, 2.1, false, false) == "stuck":
			stuck += 1
		await ticks(120)
	note("stash_walks", {"trips": 48, "stuck": stuck})

## Stands at every place world.nearest_shore can name and looks around for the drink prompt.
func _staged_shore() -> void:
	var dry := []
	var n := 0
	for s: Vector3 in world.shore_points:
		n += 1
		if n % int(opt.get("every", "2")) != 0:
			continue
		player.global_position = s + Vector3.UP * 0.15
		player.velocity = Vector3.ZERO
		player.vitals.water = 50.0
		player.vitals.food = 80.0
		player.vitals.warmth = 100.0
		await ticks(12)
		var seen := {}
		var found := false
		for k in 12:
			aim(player.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 12.0) * 2.0 + Vector3.DOWN * 0.5)
			await ticks(7)
			seen[player.current_prompt] = int(seen.get(player.current_prompt, 0)) + 1
			if player.current_prompt == "Napít se z řeky":
				found = true
				break
		if not found:
			dry.append([str(s.snappedf(0.1)), seen])
	note("shore", {"points": world.shore_points.size(), "tested": n / int(opt.get("every", "2")), "without_prompt": dry.size(), "which": dry.slice(0, 12)})
