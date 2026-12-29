extends Control
const Icons = preload("res://scripts/ui/icons.gd")

var id := "":
	set(v):
		if v != id:
			id = v
			queue_redraw()

func setup(icon_id: String, px := 40.0) -> Control:
	id = icon_id
	custom_minimum_size = Vector2(px, px)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self

func _draw() -> void:
	var s := minf(size.x, size.y)
	Icons.draw(self, id, Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s)))
