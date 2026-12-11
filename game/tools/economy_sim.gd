extends SceneTree
## M4 (Paket W4): Balance-Skript – rechnet eine Partie ohne Grafik (plan_m4 §6 Prüfwerte a–d).
## Aufruf (aus game/): godot --headless --path . --script res://tools/economy_sim.gd -- [minuten] [szenario]
##   szenario: ruhig (Standard) | raffinerie (Rot: Raffinerie zerstört bei min 20 + Kolonne verloren
##   bei min 22) | kolonnen (Rot: zwei Kolonnen verloren bei min 20 und 30). --tempo=/--seed= wie im Spiel.


var _done := false


## Erst im ersten Frame rechnen: in _initialize gibt es noch kein MultiplayerAPI (Authority).
func _process(_delta: float) -> bool:
	if not _done:
		_done = true
		_run()
	return true


func _run() -> void:
	MatchRules.load_match_config()
	var args := OS.get_cmdline_user_args()
	var minutes := 75.0
	var scen := "ruhig"
	for a in args:
		if a.is_valid_float():
			minutes = float(a)
		elif not a.begins_with("--"):
			scen = a
	var td: TerrainData = load("res://world/terrain/data/terrain_main.res")
	var sim := EconomySim.new()
	var host := Node.new()
	root.add_child(host)
	sim.build(host, td)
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
	print("Szenario %s, %.0f min Tempo %s in %.1f s Rechenzeit" % [scen, minutes, MatchRules.tempo_name(), (Time.get_ticks_msec() - t0) / 1000.0])
	for k in res:
		print("  ", k, ": ", res[k])
	print("  Fehlmengen: ", sim.shortfall)
	sim.free_nodes()
	host.free()
