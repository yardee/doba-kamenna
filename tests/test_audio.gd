extends Node
## Headless: renders the whole bank, prints cost and levels, checks clipping, seams and the player pool.
const Synth = preload("res://scripts/audio/synth.gd")
const AudioSystem = preload("res://scripts/audio/audio.gd")

var _failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", what)

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var audio: Node = AudioSystem.new()
	Game.audio = audio
	add_child(audio)
	print("ready() ms: ", Time.get_ticks_msec() - t0)
	audio.play("ui")
	audio.play("nesmysl", Vector3.ZERO)
	while not audio.is_bank_ready():
		await get_tree().process_frame
	print("bank ready ms: ", Time.get_ticks_msec() - t0)
	var bytes := 0
	for sound in Synth.SOUNDS:
		for v in int(Synth.SOUNDS[sound][0]):
			var wav: AudioStreamWAV = audio._stream(sound, v)
			bytes += wav.data.size()
			var peak := 0.0
			var sum := 0.0
			var step := 0.0
			var n := wav.data.size() / 2
			var prev := wav.data.decode_s16((n - 1) * 2) / 32768.0
			var first := wav.data.decode_s16(0) / 32768.0
			var seam := absf(first - prev)
			prev = first
			for i in n:
				var s := wav.data.decode_s16(i * 2) / 32768.0
				peak = maxf(peak, absf(s))
				sum += s * s
				step = maxf(step, absf(s - prev))
				prev = s
			print("%-14s %d  %5.2f s  peak %.2f  rms %5.1f dB  seam %.3f  maxstep %.3f" % [sound, v, n / float(Synth.RATE), peak, 10.0 * log(sum / n) / log(10.0), seam, step])
			check(peak <= 0.95 and peak > 0.2, sound + " peak")
			check(is_finite(sum), sound + " finite")
			if sound in Synth.LOOPS:
				check(seam <= step, sound + " seam")
			if OS.get_cmdline_user_args().size() > 0:
				wav.save_to_wav(OS.get_cmdline_user_args()[0].path_join("%s_%d.wav" % [sound, v]))
	print("bank MB: ", bytes / 1048576.0)
	for sound in Synth.SOUNDS:
		audio.play(sound, Vector3(1, 0, 0), -6.0)
		audio.play(sound)
	audio.play("chop", self)
	audio.play("", null)
	get_tree().paused = true
	var until := Time.get_ticks_msec() + 120
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	audio.play("ui")
	var alive := false
	for p in audio._voices_2d:
		alive = alive or (p.playing and not p.stream_paused and p.can_process())
	check(alive, "ui sound while paused")
	print("RESULT ", "OK" if _failures == 0 else "%d failures" % _failures)
	get_tree().quit(_failures)
