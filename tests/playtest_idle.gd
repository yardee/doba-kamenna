extends "res://tests/playtest_perf.gd"
## Stalls while nothing special happens. Prints when the sound bank is ready.
func _run() -> void:
	var ready := false
	label = "idle"
	print("start t=%.1f" % (Time.get_ticks_usec() / 1e6))
	for i in 25:
		await wait(1.0)
		if not ready and game.audio.is_bank_ready():
			ready = true
			print("sound bank ready t=%.1f" % (Time.get_ticks_usec() / 1e6))
	report()
	label = "second new game"
	game.new_game()
	await wait(8.0)
	print("load average ", FileAccess.file_exists("/x"))
