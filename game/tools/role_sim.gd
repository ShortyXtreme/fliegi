extends SceneTree
## M4 (Strang R, Paket R3): Partie ohne Grafik mit Rollen-KIs (RoleSim) – Balance-Prüfwerte plan_m4 §6
## (a)–(d) mit der Nachschub-KI statt des Skript-Fahrplans.
## Aufruf (aus game/): godot --headless --path . --script res://tools/role_sim.gd -- [minuten] [szenario] [--ohne-fluege]
##   szenario wie tools/economy_sim.gd: ruhig | raffinerie | kolonnen. --tempo=/--seed= wie im Spiel.

var _done := false


func _process(_delta: float) -> bool:
	if not _done:
		_done = true
		_run()
		quit(0)
	return true


func _run() -> void:
	MatchRules.load_match_config()
	var minutes := 75.0
	var scen := "ruhig"
	var flights := true
	for a in OS.get_cmdline_user_args():
		if a.is_valid_float():
			minutes = float(a)
		elif a == "--ohne-fluege":
			flights = false
		elif not a.begins_with("--"):
			scen = a
	var td: TerrainData = load("res://world/terrain/data/terrain_main.res")
	var sim := RoleSim.new()
	var host := Node.new()
	root.add_child(host)
	sim.build(host, td)
	sim.simulate_flights = flights
	match scen:
		"raffinerie":
			sim.events = [{t_s = 1200, nation = Nations.RED, kind = &"destroy", what = &"refinery"},
				{t_s = 1320, nation = Nations.RED, kind = &"lose_convoy", what = &""}]
		"kolonnen":
			sim.events = [{t_s = 1200, nation = Nations.RED, kind = &"lose_convoy", what = &""},
				{t_s = 1800, nation = Nations.RED, kind = &"lose_convoy", what = &""}]
	var t0 := Time.get_ticks_msec()
	var res := sim.run(minutes)
	for l in sim.log_lines:
		print(l)
	print("Szenario %s, %.0f min, Flüge %s, %.1f s Rechenzeit" % [scen, minutes, flights, (Time.get_ticks_msec() - t0) / 1000.0])
	for k in res:
		print("  ", k, ": ", res[k])
	print("  Fehlmengen: ", sim.shortfall)
	sim.free_nodes()
	host.free()
