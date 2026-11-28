extends SceneTree
## M3.15: CPU-Last am Flugplatz (Tester-Feedback „frame propleme“, 31–37 fps zu Fuß während der
## Abfertigung). Hauptszene, Spieler steigt am Abstellplatz aus (leer: 15 %/0), fordert per Funk
## den kompletten Ablauf an; gemessen werden je Bild Skript-/Physikzeit und die Wegsuche.
##   godot --headless --path . --script res://tests/diag/airfield_perf_diag.gd [-- sekunden]

var g: Game

func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var secs := 60.0
	var ua := OS.get_cmdline_user_args()
	if not ua.is_empty() and ua[0].is_valid_float():
		secs = float(ua[0])
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(60)
	var pl: Aircraft = g.player_aircraft
	var lay: AirfieldLayout = g.blue_ops.layout
	var spot: int = g.spawn_manager.free_spot(lay, pl)
	var xf := lay.parking_transform(maxi(spot, 0))
	pl.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
	await _frames(120)
	if "--im-cockpit" not in ua:
		Input.action_press("eject_hold")
		await _frames(84)
		Input.action_release("eject_hold")
	await _frames(30)
	print("Kontext: %s" % InputBindings.CONTEXT_NAMES.get(g.session.context, "?"))
	var req := "--ohne-funk" not in ua
	if req:
		g.blue_ops.dispatch.command(GroundCrewBrain.Command.FULL_SERVICE, pl)
	var phys := PackedFloat32Array()
	var proc := PackedFloat32Array()
	var frame := PackedFloat32Array()
	GroundNav.stat_paths = 0
	GroundNav.stat_path_us = 0
	GroundNav.stat_path_max_us = 0
	var n := int(secs * 60.0)
	var t_last := Time.get_ticks_usec()
	var worst_paths := 0
	for i in n:
		var p0 := GroundNav.stat_paths
		await process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - t_last) / 1000.0)
		t_last = now
		phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		worst_paths = maxi(worst_paths, GroundNav.stat_paths - p0)
	var st := func(a: PackedFloat32Array) -> String:
		var b := Array(a)
		b.sort()
		var s := 0.0
		for v in b:
			s += v
		return "Mittel %.2f ms, p95 %.2f, max %.2f" % [s / b.size(), b[int(b.size() * 0.95)], b[-1]]
	print("Frames %d (Abfertigung angefordert: %s)" % [n, req])
	print("Bild gesamt: %s" % st.call(frame))
	print("Physik (Skripte+Physik): %s" % st.call(phys))
	print("Process: %s" % st.call(proc))
	print("Wegsuche: %d Aufrufe, %.1f ms gesamt, max %.2f ms, max %d Aufrufe in einem Bild" % [
		GroundNav.stat_paths, GroundNav.stat_path_us / 1000.0, GroundNav.stat_path_max_us / 1000.0, worst_paths])
	var to := TreeObstacles.current
	if to != null:
		print("TreeObstacles: Mittel %.3f ms, max %.2f ms je Tick" % [to.mean_usec() / 1000.0, to.max_usec / 1000.0])
	print("Jobs offen: %d, Personal: %s" % [g.job_board.open_jobs(pl).size(),
		str(g.blue_ops.brains.map(func(b): return "%s job %d" % [b.crew_name(), b.job_id]))])
	quit(0)
