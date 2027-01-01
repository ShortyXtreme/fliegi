extends SceneTree
## M4.11 (Ruckler): Partie headless laufen lassen und lange Bilder mit den FrameProbe-Marken ausgeben.
##   godot --headless --path . --script res://tests/diag/stutter_diag.gd [-- Sekunden Vorlauf-Schritte]
## Ohne Bildschirm: nur Skripte und Physik, keine Shader/GPU.

const SPIKE_MS := 25.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var secs := float(args[0]) if args.size() > 0 else 120.0
	var adv := int(args[1]) if args.size() > 1 else 600
	Game.scenario_kind = Game.SCENARIO_MATCH
	var t0 := Time.get_ticks_usec()
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	print("Laden: %.0f ms" % ((Time.get_ticks_usec() - t0) * 0.001))
	FrameProbe.attach(self)
	for i in 5:
		await process_frame
	if g.m4 != null and adv > 0:
		g.m4.clock.advance_steps(adv)
	await process_frame
	FrameProbe.take()
	var frames := PackedFloat32Array()
	var start := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - start < secs * 1000.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) * 0.001
		last = now
		frames.append(dt)
		var marks := FrameProbe.take()
		if dt >= SPIKE_MS:
			print("Spitze %.1f ms bei %.0f s: %s" % [dt, (Time.get_ticks_msec() - start) * 0.001, ", ".join(marks)])
	frames.sort()
	var n := frames.size()
	print("Bilder %d, p95 %.2f ms, p99 %.2f ms, p99.9 %.2f ms, max %.1f ms, Wege %d (höchstens %.1f ms)" % [n,
		frames[int(n * 0.95)], frames[int(n * 0.99)], frames[int(n * 0.999)], frames[n - 1],
		GroundNav.stat_paths, GroundNav.stat_path_max_us * 0.001])
	quit()
