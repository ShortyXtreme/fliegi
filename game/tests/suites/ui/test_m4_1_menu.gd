extends TestSuite
## M4.1 (Feedback M4.0 H4/H5):
## - Partie beenden (Pausenmenü, Partieende-Bildschirm) führt ins Hauptmenü, nicht zum Programmende;
##   danach startet eine neue Partie sauber (zweimal hintereinander, ohne Fehler im Log, Statics leer).
## - Menüs vollständig per Controller: Startfokus, Steuerkreuz und Stick (Flanke + Wiederholung beim
##   Halten), A bestätigt, B zurück, Regler/Auswahl mit links/rechts; Partieende-Auswahl.

var _counter: MatchSelftest.ErrorCounter = null
var _backup := ""


func before_each() -> void:
	_backup = FileAccess.get_file_as_string(GameSettings.PATH) if FileAccess.file_exists(GameSettings.PATH) else ""
	_counter = MatchSelftest.ErrorCounter.new()
	OS.add_logger(_counter)


func after_each() -> void:
	Game.scenario_kind = &""
	Game.menu_hook = Callable()
	get_tree().paused = false
	if _counter != null:
		OS.remove_logger(_counter)
	_counter = null
	if _backup == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	else:
		var f := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		f.store_string(_backup)
	GameSettings.apply_runtime()


func _pad(button: int) -> void:
	for p in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


func _stick(x: float, y: float) -> void:
	for ax in [[JOY_AXIS_LEFT_X, x], [JOY_AXIS_LEFT_Y, y]]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = ax[0]
		ev.axis_value = ax[1]
		Input.parse_input_event(ev)
	await _step(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Startfokus, Steuerkreuz durch alle Einträge, Stick mit Flanke und Wiederholung, A/B, Regler.
func test_menu_focus_chain_pad() -> Array:
	var m := GameMenu.new()
	m.mode = GameMenu.Mode.MAIN
	get_tree().root.add_child(m)
	await _step(2)
	var ids: Array = m.list.items.map(func(i): return i.id)
	var start_focus := m.list.current_id()
	var chain := []
	for k in ids.size():
		await _pad(JOY_BUTTON_DPAD_DOWN)
		chain.append(m.list.current_id())
	var wraps: bool = chain[-1] == ids[0]
	# Stick: zehn Ereignisse in derselben Auslenkung = ein Schritt; halten = Wiederholung; loslassen = Ruhe
	m.list.focus = 0
	for k in 10:
		await _stick(0.0, 0.9)
	var one_step := m.list.focus == 1
	await _frames(40)              # ≈ 0,67 s gehalten -> mindestens eine Wiederholung
	var repeated := m.list.focus > 1
	await _stick(0.0, 0.0)
	var f_rel := m.list.focus
	await _frames(30)
	var stays := m.list.focus == f_rel
	await _stick(0.0, -0.9)        # Stick hoch
	var up_ok := m.list.focus == posmod(f_rel - 1, ids.size())
	await _stick(0.0, 0.0)
	# Einstellungen: A öffnet, Regler mit rechts, B zurück
	m.list.focus = ids.find("settings")
	await _pad(JOY_BUTTON_A)
	var in_settings := m.page == "settings" and m.list.focus == 0
	var slider_id := ""
	for i in m.list.items.size():
		if m.list.items[i].has("slider"):
			slider_id = m.list.items[i].id
			m.list.focus = i
			break
	var before := float(GameSettings.get_value(slider_id))
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var after_r := float(GameSettings.get_value(slider_id))
	await _pad(JOY_BUTTON_DPAD_LEFT)
	var after_l := float(GameSettings.get_value(slider_id))
	await _pad(JOY_BUTTON_B)
	var back := m.page == "start"
	m.queue_free()
	await _step(2)
	var ok: bool = start_focus == "tutorial" and chain.slice(0, ids.size() - 1) == ids.slice(1) and wraps \
		and one_step and repeated and stays and up_ok and in_settings and after_r > before \
		and is_equal_approx(after_l, before) and back
	return [ok, "Start %s, Kette %s, Stick: 1 Schritt %s, Wiederholung %s, Ruhe %s, hoch %s; Einstellungen %s, Regler %s %.2f->%.2f->%.2f, B %s" % [
		start_focus, str(chain), one_step, repeated, stays, up_ok, in_settings, slider_id, before, after_r, after_l, back]]


## Pausenmenü per Controller: B setzt fort; „Partie beenden“ fragt nach und führt ins Hauptmenü.
## Partieende-Bildschirm: Auswahl mit Fokus auf „Zum Hauptmenü“, A führt ins Hauptmenü, B schließt.
func test_pause_and_end_screen_to_main_menu() -> Array:
	Game.scenario_kind = Game.SCENARIO_MATCH
	var to_menu := [0]
	Game.menu_hook = func(_g): to_menu[0] += 1
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(20)
	g.open_pause_menu()
	await _step(2)
	var ids: Array = g.pause_menu.list.items.map(func(i): return i.id)
	var label: String = g.pause_menu.list.items[ids.find("main_menu")].label
	await _pad(JOY_BUTTON_B)
	var resumed := g.pause_menu == null and not get_tree().paused
	g.open_pause_menu()
	await _step(2)
	g.pause_menu.list.focus = ids.find("main_menu")
	await _pad(JOY_BUTTON_A)
	var asks: bool = g.pause_menu != null and g.pause_menu.page == "confirm"
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var via_pause: bool = to_menu[0] == 1 and not get_tree().paused
	# Partieende
	var es: MatchEndScreen = g.m4.hud.end_screen if g.m4 != null and g.m4.hud != null else null
	var end_ok := false
	var stay_ok := false
	if es != null:
		es.show_end()
		await _step(2)
		end_ok = es.menu != null and es.menu.current_id() == "main_menu"
		await _pad(JOY_BUTTON_A)
		end_ok = end_ok and to_menu[0] == 2
		es.show_end()
		await _step(2)
		await _pad(JOY_BUTTON_B)
		stay_ok = not es.visible
	g.queue_free()
	await _step(3)
	var ok: bool = not ids.has("quit") and label == "Partie beenden" and resumed and asks and via_pause and end_ok and stay_ok
	return [ok, "Pause %s („%s“), B setzt fort %s, Rückfrage %s, -> Hauptmenü %s; Partieende A -> Hauptmenü %s, B schließt %s" % [
		str(ids), label, resumed, asks, via_pause, end_ok, stay_ok]]


## Zweimal: Partie starten, beenden (ins Hauptmenü), Hauptmenü setzt die Spiel-Statics zurück –
## ohne Fehler im Log; danach ist alles leer und die nächste Partie startet vollständig.
func test_match_start_end_twice() -> Array:
	var rounds := []
	for k in 2:
		Game.scenario_kind = Game.SCENARIO_MATCH
		var to_menu := [0]
		Game.menu_hook = func(_g): to_menu[0] += 1
		var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
		get_tree().root.add_child(g)
		await _step(30)
		var started: bool = g.m4 != null and Economy.current != null and StructureVisuals.current != null \
			and GroundCrewBrain.all.size() >= 2
		g.to_main_menu()
		g.queue_free()
		await _step(3)
		var menu: MainMenu = (load(GameMenu.MENU_SCENE) as PackedScene).instantiate()
		get_tree().root.add_child(menu)
		await _step(3)
		var clean: bool = Economy.current == null and MatchSetup.current == null and SimClock.current == null \
			and GroundCrewBrain.all.is_empty() and GroundNav.movers.is_empty() and JobBoard.current == null \
			and StructureVisuals.current == null and EconomyEvents._bus == null
		var pad_ok: bool = menu.menu != null and menu.menu.list.current_id() == "tutorial"
		menu.queue_free()
		await _step(3)
		rounds.append([started, to_menu[0] == 1, clean, pad_ok])
	var errs: PackedStringArray = _counter.errors if _counter != null else PackedStringArray()
	var ok: bool = rounds.all(func(r): return r.all(func(x): return x)) and errs.is_empty()
	return [ok, "Runden [gestartet, ins Menü, Statics leer, Menüfokus]: %s; Fehler %s" % [str(rounds),
		str(errs.slice(0, 3))]]
