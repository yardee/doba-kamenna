extends StaticBody3D
## One harvestable thing in the landscape. The body itself carries the collision of tree trunks.
const Items = preload("res://scripts/core/items.gd")
const Flora = preload("res://scripts/world/flora.gd")

signal state_changed(node: Node3D)

const TREE_HITS := 5
const REGROW_DAYS := {"tree": 2.0, "deadwood": 1.0, "rock": 1.2, "flint": 1.2, "bush": 1.0, "reed": 0.8}
const YIELDS := {"deadwood": ["klacek", 1, 2], "rock": ["kamen", 1, 2], "flint": ["pazourek", 1, 2], "bush": ["bobule", 4, 6], "reed": ["vlakno", 2, 3]}
const PROMPTS := {"deadwood": "Sebrat klacky", "rock": "Sebrat kámen", "flint": "Sebrat pazourek", "bush": "Trhat bobule", "reed": "Trhat lýko z rákosu"}
const HOLD := {"tree": 0.0, "deadwood": 0.5, "rock": 0.5, "flint": 0.7, "bush": 1.0, "reed": 0.8}

var kind := "deadwood"
var species := ""
var index := 0
var claimed_by: Node
## Absolute game day when it grows back; 0 when it is standing.
var regrow_at := 0.0
var hits := 0
var branches := 0
var leftover := {}
var reachable := true

var _visual: Node3D
var _extra: MeshInstance3D
var _shape: CollisionShape3D
var _tween: Tween

func setup(p_kind: String, p_species: String, variant: int) -> void:
	kind = p_kind
	species = p_species
	collision_layer = 1
	collision_mask = 0
	_visual = Node3D.new()
	add_child(_visual)
	var mesh_kind: String = {"tree": species, "rock": "cobbles"}.get(kind, kind)
	var mi := MeshInstance3D.new()
	mi.mesh = Flora.mesh(mesh_kind, variant)
	_visual.add_child(mi)
	if kind in ["tree", "bush", "reed"]:
		_extra = MeshInstance3D.new()
	match kind:
		"tree":
			mi.lod_bias = 2.0
			_extra.mesh = Flora.mesh("stump")
			_extra.visible = false
			add_child(_extra)
			_shape = CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.2 if species == "birch" else 0.3
			cyl.height = 6.0
			_shape.shape = cyl
			_shape.position.y = 2.8
			add_child(_shape)
		"bush":
			_extra.mesh = Flora.mesh("berries", variant)
			_visual.add_child(_extra)
		"reed":
			_extra.mesh = Flora.mesh("stubble")
			_extra.visible = false
			add_child(_extra)
		_:
			mi.visibility_range_end = 75.0
	if kind in ["bush", "reed"]:
		mi.visibility_range_end = 110.0
		_extra.visibility_range_end = 45.0

func _ready() -> void:
	add_to_group("resource")
	add_to_group("interactable")

func now() -> float:
	return Game.day + Game.hour / 24.0

func is_depleted() -> bool:
	return regrow_at > 0.0 or (kind == "bush" and Game.winter() > 0.5)

func needs_tool() -> String:
	return "sekera" if kind == "tree" else ""

func interact_radius() -> float:
	return 2.6 if kind == "tree" else 2.2

func hold_time(_player: Node) -> float:
	return 0.0 if is_depleted() else float(HOLD[kind])

func get_prompt(player: Node) -> String:
	if kind == "tree":
		if is_depleted():
			return ""
		if player and player.get("equipped") == "sekera":
			return "Kácej sekerou"
		if player and player.get("inventory") and player.inventory.has("sekera"):
			return "Strom – vezmi do ruky sekeru"
		return "Strom – potřebuješ kamennou sekeru"
	if is_depleted():
		return "Bobule dozrají až po zimě" if kind == "bush" and Game.winter() > 0.5 else ""
	return PROMPTS[kind]

func interact(player: Node) -> void:
	if is_depleted():
		return
	if kind == "tree":
		if player.get("equipped") == "sekera":
			return
		var owned: bool = player.get("inventory") != null and player.inventory.has("sekera")
		Game.say("Vezmi si do ruky sekeru." if owned else "Holýma rukama strom neporazíš. Vyrob si kamennou sekeru.", "warn")
		return
	var id: String = YIELDS[kind][0]
	var bag: RefCounted = player.inventory
	if bag.weight() + float(Items.prop(id, "weight", 0.0)) > bag.max_weight() + 0.001:
		Game.say("Víc už neuneseš.", "warn")
		return
	var got := harvest("")
	for item: String in got:
		var added: int = bag.add(item, got[item])
		if added > 0:
			Game.say("+%d %s" % [added, Items.item_name(item)], "loot")
		if added < int(got[item]):
			leftover[item] = int(got[item]) - added
	if not leftover.is_empty():
		regrow_at = 0.0
		_apply(false)

## One blow or one picking. Returns what came off.
func harvest(tool_id: String) -> Dictionary:
	if is_depleted():
		return {}
	if kind == "tree":
		return _chop(tool_id)
	var out := {}
	if leftover.is_empty():
		var y: Array = YIELDS[kind]
		# Snow and wind break branches, so winter leaves more lying about.
		out[y[0]] = randi_range(y[1], y[2]) + int(kind == "deadwood" and Game.winter() > 0.2)
	else:
		out = leftover.duplicate()
		leftover.clear()
	_deplete()
	_sound("stone" if kind in ["rock", "flint"] else "pickup")
	return out

func _chop(tool_id: String) -> Dictionary:
	if tool_id == "klin":
		_shake(0.02)
		_sound("chop", -6.0)
		hits += 1
		if branches < 2 and hits % 3 == 0:
			hits = 0
			branches += 1
			return {"klacek": 1}
		return {}
	if tool_id != "sekera":
		return {}
	hits += 1
	_sound("chop")
	if hits < TREE_HITS:
		_shake(0.035)
		return {}
	_deplete()
	return {"drevo": 3, "klacek": 2, "vlakno": 1}

func _sound(name_: String, db := 0.0) -> void:
	if Game.audio and Game.audio.has_method("play") and is_inside_tree():
		Game.audio.play(name_, global_position, db)

func _shake(amount: float) -> void:
	if _tween and _tween.is_running():
		_tween.kill()
	_tween = create_tween()
	var axis := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * amount
	_tween.tween_property(_visual, "rotation", axis, 0.05)
	_tween.tween_property(_visual, "rotation", -axis * 0.5, 0.09)
	_tween.tween_property(_visual, "rotation", Vector3.ZERO, 0.14)

func _deplete() -> void:
	regrow_at = now() + float(REGROW_DAYS[kind]) * randf_range(0.85, 1.15)
	hits = 0
	branches = 0
	claimed_by = null
	_apply(true)
	state_changed.emit(self)

func regrow() -> void:
	regrow_at = 0.0
	leftover.clear()
	_apply(true)
	state_changed.emit(self)

func _apply(animated: bool) -> void:
	var gone := regrow_at > 0.0
	if _tween and _tween.is_running():
		_tween.kill()
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	_visual.scale = Vector3.ONE
	match kind:
		"tree":
			_shape.set_deferred("disabled", gone)
			_extra.visible = gone
			_visual.visible = not gone
			if gone and animated and is_inside_tree():
				_fall()
		"bush":
			_refresh_berries()
		"reed":
			_extra.visible = gone
			_visual.visible = not gone
		_:
			_visual.visible = not gone
	if not gone and animated and is_inside_tree():
		_visual.scale = Vector3.ONE * 0.05
		_tween = create_tween()
		_tween.tween_property(_visual, "scale", Vector3.ONE, 3.0).set_trans(Tween.TRANS_SINE)

func _refresh_berries() -> void:
	_extra.visible = regrow_at <= 0.0 and Game.winter() <= 0.5

## Falls away from whoever is nearest, preferably the one with the axe.
func _fall() -> void:
	var away := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	var best := 4.0
	for group: String in ["player", "tribe"]:
		for n: Node3D in get_tree().get_nodes_in_group(group):
			var d := n.global_position.distance_to(global_position)
			if d < best:
				best = d
				away = global_position - n.global_position
	away.y = 0.0
	away = (global_basis.inverse() * away.normalized()).normalized()
	var axis := Vector3.UP.cross(away).normalized()
	var target := 1.5
	if Game.world:
		var tip := global_position + global_basis * away * 7.0
		target = clampf(PI * 0.5 - atan2(Game.world.height_at(tip.x, tip.z) - global_position.y, 7.0), 1.1, 1.9)
	_visual.visible = true
	_sound("tree_fall")
	_tween = create_tween()
	_tween.tween_method(_tilt.bind(axis), 0.0, target, 1.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_method(_tilt.bind(axis), target, target - 0.05, 0.12)
	_tween.tween_method(_tilt.bind(axis), target - 0.05, target, 0.14)
	_tween.tween_interval(3.0)
	_tween.tween_property(_visual, "position:y", -2.6, 2.6).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func() -> void: _visual.visible = false)

func _tilt(angle: float, axis: Vector3) -> void:
	_visual.basis = Basis(axis, angle)

func save_state() -> Array:
	return [snappedf(regrow_at, 0.001), hits, branches]

func load_state(a: Array) -> void:
	regrow_at = float(a[0])
	hits = int(a[1])
	branches = int(a[2])
	_apply(false)
	state_changed.emit(self)

func is_dirty() -> bool:
	return regrow_at > 0.0 or hits > 0 or branches > 0
