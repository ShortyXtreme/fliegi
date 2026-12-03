extends TestSuite
## M3.16 (Durchsicht S13): Abbruch beim Beenden (Exit 134) nach den Duell-Tests. Ursache: Lambdas
## an Signalen der statischen Busse (CombatEvents/GroundEvents), die Godot erst nach den Skripten
## freigibt. AppShutdown.release_statics() gibt die Busse vorher frei. Der Nachbau mit echtem
## Programmende steht in tests/diag/quit_diag.gd (--alt --lambda = Exit 134, ohne --alt = 0).


func test_release_statics_frees_buses() -> Array:
	var hits := [0]
	var cb := CombatEvents.bus()
	var gb := GroundEvents.bus()
	cb.shot_fired.connect(func(_s, _g, _i): hits[0] += 1)
	gb.alarm_ended.connect(func(_ok): hits[0] += 1)
	var wc: WeakRef = weakref(cb)
	var wg: WeakRef = weakref(gb)
	cb = null
	gb = null
	GroundCrewBrain.player_probe = func(): return []
	var n0 := AppShutdown.released
	AppShutdown.release_statics()
	var freed: bool = wc.get_ref() == null and wg.get_ref() == null
	var cleared: bool = CombatEvents._bus == null and GroundEvents._bus == null \
		and not GroundCrewBrain.player_probe.is_valid() and ProjectileSystem.current == null
	# danach entstehen auf Anfrage wieder frische Busse
	var again: bool = CombatEvents.bus() != null and GroundEvents.bus() != null
	return [freed and cleared and again and AppShutdown.released == n0 + 1,
		"alte Busse freigegeben %s, Statik geleert %s, neue Busse auf Anfrage %s" % [freed, cleared, again]]


## Alle Wege zum Beenden laufen über AppShutdown (Menü, Startszene, Selbsttest, Testläufer).
func test_quit_paths_use_app_shutdown() -> Array:
	var files := ["res://world/game.gd", "res://ui/boot.gd", "res://world/selbsttest.gd",
		"res://tests/test_runner.gd", "res://ui/menu/game_menu.gd", "res://ui/menu/main_menu.gd"]
	var bad := []
	for f: String in files:
		var src := FileAccess.get_file_as_string(f)
		var plain: bool = src.contains("get_tree().quit(") or (f.ends_with("boot.gd") and src.contains(".quit()"))
		var uses: bool = src.contains("AppShutdown") or src.contains("Game.quit_game")
		if plain or not uses:
			bad.append(f.get_file())
	return [bad.is_empty(), "ohne AppShutdown: %s" % str(bad)]
