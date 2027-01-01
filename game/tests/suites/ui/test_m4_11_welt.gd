extends TestSuite
## M4.11 Welt/Leistung: Wind-Seed (M5), Wolkenversatz (M6), Kniekarte (L1), Ehrentafel (L2),
## Alt-HUD (L3), gespeicherte Rahmen (L4).


func after_each() -> void:
	Weather.reset()
	MatchSetup.config_override = {}


## M5: in der Partie aus dem Partie-Seed, --wind_seed hat Vorrang.
func test_m5_wind_seed_from_match_seed() -> Array:
	var none := PackedStringArray()
	MatchSetup.config_override = {seed = 5}
	var a := Game.wind_seed(true, none)
	var b := Game.wind_seed(true, none)
	MatchSetup.config_override = {seed = 6}
	var c := Game.wind_seed(true, none)
	var d := Game.wind_seed(true, PackedStringArray(["--wind_seed=123"]))
	MatchSetup.config_override = {}
	var e := Game.wind_seed(true, PackedStringArray(["--seed=5"]))
	return [a == b and a != c and d == 123 and e == a,
		"Seed 5: %d/%d, Seed 6: %d, --wind_seed: %d, --seed=5: %d" % [a, b, c, d, e]]


## M6: Versatz = Integral der Zuggeschwindigkeit – nach Stunden höchstens so schnell wie der Wind,
## unabhängig von der Reihenfolge der Abfragen.
func test_m6_cloud_drift_integral() -> Array:
	var worst := 0.0
	var old_worst := 0.0
	var seeds := [1, 2, 3, 7, 11]
	for s in seeds:
		Weather.setup(Weather.Level.STARK, s)
		var t := 3600.0
		while t < 7200.0:
			var v := (CloudWeatherMap.drift(t + 1.0) - CloudWeatherMap.drift(t)).length()
			worst = maxf(worst, v / maxf(CloudWeatherMap.velocity(t).length(), 0.1))
			old_worst = maxf(old_worst, (CloudWeatherMap.velocity(t + 1.0) * (t + 1.0)
				- CloudWeatherMap.velocity(t) * t).length() / maxf(CloudWeatherMap.velocity(t).length(), 0.1))
			t += 7.0
	Weather.setup(Weather.Level.STARK, 3)
	var late := CloudWeatherMap.drift(5000.0)
	Weather.setup(Weather.Level.STARK, 4)
	CloudWeatherMap.drift(100.0)
	Weather.setup(Weather.Level.STARK, 3)
	CloudWeatherMap.drift(20.0)
	var again := CloudWeatherMap.drift(5000.0)
	Weather.set_steady(270.0, 5.0)
	var steady_err := (CloudWeatherMap.drift(1000.0) - CloudWeatherMap.velocity(0.0) * 1000.0).length()
	return [worst < 1.2 and late == again and steady_err < 1.0,
		"Zugtempo höchstens %.2f× Wind (vorher %.1f×), Wiederholung gleich %s, fester Wind Fehler %.2f m" % [
		worst, old_worst, late == again, steady_err]]


## L1: Rahmen und Hülle einmal beim Einblenden, Land höchstens 4×/s.
func test_l1_knee_map_redraw_rate() -> Array:
	var k := KneeMap.new()
	world.add_child(k)
	var n := {sleeve = 0, land = 0, frame = 0}
	k.sleeve.draw.connect(func(): n.sleeve += 1)
	k.get_node("Land").draw.connect(func(): n.land += 1)
	k.draw.connect(func(): n.frame += 1)
	k.visible = true
	for i in 60:
		await get_tree().process_frame
	var first := n.duplicate()
	k.visible = false
	await get_tree().process_frame
	k.visible = true
	for i in 3:
		await get_tree().process_frame
	k.queue_free()
	var ok: bool = first.sleeve == 1 and first.frame == 1 and first.land >= 3 and first.land <= 6 and n.sleeve == 2
	return [ok, "60 Bilder: Hülle %d, Rahmen %d, Land %d; nach Wiedereinblenden Hülle %d" % [first.sleeve,
		first.frame, first.land, n.sleeve]]


## L2: die Chronik wird nicht bei jedem Auffrischen gelesen (gleiches Bild).
func test_l2_honor_board_reads_once() -> Array:
	var old_path := HonorRoll.path
	HonorRoll.path = "user://test_m4_11_ehrentafel.cfg"
	var cf := ConfigFile.new()
	cf.set_value("ehrentafel", "eintraege", [{name = "A", fate = "gefallen", sorties = 1, kills = 0}])
	cf.save(HonorRoll.path)
	var b := HonorBoard.new()
	world.add_child(b)
	var t1 := b.text.text
	DirAccess.remove_absolute(HonorRoll.path)
	b.refresh()
	var t2 := b.text.text
	b.queue_free()
	HonorRoll.path = old_path
	return [t1.contains("Frühere Partien") and t1 == t2, "Text nach Löschen der Datei unverändert: %s" % (t1 == t2)]


## Ruckler: lange Bilder bekommen benannte Anteile (Abschnitte ab SECTION_MS, Blöcke ab Schwelle).
func test_frame_probe_sections() -> Array:
	FrameProbe.clear()
	FrameProbe.take()
	FrameProbe.add("Wegsuche", 20000)
	FrameProbe.add("Wegsuche", 11000)
	FrameProbe.add("Takt-Bau", 500)
	var marks := ", ".join(FrameProbe.take())
	var empty := ", ".join(FrameProbe.take())
	return [marks.contains("Wegsuche 31.0 ms") and not marks.contains("Takt-Bau") and not empty.contains("Wegsuche"),
		"Marken: '%s', danach '%s'" % [marks, empty]]
