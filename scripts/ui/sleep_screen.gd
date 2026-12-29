extends "res://scripts/ui/menu.gd"
## Eyes closed, the moon crossing the dark.

class Night extends Control:
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.62)
		var r := 280.0
		draw_arc(c, r, PI, TAU, 60, Color(Kit.OCHRE, 0.45), 3, true)
		var t: float = fposmod(Game.hour - 18.0, 24.0) / 12.0
		var p := c + Vector2.from_angle(PI + PI * clampf(t, 0.0, 1.0)) * r
		Icons.draw(self, "sun" if t > 1.0 else "moon", Rect2(p - Vector2(34, 34), Vector2(68, 68)))
		var now := Time.get_ticks_msec() * 0.001
		for i in 26:
			var a := PI + PI * fposmod(i * 0.618, 1.0)
			var d := 60.0 + fposmod(i * 97.0, 190.0)
			draw_circle(c + Vector2.from_angle(a) * d, 1.4 + fposmod(i * 0.37, 1.3), Color(Kit.BONE, 0.35 + 0.3 * sin(now + i)), true, -1, true)

func _init() -> void:
	hides_hud = true
	dim = 0.9

func close() -> void:
	hud.wake("")

func build() -> void:
	var night := Night.new()
	night.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	night.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(night)
	var box := Kit.vbox(8)
	add_child(box)
	box.set_anchors_preset(PRESET_CENTER)
	box.offset_left = -400
	box.offset_right = 400
	box.offset_top = 20
	for l in [Kit.heading("Spíš u ohně", 46, Kit.BONE), Kit.label("Esc tě vzbudí dřív", 18, Kit.BONE_DIM)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)

func open(owner_hud: CanvasLayer) -> void:
	super(owner_hud)
	modulate.a = 0.0
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(self, "modulate:a", 1.0, 1.4)
