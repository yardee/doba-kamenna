extends CanvasLayer
## Owns every screen, the mouse, Esc and Tab, and sleeping.
const Kit = preload("res://scripts/ui/kit.gd")
const Overlay = preload("res://scripts/ui/overlay.gd")
const Vignette = preload("res://scripts/ui/vignette.gd")
const Menu = preload("res://scripts/ui/menu.gd")
const TitleScreen = preload("res://scripts/ui/title_screen.gd")
const PauseMenu = preload("res://scripts/ui/pause_menu.gd")
const ControlsScreen = preload("res://scripts/ui/controls_screen.gd")
const BagMenu = preload("res://scripts/ui/bag_menu.gd")
const StashMenu = preload("res://scripts/ui/stash_menu.gd")
const FireMenu = preload("res://scripts/ui/fire_menu.gd")
const TribesmanMenu = preload("res://scripts/ui/tribesman_menu.gd")
const EndScreen = preload("res://scripts/ui/end_screen.gd")
const SleepScreen = preload("res://scripts/ui/sleep_screen.gd")
const Video = preload("res://scripts/ui/video.gd")

const SLEEP_SPEED := 20.0
const WAKE_HOUR := 6.0
const NAP_HOURS := 2.0
const NO_SLEEP_RADIUS := 16.0
## Smaller than NO_SLEEP_RADIUS: predators circle a burning fire at about 12 m without attacking.
const WAKE_RADIUS := 10.5
const PREDATORS: Array[String] = ["vlk", "medved", "lev"]

var _root: Control
var _vignette: ColorRect
var _overlay: Control
var _screens: Control
var _fade: ColorRect
var _fade_label: Label
var _screen: Control
var _controls: Control
var _title_camera: Camera3D
var _title_time := 0.0
var _bound_player: Node
var _bound_fire: Node
var _sleeping := false
var _sleep_goal := 0.0
var _night_sleep := false
var _slept := 0.0
var _last_hour := 0.0
var _threat_check := 0.0
var _celebrate_in := -1.0
var _pending_day := 0
var _leaving := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	layer = 10
	get_viewport().msaa_2d = Viewport.MSAA_4X
	_fit_picture()
	get_window().size_changed.connect(_fit_picture)
	_root = _full(Control.new())
	_root.theme = Kit.theme()
	add_child(_root)
	_vignette = Vignette.new()
	_root.add_child(_vignette)
	_overlay = Overlay.new()
	_root.add_child(_overlay)
	_screens = _full(Control.new())
	_root.add_child(_screens)
	_overlay.make_feed(_root)
	_fade = _full(ColorRect.new())
	_fade.color = Color("0d0906")
	_root.add_child(_fade)
	_fade_label = Kit.heading("Svět se probouzí", 40)
	_fade_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_fade_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_fade_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_fade.add_child(_fade_label)
	_fade_in()
	Game.message.connect(_overlay.say)
	Game.state_changed.connect(_on_state)
	Game.game_over.connect(_on_game_over)
	Game.winter_survived.connect(func() -> void: _celebrate_in = 1.5)
	Game.day_started.connect(_on_day)
	_overlay.visible = false
	if Game.state == "title" and Game.pending == "":
		_open_title()
	elif Game.state != "title":
		_on_state(Game.state)

func _fit_picture() -> void:
	Video.apply(get_window())

func _full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _fade_in() -> void:
	var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_interval(0.25)
	t.tween_property(_fade, "modulate:a", 0.0, 1.0)
	t.tween_callback(_fade.hide)

# --- public interface -------------------------------------------------

func open_inventory() -> void:
	if _can_open():
		_open(BagMenu.new())

func open_stash() -> void:
	if _can_open():
		_open(StashMenu.new())

func open_fire(f) -> void:
	if _can_open() and f:
		var m := FireMenu.new()
		m.fire = f
		_open(m)

func open_tribesman(t) -> void:
	if _can_open() and is_instance_valid(t) and not t.is_dead():
		var m := TribesmanMenu.new()
		m.who = t
		_open(m)

func close_menus() -> void:
	if _sleeping:
		wake("")
		return
	if _controls:
		close_controls()
	if _screen == null or Game.state == "dead" or Game.state == "title":
		return
	_remove_screen()
	Game.set_state("playing")

func is_menu_open() -> bool:
	return _screen != null or _controls != null

func complete_goal(key: String) -> void:
	_overlay.goals.complete(key)

func open_controls() -> void:
	if _controls:
		return
	_controls = ControlsScreen.new()
	_screens.add_child(_controls)
	_controls.open(self)
	if _screen:
		_screen.visible = false

func close_controls() -> void:
	if _controls:
		_controls.queue_free()
		_controls = null
	if _screen:
		_screen.visible = true

# --- screens ----------------------------------------------------------

func _can_open() -> bool:
	return not _sleeping and not _leaving and not _player_dead() and (Game.state == "playing" or Game.state == "menu")

func _player_dead() -> bool:
	return is_instance_valid(Game.player) and Game.player.has_method("is_dead") and Game.player.is_dead()

## The world must not go on while the player is in another application. A sleeper sleeps on, any danger wakes him into the pause.
func _pause_if_away() -> void:
	if Game.pause_when_away and not Game.focused and _can_open():
		_open(PauseMenu.new())

func _open(m: Control) -> void:
	_remove_screen()
	_screen = m
	_screens.add_child(m)
	m.open(self)
	if m.state != "":
		Game.set_state(m.state)
	_update_mouse()

func _remove_screen() -> void:
	if _screen:
		_screen.queue_free()
		_screen = null

func _open_title() -> void:
	_open(TitleScreen.new())
	if Game.world and Game.world.get("CAVE_ENTRANCE") is Vector3:
		_title_camera = Camera3D.new()
		_title_camera.fov = 58.0
		add_child(_title_camera)
		_move_title_camera(0.0)
		_title_camera.make_current()

## Slow drift in front of the cave mouth, which opens towards +Z.
func _move_title_camera(delta: float) -> void:
	_title_time += delta
	var door: Vector3 = Game.world.CAVE_ENTRANCE
	var p := door + Vector3(7.0 + sin(_title_time * 0.05) * 3.0, 0.0, 19.0 + cos(_title_time * 0.04) * 1.5)
	var ground: float = Game.world.height_at(p.x, p.z) if Game.world.has_method("height_at") else door.y
	p.y = maxf(ground, 0.0) + 2.4
	_title_camera.global_position = p
	_title_camera.look_at(door + Vector3(-3.5, 3.2, 0.0))

func _on_state(s: String) -> void:
	match s:
		"title":
			if not (_screen is TitleScreen):
				_open_title()
		"playing":
			if _controls:
				close_controls()
			_remove_screen()
			_pause_if_away.call_deferred()
		"paused":
			if _screen == null:
				_open(PauseMenu.new())
		"dead":
			_stop_sleep()
			_celebrate_in = -1.0
			if _controls:
				close_controls()
			_remove_screen()
	_update_mouse()

func _on_game_over(cause: String) -> void:
	await get_tree().create_timer(1.4, true, false, true).timeout
	if Game.state != "dead" or _leaving:
		return
	var m := EndScreen.new()
	m.cause = cause
	_open(m)

func finish_celebration() -> void:
	close_menus()

func _on_day(day: int) -> void:
	_pending_day = day

func _day_banner() -> void:
	var sub: String = Game.season_name()
	if _pending_day == Game.FIRST_WINTER_DAY - 2:
		sub = "Listí žloutne. Zima je blízko"
	elif _pending_day == Game.FIRST_WINTER_DAY:
		sub = "Přišla zima. Zůstaň u ohně"
	elif _pending_day == Game.LAST_WINTER_DAY + 1:
		sub = "Sníh taje, přišlo jaro"
	_overlay.show_banner("Den %d" % _pending_day, sub)
	_pending_day = 0

func _update_mouse() -> void:
	var want := Input.MOUSE_MODE_CAPTURED if Game.state == "playing" else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _root:
		_update_mouse()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _root:
		_pause_if_away()

# --- leaving the scene ------------------------------------------------

func start_new() -> void:
	_leave("Svět se probouzí", Game.new_game)

func start_continue() -> void:
	_leave("Svět se probouzí", Game.continue_game)

func leave_to_title() -> void:
	Game.save_game()
	_leave("", Game.to_title)

func quit_game() -> void:
	get_tree().quit()

## The rebuild blocks for a moment, so the black sheet has to be on screen first.
func _leave(text: String, action: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	_fade_label.text = text
	_fade.show()
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_property(_fade, "modulate:a", 1.0, 0.35)
	t.tween_interval(0.06)
	t.tween_callback(action)

# --- frame ------------------------------------------------------------

func _process(delta: float) -> void:
	_bind()
	if _title_camera and Game.state == "title" and Game.world:
		_move_title_camera(delta)
	var hidden: bool = Game.state == "title" or Game.state == "dead" or (_screen != null and _screen.hides_hud)
	_overlay.visible = not hidden
	_overlay.fit_feed(_screen != null)
	if Game.state == "playing" or Game.state == "menu":
		_overlay.update(delta, _screen != null)
		_vignette.update(delta, Game.player.get("vitals") if Game.player else null)
	elif Game.state == "title":
		_vignette.reset()
	if _sleeping:
		_sleep_tick(delta)
	elif Game.state == "playing":
		if _celebrate_in > 0.0:
			_celebrate_in -= delta
			if _celebrate_in <= 0.0 and not _player_dead():
				Game.save_game()
				var m := EndScreen.new()
				m.won = true
				_open(m)
		elif _pending_day > 0:
			_day_banner()

func _bind() -> void:
	if Game.player != _bound_player and is_instance_valid(Game.player):
		_bound_player = Game.player
		if Game.player.has_signal("damaged") and not Game.player.damaged.is_connected(_on_damaged):
			Game.player.damaged.connect(_on_damaged)
	if Game.fire != _bound_fire and is_instance_valid(Game.fire):
		_bound_fire = Game.fire
		if Game.fire.has_signal("went_out") and not Game.fire.went_out.is_connected(_on_fire_out):
			Game.fire.went_out.connect(_on_fire_out)

func _on_damaged(amount: float) -> void:
	_vignette.hit(amount)
	if _sleeping:
		wake("Probudila tě bolest!", "danger")

func _on_fire_out() -> void:
	if _sleeping:
		wake("Oheň vyhasl! Probudil tě chlad.", "danger")

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Game.state == "playing":
		_update_mouse()
	if not (event is InputEventKey) or not event.pressed or event.echo or _leaving:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if _controls:
				close_controls()
			elif _screen is TitleScreen and _screen._confirming:
				_screen._ask(false)
			elif _screen:
				if _screen.closable:
					_screen.close()
			elif Game.state == "playing" and _can_open():
				_open(PauseMenu.new())
		KEY_TAB:
			get_viewport().set_input_as_handled()
			if _controls or _sleeping:
				return
			if _screen == null:
				open_inventory()
			elif _screen.closable and _screen.state == "menu":
				_screen.close()

# --- sleep ------------------------------------------------------------

func is_sleeping() -> bool:
	return _sleeping

func is_bedtime() -> bool:
	return Game.hour > 18.0 or Game.hour < 5.0

func _is_tired() -> bool:
	if Game.player == null:
		return false
	if Game.player.has_method("is_tired"):
		return Game.player.is_tired()
	var v = Game.player.get("vitals")
	return v != null and v.stamina < 30.0

func _predator_within(radius: float) -> bool:
	if Game.animals == null or Game.player == null or not Game.animals.has_method("nearest"):
		return false
	return Game.animals.nearest(Game.player.global_position, radius, PREDATORS) != null

## Why the player cannot sleep right now, "" when he can.
func sleep_blocker() -> String:
	if Game.player == null:
		return "Teď spát nemůžeš."
	if Game.fire == null or not Game.fire.is_lit():
		return "Bez ohně spát nemůžeš. Přišli by vlci."
	if _predator_within(NO_SLEEP_RADIUS):
		return "Blízko je šelma. Teď spát nemůžeš."
	var v = Game.player.get("vitals")
	if v and (v.food < 5.0 or v.water < 5.0):
		return "Hlad a žízeň ti nedají spát."
	if not is_bedtime() and not _is_tired():
		return "Spát jde až po setmění, nebo když popadáš dech."
	return ""

func start_sleep() -> void:
	var why := sleep_blocker()
	if why != "" or _sleeping:
		if why != "":
			Game.say(why, "warn")
		return
	_night_sleep = is_bedtime()
	_sleep_goal = fposmod(WAKE_HOUR - Game.hour, 24.0) if _night_sleep else NAP_HOURS
	_slept = 0.0
	_last_hour = Game.hour
	_threat_check = 0.0
	_open(SleepScreen.new())
	_sleeping = true
	if Game.player.has_method("set_sleeping"):
		Game.player.set_sleeping(true)

func _sleep_tick(delta: float) -> void:
	Game.time_scale = move_toward(Game.time_scale, SLEEP_SPEED, delta * SLEEP_SPEED / 1.4)
	_slept += fposmod(Game.hour - _last_hour, 24.0)
	_last_hour = Game.hour
	if _slept >= _sleep_goal:
		if _night_sleep:
			complete_goal("sleep")
		wake("Ráno. Vyspal ses." if _night_sleep else "Trochu sis odpočinul.", "good")
		return
	_threat_check -= delta
	if _threat_check > 0.0:
		return
	_threat_check = 0.12
	if Game.player == null or not is_instance_valid(Game.player):
		wake("")
	elif Game.fire == null or not Game.fire.is_lit():
		_on_fire_out()
	elif _predator_within(WAKE_RADIUS):
		wake("Probudilo tě vrčení. Šelma je blízko!", "danger")
	else:
		var v = Game.player.get("vitals")
		if v and v.water <= 2.0:
			wake("Probudila tě žízeň.", "warn")
		elif v and v.food <= 2.0:
			wake("Probudil tě hlad.", "warn")
		elif v and v.warmth <= 6.0:
			wake("Probudila tě zima.", "warn")

func _stop_sleep() -> bool:
	if not _sleeping:
		return false
	_sleeping = false
	Game.time_scale = 1.0
	if is_instance_valid(Game.player) and Game.player.has_method("set_sleeping"):
		Game.player.set_sleeping(false)
	return true

func wake(text: String, kind := "info") -> void:
	if not _stop_sleep():
		return
	_remove_screen()
	if Game.state == "dead":
		return
	Game.set_state("playing")
	if text != "":
		Game.say(text, kind)
	Game.save_game()
