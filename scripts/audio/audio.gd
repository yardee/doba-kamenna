extends Node
## Plays synthesised sounds. Samples are rendered on worker threads and kept on Game so a new game reuses them.
const Synth = preload("res://scripts/audio/synth.gd")

const VOICES_3D := 24
const VOICES_2D := 8
const REPEAT_GAP_MS := 45
## How far each sound carries: [unit_size, max_distance].
const REACH := {
	"howl": [30.0, 260.0], "roar": [22.0, 200.0], "trumpet": [24.0, 220.0], "tree_fall": [14.0, 130.0], "growl": [9.0, 70.0],
	"chop": [7.0, 75.0], "stone": [6.0, 60.0], "step": [2.6, 18.0], "bird": [12.0, 90.0], "crow": [16.0, 120.0], "owl": [16.0, 120.0],
}
const DEFAULT_REACH := [5.0, 45.0]
const AMBIENT_FADE := 1.6
const LOOP_LEVEL := {"loop_fire": 0.9, "loop_river": 0.75, "loop_wind": 0.3, "loop_blizzard": 0.4, "loop_crickets": 0.22, "loop_drums": 0.6}

var _bank: Dictionary
var _jobs: Array[int] = []
var _queue: Array = []
var _next_job := 0
var _mutex := Mutex.new()
var _quit := false
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _voices_2d: Array[AudioStreamPlayer] = []
var _started_3d := PackedInt64Array()
var _started_2d := PackedInt64Array()
var _last_played := {}
var _last_variant := {}
var _loops := {}
var _gains := {}
var _probe := 0.0
var _in_cave := 0.0
var _cave_now := false
var _danger := 0.0
var _river_pos := Vector3.ZERO
var _river_known := false
var _bird_wait := 2.0
var _reverb: AudioEffectReverb

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in VOICES_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Sfx"
		p.attenuation_filter_cutoff_hz = 9000.0
		p.panning_strength = 0.8
		add_child(p)
		_voices_3d.append(p)
	for i in VOICES_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "Ui"
		add_child(p)
		_voices_2d.append(p)
	_started_3d.resize(VOICES_3D)
	_started_2d.resize(VOICES_2D)
	_make_loops()
	_start_rendering()

func _exit_tree() -> void:
	_quit = true
	for job in _jobs:
		WorkerThreadPool.wait_for_group_task_completion(job)
	_jobs.clear()
	for p in get_children():
		p.stop()
		p.stream = null

## Unknown names are ignored. pos may be a Vector3, a Node3D or null for a flat sound.
func play(sound: String, pos = null, volume_db := 0.0) -> void:
	if pos is Node3D:
		pos = pos.global_position if pos.is_inside_tree() else null
	var reach: Array = REACH.get(sound, DEFAULT_REACH)
	if sound == "step" and pos is Vector3:
		sound = _step_for(pos)
	if sound.begins_with("loop_") or not Synth.SOUNDS.has(sound):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -1000)) < REPEAT_GAP_MS:
		return
	var stream := _pick(sound)
	if stream == null:
		return
	_last_played[sound] = now
	if pos is Vector3:
		var camera := get_viewport().get_camera_3d()
		if camera and camera.global_position.distance_to(pos) > float(reach[1]):
			return
		var i := _free_voice(_voices_3d, _started_3d)
		var p := _voices_3d[i]
		_started_3d[i] = now
		p.stop()
		p.stream = stream
		p.unit_size = reach[0]
		p.max_distance = reach[1]
		p.volume_db = volume_db
		p.pitch_scale = randf_range(0.94, 1.06)
		p.global_position = pos
		p.play()
	else:
		var i := _free_voice(_voices_2d, _started_2d)
		var p := _voices_2d[i]
		_started_2d[i] = now
		p.stop()
		p.stream = stream
		p.volume_db = volume_db
		p.pitch_scale = 1.0 if sound in ["ui", "death"] else randf_range(0.96, 1.04)
		p.play()

## True once every sound has been rendered.
func is_bank_ready() -> bool:
	return _loaded_count() == _total_count()

func _loaded_count() -> int:
	_mutex.lock()
	var n := _bank.size()
	_mutex.unlock()
	return n

func _total_count() -> int:
	var n := 0
	for sound in Synth.SOUNDS:
		n += int(Synth.SOUNDS[sound][0])
	return n

func _key(sound: String, variant: int) -> String:
	return "%s#%d" % [sound, variant]

func _setup_buses() -> void:
	for bus in ["Sfx", "Ambient", "Ui"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var sfx := AudioServer.get_bus_index("Sfx")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.55
		reverb.damping = 0.6
		reverb.hipass = 0.15
		reverb.wet = 0.0
		AudioServer.add_bus_effect(sfx, reverb)
	_reverb = AudioServer.get_bus_effect(sfx, 0) as AudioEffectReverb
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, limiter)

func _start_rendering() -> void:
	if not Game.has_meta("audio_bank"):
		Game.set_meta("audio_bank", {})
	_bank = Game.get_meta("audio_bank")
	for sound in Synth.SOUNDS:
		for v in int(Synth.SOUNDS[sound][0]):
			if not _bank.has(_key(sound, v)):
				_queue.append([sound, v])
	if _queue.is_empty():
		return
	var workers := clampi(OS.get_processor_count() - 3, 1, 8)
	_jobs.append(WorkerThreadPool.add_group_task(_render_worker, workers, workers, false, "zvuky"))

func _render_worker(_index: int) -> void:
	while not _quit:
		_mutex.lock()
		var i := _next_job
		_next_job += 1
		_mutex.unlock()
		if i >= _queue.size():
			return
		var sound: String = _queue[i][0]
		var stream := Synth.render_stream(sound, _queue[i][1])
		_mutex.lock()
		_bank[_key(sound, _queue[i][1])] = stream
		_mutex.unlock()

func _stream(sound: String, variant: int) -> AudioStreamWAV:
	_mutex.lock()
	var s: AudioStreamWAV = _bank.get(_key(sound, variant))
	_mutex.unlock()
	return s

func _pick(sound: String) -> AudioStreamWAV:
	var count: int = Synth.SOUNDS[sound][0]
	var v := randi() % count
	if count > 1 and v == int(_last_variant.get(sound, -1)):
		v = (v + 1) % count
	_last_variant[sound] = v
	var s := _stream(sound, v)
	return s if s else _stream(sound, 0)

func _free_voice(voices: Array, started: PackedInt64Array) -> int:
	var oldest := 0
	for i in voices.size():
		if not voices[i].playing:
			return i
		if started[i] < started[oldest]:
			oldest = i
	return oldest

func _step_for(pos: Vector3) -> String:
	if Game.world:
		if Game.world.is_water(pos.x, pos.z):
			return "step_water"
		if Game.winter() > 0.5 and not Game.world.is_in_cave(pos):
			return "step_snow"
	return "step"

func _make_loops() -> void:
	for sound in Synth.LOOPS:
		var p: Node
		if sound == "loop_fire" or sound == "loop_river":
			var p3 := AudioStreamPlayer3D.new()
			p3.unit_size = 3.2 if sound == "loop_fire" else 7.0
			p3.max_distance = 40.0 if sound == "loop_fire" else 85.0
			p3.panning_strength = 0.7
			p3.attenuation_filter_cutoff_hz = 6000.0
			p = p3
		else:
			p = AudioStreamPlayer.new()
		p.bus = "Ambient"
		add_child(p)
		_loops[sound] = p
		_gains[sound] = 0.0

func _process(delta: float) -> void:
	_probe -= delta
	if _probe <= 0.0:
		_probe = 0.35
		_look_around()
	_in_cave = move_toward(_in_cave, 1.0 if _cave_now else 0.0, delta * 1.2)
	_reverb.wet = _in_cave * 0.2
	_reverb.dry = 1.0 - _in_cave * 0.12
	if _river_known:
		var river: AudioStreamPlayer3D = _loops["loop_river"]
		river.global_position = river.global_position.lerp(_river_pos, 1.0 - exp(-delta * 3.0))
	if Game.fire and Game.fire.is_inside_tree():
		_loops["loop_fire"].global_position = Game.fire.global_position + Vector3.UP * 0.4
	for sound in _loops:
		_drive_loop(sound, _loop_target(sound), delta)
	_drive_birds(delta)

func _look_around() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if Game.world:
		var ear := camera.global_position
		_cave_now = Game.world.is_in_cave(ear)
		_river_pos = Game.world.nearest_shore(ear)
		if not _river_known:
			_river_known = true
			_loops["loop_river"].global_position = _river_pos
	_danger = 0.0
	if Game.animals and Game.animals.has_method("danger_level") and Game.state in ["playing", "menu"]:
		_danger = clampf(Game.animals.danger_level(), 0.0, 1.0)

func _loop_target(sound: String) -> float:
	var outside := 1.0 - _in_cave * 0.72
	var winter := Game.winter()
	var g := 0.0
	match sound:
		"loop_fire":
			if Game.fire and Game.fire.is_lit():
				g = 0.35 + 0.65 * (Game.fire.strength() if Game.fire.has_method("strength") else 1.0)
		"loop_river":
			g = (1.0 - winter * 0.55) if _river_known else 0.0
		"loop_wind":
			g = outside * (1.0 - winter * 0.6) * lerpf(0.7, 1.0, Game.daylight())
		"loop_blizzard":
			g = outside * winter
		"loop_crickets":
			g = outside * (1.0 - smoothstep(0.0, 0.25, winter)) * (1.0 - Game.daylight())
		"loop_drums":
			g = smoothstep(0.08, 0.8, _danger)
	if Game.state == "paused":
		g *= 0.25
	elif Game.state == "dead":
		g *= 0.0 if sound == "loop_drums" else 0.4
	return g * float(LOOP_LEVEL[sound])

func _drive_loop(sound: String, target: float, delta: float) -> void:
	var level: float = LOOP_LEVEL[sound]
	var g := move_toward(float(_gains[sound]), target, level * delta / AMBIENT_FADE)
	_gains[sound] = g
	var p: Node = _loops[sound]
	if g < 0.001:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(g)
	if not p.playing:
		if p.stream == null:
			p.stream = _stream(sound, 0)
		if p.stream:
			p.play(randf() * p.stream.get_length())

func _drive_birds(delta: float) -> void:
	if Game.state == "paused" or Game.state == "dead":
		return
	_bird_wait -= delta
	if _bird_wait > 0.0:
		return
	var day := Game.daylight()
	var winter := Game.winter()
	var sound := ""
	if day > 0.35:
		if winter > 0.4:
			sound = "crow"
			_bird_wait = randf_range(14.0, 40.0)
		else:
			sound = "bird"
			var chorus := 1.0 + 1.2 * (1.0 - smoothstep(0.0, 2.5, absf(Game.hour - 7.0)))
			_bird_wait = randf_range(1.2, 6.5) / chorus
	else:
		_bird_wait = randf_range(16.0, 45.0)
		if day < 0.1:
			sound = "owl"
	var camera := get_viewport().get_camera_3d()
	if sound == "" or camera == null:
		return
	var angle := randf() * TAU
	var dist := randf_range(14.0, 45.0)
	var offset := Vector3(cos(angle) * dist, randf_range(4.0, 10.0), sin(angle) * dist)
	play(sound, camera.global_position + offset, randf_range(-12.0, -4.0) - _in_cave * 11.0)
