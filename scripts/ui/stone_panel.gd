extends PanelContainer
## Slab of rock behind a menu.
const Kit = preload("res://scripts/ui/kit.gd")

func setup(margin := 34, tone := Color(0.235, 0.205, 0.178, 0.97)) -> Control:
	var empty := StyleBoxEmpty.new()
	empty.set_content_margin_all(margin)
	add_theme_stylebox_override("panel", empty)
	material = Kit.stone_material(tone)
	resized.connect(_fit)
	_fit()
	return self

func _fit() -> void:
	(material as ShaderMaterial).set_shader_parameter("size", size.max(Vector2.ONE))
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(Kit.white(), Rect2(Vector2.ZERO, size), false)
