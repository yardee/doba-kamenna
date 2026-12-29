extends RefCounted
## Picture quality and fullscreen, kept in user://settings.cfg.
const PATH := "user://settings.cfg"
const NAMES := ["ostrý", "vyvážený", "rychlý"]
enum {SHARP, BALANCED, FAST}
## Windows with fewer rows than this are drawn at full resolution in every mode.
const LARGE_HEIGHT := 1200
const LARGE_SCALE := 0.67

static func _config() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(PATH)
	return c

static func _store(key: String, value: Variant) -> void:
	var c := _config()
	c.set_value("video", key, value)
	c.save(PATH)

static func mode() -> int:
	return clampi(int(_config().get_value("video", "mode", BALANCED)), 0, NAMES.size() - 1)

static func set_mode(m: int, window: Window) -> void:
	_store("mode", m)
	apply(window)

static func scale_for(m: int, height: int) -> float:
	return LARGE_SCALE if m != SHARP and height > LARGE_HEIGHT else 1.0

static func apply(window: Window) -> void:
	var scale := scale_for(mode(), window.size.y)
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	window.scaling_3d_scale = scale
	var world := window.find_world_3d()
	if world and world.environment:
		world.environment.ssao_enabled = mode() != FAST

static func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

static func set_fullscreen(on: bool) -> void:
	_store("fullscreen", on)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)

static func restore_fullscreen() -> void:
	if _config().get_value("video", "fullscreen", false) and not is_fullscreen():
		set_fullscreen(true)
