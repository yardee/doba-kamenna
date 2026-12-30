extends Node3D
## The place in front of a player with a digging stick where the first layer of a new pit would go, with its outline.
const Pit = preload("res://scripts/world/pit.gd")
const AHEAD := 3.3

var pits: Node3D

var _why := ""
var _at := Vector2i(9999, 0)
var _checked := 0.0
var _outline := MeshInstance3D.new()

func _ready() -> void:
	add_to_group("interactable")
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.93, 0.80, 0.52, 0.55)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_outline.material_override = m
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outline)

func _physics_process(delta: float) -> void:
	var p := Game.player
	var ready: bool = p != null and p.equipped == "hul"
	_outline.visible = ready and p.look_target() == self and _why == ""
	if not ready or p.hold_progress > 0.0:
		return
	var ahead: Vector3 = p.global_position + p.view.flat_forward() * AHEAD
	var c := Vector2i(roundi(ahead.x), roundi(ahead.z))
	_checked -= delta
	if c == _at and _checked > 0.0:
		return
	_checked = 0.5
	var moved := c != _at
	_at = c
	global_position = pits.world.ground_point(c.x, c.y)
	_why = pits.refusal(c)
	if moved and _why == "":
		_draw_outline()

func _draw_outline() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 49:
		var dir := Vector3(cos(TAU * i / 48.0), 0, sin(TAU * i / 48.0))
		for r: float in [Pit.RADIUS, Pit.RADIUS + 0.07]:
			var q := global_position + dir * r
			st.add_vertex(Vector3(dir.x * r, pits.world.height_at(q.x, q.z) - global_position.y + 0.05, dir.z * r))
	_outline.mesh = st.commit()

func _near_pit(player: Node3D) -> bool:
	return pits.at(player.global_position, 4.6) != null

func get_prompt(player: Node3D) -> String:
	if player.get("equipped") != "hul" or _near_pit(player) or pits.world.is_in_cave(player.global_position):
		return ""
	return "Kopat jámu" if _why == "" else _why

func prompt_key(_player: Node3D) -> String:
	return "E" if _why == "" else ""

func hold_time(_player: Node3D) -> float:
	return Pit.LAYER_SECONDS if _why == "" else 0.0

func interact_radius() -> float:
	return 4.4

func interact(player: Node3D) -> void:
	if _why == "":
		pits.start(_at).dig(player)
