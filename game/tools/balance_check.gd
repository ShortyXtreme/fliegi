extends SceneTree
## M4.2: Balance-Prüfwerte plan_m4 §6 (a)–(d) mit der echten Nachschub-KI (RoleSim, ohne Flüge) über
## mehrere Seeds; druckt eine Markdown-Tabelle (docs/m4_vertrag.md §12).
## Aufruf (aus game/): godot --headless --path . --script res://tools/balance_check.gd -- [--seeds=1-5] [--nation=1]
##   [--verlauf] (Füllstände je 5 min für Seed 1 „ruhig“)
## Szenarien (Nation Rot, wie tools/role_sim.gd):
##   ruhig      – ungestört 75 min: (a) alle Lager 25–90 % ab Minute 15, (d) kein Lager > 90 %,
##                Bomben 50 kg am Platz nie leer, Fehlmengen.
##   raffinerie – Raffinerie zerstört bei 15 min (Wiederaufbau über den Bautrupp), eine Kolonne zum
##                Tanklager verloren bei 17 min: (b) Depot-Flugbenzin < 2.000 l binnen 10 min, nächste
##                Kolonne mit Ersatzanteil, der Platz tankt Ersatz 15–25 min nach der Zerstörung.
##   kolonnen   – zwei Kolonnen zum Munitionsbunker hintereinander verloren (ab 20 min): (c) Minuten
##                mit Teilbeladung (Bunker < 4 Bomben 50 kg = keine zwei Jabo-Ladungen 2 × 50 kg, oder
##                7,92 mm < 25 %) in der Stunde nach dem zweiten Verlust.

var _done := false


func _process(_delta: float) -> bool:
	if not _done:
		_done = true
		_run()
		quit(0)
	return true


func _run() -> void:
	MatchRules.load_match_config()
	var seeds: Array[int] = [1, 2, 3, 4, 5]
	var nation := Nations.RED
	var verlauf := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds.clear()
			var v := a.substr(8)
			if v.contains("-"):
				for s in range(int(v.get_slice("-", 0)), int(v.get_slice("-", 1)) + 1):
					seeds.append(s)
			else:
				for s in v.split(","):
					seeds.append(int(s))
		elif a.begins_with("--nation="):
			nation = int(a.substr(9))
		elif a == "--verlauf":
			verlauf = true
	var td: TerrainData = load("res://world/terrain/data/terrain_main.res")
	var t0 := Time.get_ticks_msec()
	var rows_a := []
	var rows_b := []
	var rows_c := []
	for seed in seeds:
		for scen in ["ruhig", "raffinerie", "kolonnen"]:
			MatchRules.match_seed = seed
			EconomyEvents.reset()
			var sim := RoleSim.new()
			var host := Node.new()
			root.add_child(host)
			sim.build(host, td)
			sim.simulate_flights = false
			sim.events = BalanceProbe.events(scen, nation)
			sim.run(75.0)
			match scen:
				"ruhig":
					rows_a.append(BalanceProbe.eval_a(sim, seed, nation))
					if verlauf and seed == seeds[0]:
						BalanceProbe.print_history(sim, nation)
				"raffinerie":
					rows_b.append(BalanceProbe.eval_b(sim, seed, nation))
					if verlauf and seed == seeds[0]:
						print("--- raffinerie")
						BalanceProbe.print_history(sim, nation)
				"kolonnen":
					rows_c.append(BalanceProbe.eval_c(sim, seed, nation))
					if verlauf and seed == seeds[0]:
						print("--- kolonnen")
						BalanceProbe.print_history(sim, nation)
			sim.free_nodes()
			host.free()
	print("\n### (a)/(d) ungestört, %s, ab Minute 15 (Band 25–90 %%)\n" % Nations.display_name(nation))
	print("| Seed | außerhalb des Bands (min–max) | höchster Füllstand | Bomben 50 kg Platz min | Fehlmengen |")
	print("|---|---|---|---|---|")
	for r in rows_a:
		print("| %d | %s | %s | %d | %s |" % r)
	print("\n### (b) Raffinerie zerstört (15 min) + Kolonne zum Tanklager verloren (17 min)\n")
	print("| Seed | Depot-Flugbenzin < 2.000 l nach | erste Kolonne mit Ersatz nach | Platz tankt Ersatz nach | Ersatz getankt (l) |")
	print("|---|---|---|---|---|")
	for r in rows_b:
		print("| %d | %s | %s | %s | %.0f |" % r)
	print("\n### (c) zwei Kolonnen zum Bunker verloren\n")
	print("| Seed | Verluste (min) | Teilbeladung in der Stunde danach | Bunker Bomben 50 kg min | Bunker 7,92 mm min |")
	print("|---|---|---|---|---|")
	for r in rows_c:
		print("| %d | %s | %d min | %d | %d %% |" % r)
	print("\nRechenzeit %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
