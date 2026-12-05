extends SceneTree
## Schadensmodell P0: Treffer bis Abschuss je Waffe/Gurt und Ziel gegen die Zieltabelle
## (docs/recherche_schadensmodell.md §4.12). Nur Ausgabe, ändert nichts.
## Aufruf: godot --headless --path . --fixed-fps 60 --script res://tests/diag/ttk_diag.gd -- [--trials=200] [--weapon=7.92]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var trials := 200
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trials="):
			trials = int(a.substr(9))
		elif a.begins_with("--weapon="):
			only = a.substr(9)
	var sim := TtkSim.new()
	sim.setup(root)
	var t0 := Time.get_ticks_msec()
	for key in TtkSim.TARGETS:
		if only != "" and key != only:
			continue
		var w := TtkSim.weapon(key)
		if w == null:
			print("%-6s (Waffe fehlt)" % key)
			continue
		for target in ["verteilt", "6uhr", "motor", "cockpit"]:
			var v := sim.run_target(w, target, trials)
			print(sim.summary(key, target, v))
		# Einzelanflüge der verteilten Messung
		for asp in TtkSim.DISTRIBUTED:
			var v := sim.run_target(w, asp, maxi(trials / 4, 10))
			print("   %-8s Median %5.1f" % [asp, TtkSim.median(v)])
	print("Laufzeit %.1f s, %d Läufe je Ziel" % [(Time.get_ticks_msec() - t0) / 1000.0, trials])
	sim.free_aircraft()
	quit(0)
