extends SceneTree
## M4.2: Spielerlebnis der Partie gegen Rot (PlayerEvents) – Zeitleiste der Spieler-Ereignisse und Tabelle.
## Aufruf (aus game/): godot --headless --path . --fixed-fps 60 --script res://tools/player_events.gd -- [--seed=1] [--minuten=75]
##   [--tempo=normal] [--liste] [--echt] (echte Flüge mit Physik statt Zeitraffer; langsam)

var _started := false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	var opts := {seed = 1, minutes = 75, tempo = "normal"}
	var liste := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			opts.seed = int(a.substr(7))
		elif a.begins_with("--minuten="):
			opts.minutes = int(a.substr(10))
		elif a.begins_with("--tempo="):
			opts.tempo = a.substr(8)
		elif a == "--liste":
			liste = true
		elif a == "--echt":
			opts.echt = true
			opts.progress = true
	var t0 := Time.get_ticks_msec()
	var r: Dictionary = await PlayerEvents.run(self, opts)
	if liste:
		for e in r.events:
			print("%5.1f min  p%d  %-18s %s" % [float(e[0]) / 60.0, e[2], e[1], e[3]])
	var a := PlayerEvents.analyze(r)
	print("\nSeed %d, Tempo %s, %d min, Arten %s, %.1f s Rechenzeit" % [opts.seed, opts.tempo, opts.minutes, a.kinds, (Time.get_ticks_msec() - t0) / 1000.0])
	print(PlayerEvents.table(a))
	quit(0)
