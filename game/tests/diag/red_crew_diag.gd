extends SceneTree
## M3.18 (Feedback G1–G3): Hauptszene ohne Eingriff laufen lassen und das KI-Bodenpersonal von
## Rot (und Blau) protokollieren: Jobs, Funkmeldungen, Wagen am Stellplatz, Personal-Status.
##   godot --headless --path . --script res://tests/diag/red_crew_diag.gd [-- sekunden]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var secs := 180.0
	var ua := OS.get_cmdline_user_args()
	if not ua.is_empty() and ua[0].is_valid_float():
		secs = float(ua[0])
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 60:
		await physics_frame
	var done_jobs := {}
	GroundEvents.bus().job_done.connect(func(id, t): done_jobs[id] = t)
	for ops in g.airfields.values():
		var nm: String = Nations.NAMES[ops.dispatch.nation_id]
		ops.dispatch.crew_report.connect(func(t, b, _c): print("  [%s] Funk %s: %s" % [nm, b.crew_name() if b != null else "Bodenpersonal", t]))
	var t := 0.0
	var last := -100.0
	while t < secs:
		await physics_frame
		t += 1.0 / 60.0
		if t - last >= 15.0:
			last = t
			for ops in g.airfields.values():
				var d: GroundCrewDispatch = ops.dispatch
				var st := []
				for br in d.crews:
					st.append("%s:%s" % [br.crew_name(), br.status().text])
				print("%5.0f s %s: offen %d, Wagen vom Stellplatz %.0f/%.0f m, %s" % [t, Nations.NAMES[d.nation_id],
					d.board.open_jobs().filter(func(j): return j.aircraft() != null and j.aircraft().nation_id == d.nation_id).size(),
					d._flat(d.fuel_truck.global_position, d.home_of(d.fuel_truck)),
					d._flat(d.ammo_cart.global_position, d.home_of(d.ammo_cart)), str(st)])
	print("Jobs fertig: %d" % done_jobs.size())
	quit()
