extends TestSuite
## Schadensmodell P0 (Messbasis, docs/recherche_schadensmodell.md §5.1): Treffer bis Abschuss
## als Monte-Carlo mit festen Seeds gegen die Zieltabelle §4.12 (Jäger Tier I).
## Abnahme: Median je Waffe/Ziel höchstens ±15 % neben dem Zielwert (verteilt, 6 Uhr) bzw.
## innerhalb des Zielbands (gezielt Motor/Cockpit). Ausgabe der Ursachenverteilung im Log.

const SUITE := "fast"
const TEST_SUITES := {"test_ttk_full_statistics": "slow"}
## Toleranz des Medians gegen den Zielwert (Abnahme ±15 %).
const TOL := 0.15
## Seit P3 (Bauteil-/Systemmodell) streng; P0 hat nur gemessen.
const STRICT := true

var _sim: TtkSim


func before_each() -> void:
	_sim = TtkSim.new()
	_sim.setup(world)


func after_each() -> void:
	if _sim != null:
		_sim.free_aircraft()
	_sim = null


## Feste Seeds -> identische Ergebnisse (Grundlage jeder Abstimmung).
func test_ttk_deterministic() -> Array:
	var w := TtkSim.weapon("7.92")
	var a := _sim.run_target(w, "verteilt", 30, 7)
	var b := _sim.run_target(w, "verteilt", 30, 7)
	var c := _sim.run_target(w, "verteilt", 30, 8)
	var ok := a == b and a != c and a.size() == 30
	return [ok, "gleiche Seeds gleich: %s, andere Seeds anders: %s (Median %.1f)" % [a == b, a != c, TtkSim.median(a)]]


## Gruppierter Median: {2,2,3,3} -> 2,5; {1,2,3} -> 2.
func test_grouped_median() -> Array:
	var m1 := TtkSim.median(PackedInt32Array([2, 2, 3, 3]))
	var m2 := TtkSim.median(PackedInt32Array([1, 2, 3]))
	var m3 := TtkSim.median(PackedInt32Array([4, 4, 4, 5]))
	var ok := is_equal_approx(m1, 2.5) and is_equal_approx(m2, 2.0) and m3 > 3.9 and m3 < 4.5
	return [ok, "Mediane %.2f / %.2f / %.2f" % [m1, m2, m3]]


## Abnahme: alle vorhandenen Waffen gegen die Zieltabelle (400 Läufe je Ziel; die Verteilung ist
## breit – P10/P90 ≈ 0,3/2,4 × Median –, mit 200 Läufen schwankt der Median um ±10 %).
func test_ttk_against_targets() -> Array:
	return _check(400, ["verteilt", "6uhr", "motor", "cockpit"])


## Wie oben mit 600 Läufen und Einzelanflügen (slow).
func test_ttk_full_statistics() -> Array:
	var r := _check(600, ["verteilt", "6uhr", "motor", "cockpit"])
	for key in TtkSim.WEAPONS:
		var w := TtkSim.weapon(key)
		if w == null:
			continue
		for asp in TtkSim.DISTRIBUTED:
			print("   %s %-8s Median %5.1f" % [key, asp, TtkSim.median(_sim.run_target(w, asp, 200))])
	return r


func _check(trials: int, targets: Array) -> Array:
	var ok := true
	var lines := []
	var n := 0
	for key in TtkSim.TARGETS:
		var w := TtkSim.weapon(key)
		if w == null:
			continue
		for target in targets:
			var v := _sim.run_target(w, target, trials)
			var goal: Array = TtkSim.TARGETS[key][target]
			var med := TtkSim.median(v)
			var good: bool
			if target in ["verteilt", "6uhr"]:
				good = absf(med - goal[0]) <= goal[0] * TOL + 1e-6
			else:
				# gezielt: Median im Zielband (Tabelle nennt Spannen wie 1–2)
				good = med >= goal[1] - 0.5 and med <= goal[2] + 0.5
			n += 1
			print(("  " if good else "  !! ") + _sim.summary(key, target, v))
			if not good:
				lines.append("%s/%s %.1f (Ziel %.1f)" % [key, target, med, goal[0]])
				if STRICT:
					ok = false
	var txt := "%d Messungen, %d außerhalb%s" % [n, lines.size(), (": " + ", ".join(lines)) if not lines.is_empty() else ""]
	return [ok and n > 0, txt + ("" if STRICT else " (P0: nur Messung)")]
