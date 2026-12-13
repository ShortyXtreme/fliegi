extends TestSuite
## M3.2 Haupt-/Pausenmenü: Navigation (Tastatur/Controller über ui_*-Aktionen, nav()),
## Einstellungen speichern und anwenden, Startoptionen überspringen das Menü, Pause.

var _backup := ""


func _save_cfg() -> void:
	_backup = FileAccess.get_file_as_string(GameSettings.PATH) if FileAccess.file_exists(GameSettings.PATH) else ""


func _restore_cfg() -> void:
	if _backup == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	else:
		var f := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		f.store_string(_backup)
	GameSettings.apply_runtime()


func _press(action: StringName) -> void:
	for p in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


func test_menu_navigation() -> Array:
	_save_cfg()
	var m := GameMenu.new()
	m.mode = GameMenu.Mode.MAIN
	get_tree().root.add_child(m)
	await _step(2)
	var started := []
	m.start_requested.connect(func(t): started.append(t))
	var ids: Array = m.list.items.map(func(i): return i.id)
	# Pfeil runter (ui_down) -> „Partie gegen Rot“ (M4), noch einmal -> „Freies Spiel“, Enter (ui_accept) -> Start
	await _press(&"ui_down")
	var on_match := m.list.current_id() == "match"
	await _press(&"ui_down")
	var on_free := m.list.current_id() == "free"
	await _press(&"ui_accept")
	var chosen := m.chosen_scenario
	# Einstellungen öffnen, KI-Stufe weiterschalten, mit Esc zurück
	m.list.nav("down")
	m.list.nav("accept")
	var in_settings := m.page == "settings"
	var before := String(GameSettings.get_value("ki_stufe"))
	m.list.focus = m.list.items.map(func(i): return i.id).find("ki_stufe")
	await _press(&"ui_right")
	var after := String(GameSettings.get_value("ki_stufe"))
	await _press(&"ui_cancel")
	var back := m.page == "start"
	# Steuerung zeigt die F1-Tafel
	m.list.focus = 4
	m.list.nav("accept")
	var help_on := m.help.visible and m.page == "controls"
	m.queue_free()
	await _step(2)
	_restore_cfg()
	var ok: bool = ids == ["tutorial", "match", "free", "settings", "controls", "quit"] and on_free and on_match \
		and started == [false] and chosen == Game.SCENARIO_COMBAT and in_settings and before != after and back and help_on
	return [ok, "Einträge %s, Freies Spiel %s, Start %s, KI %s -> %s, zurück %s, Steuerung %s" % [
		str(ids), on_free, str(started), before, after, back, help_on]]


func test_settings_apply() -> Array:
	_save_cfg()
	GameSettings.set_value("flug", "realistisch")
	GameSettings.set_value("radar", "kampf")
	GameSettings.set_value("maus", 1.5)
	GameSettings.set_value("bodenbetrieb", "authentisch")
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(10)
	var flight := g.player.assist_mode == FlightAssist.Mode.REALISTIC
	var radar := CombatHud.radar_mode == CombatHud.RadarMode.COMBAT_ONLY
	var mouse := is_equal_approx(g.player.mouse_sens(), PlayerController.MOUSE_SENS * 1.5 / g.player.zoom_mul())
	var ground := MatchRules.ground_realism == MatchRules.parse_ground_realism("authentisch")
	g.queue_free()
	await _step(2)
	_restore_cfg()
	MatchRules.load_ground_config()
	return [flight and radar and mouse and ground, "Flug %s, Radar %s, Maus %s, Boden %s" % [flight, radar, mouse, ground]]


func test_pause_menu_and_skip() -> Array:
	var skip: bool = MainMenu.skip_requested(PackedStringArray(["--tutorial"]), PackedStringArray()) \
		and MainMenu.skip_requested(PackedStringArray(["--ki=veteran"]), PackedStringArray()) \
		and MainMenu.skip_requested(PackedStringArray(["--boden=einfach"]), PackedStringArray()) \
		and MainMenu.skip_requested(PackedStringArray(), PackedStringArray(["--selbsttest"])) \
		and not MainMenu.skip_requested(PackedStringArray(), PackedStringArray())
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(10)
	var ev := InputEventAction.new()
	ev.action = &"release_mouse"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _step(2)
	var paused := get_tree().paused and g.pause_menu != null
	var ids: Array = g.pause_menu.list.items.map(func(i): return i.id) if paused else []
	g.pause_menu.list.nav("accept")   # Fortsetzen
	await _step(2)
	var resumed := not get_tree().paused and g.pause_menu == null
	get_tree().paused = false
	g.queue_free()
	await _step(2)
	# M4.1 (H4): im Spiel kein „Beenden“ mehr, das das Programm schließt – nur zurück ins Hauptmenü
	var ok: bool = skip and paused and resumed and ids == ["resume", "controls", "settings", "main_menu"]
	return [ok, "überspringen %s, Pause %s %s, fortgesetzt %s" % [skip, paused, str(ids), resumed]]


## M3.3: Hauptmenü-Kulisse – Hallen, Lager, Bunker, Wagen und abgestellte Flugzeuge wie im Spiel.
func test_main_menu_airfield_decor() -> Array:
	var m: MainMenu = (load(GameMenu.MENU_SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(m)
	await _step(3)
	var mm: Dictionary = m.decor.model_meshes if m.decor != null else {}
	var ok := m.decor != null
	for k in ["fuel_depot", "ammo_bunker", "hangar", "hangar_2", "fuel_truck", "ammo_cart", "parked"]:
		ok = ok and int(mm.get(k, 0)) > 0
	var d := m.cam.global_position.distance_to(m._center) if m.cam != null else INF
	m.queue_free()
	await _step(2)
	return [ok and d < 200.0, "Modelle %s, Kamera %.0f m" % [str(mm), d]]


## M3.4: Einstellungen – Beschriftungen passen in ihre Spalte, Regler/Werte liegen rechts daneben,
## die Liste passt bei 720 … 1440 Pixel Höhe ins Bild (sonst scrollt sie); Anzeige-Optionen vorhanden.
func test_settings_layout() -> Array:
	var m := GameMenu.new()
	get_tree().root.add_child(m)
	await _step(2)
	m.show_page("settings")
	await _step(2)
	var l := m.list
	var bad := []
	for it in l.items:
		if not it.get("option", false):
			continue
		var fs := MenuList.fit_size(String(it.label), 19.0, l.label_w)
		if HudStyle.text_width(String(it.label), fs, true) > l.label_w + 0.5:
			bad.append(it.label)
		var vfs := MenuList.fit_size(String(it.value), 18.0, l.value_rect().size.x - 56.0)
		if HudStyle.text_width(String(it.value), vfs, true) > l.value_rect().size.x - 40.0:
			bad.append(it.value)
	var col_ok := l.value_rect().position.x >= 28.0 + l.label_w
	var fits := []
	for h in [720.0, 1080.0, 1440.0]:
		var s: float = HudStyle.ui_scale(Vector2(h * 16.0 / 9.0, h))
		var top: float = h * 0.1
		var rows: int = int(floor(((h - top) / s - 60.0 - MenuList.HEAD) / l.row))
		l.set_max_rows(rows)
		fits.append(top + l.size.y * s <= h and l.w * s <= h * 16.0 / 9.0)
	var ids: Array = l.items.map(func(i): return i.id)
	m.queue_free()
	await _step(2)
	var ok := bad.is_empty() and col_ok and not fits.has(false) \
		and ids.has("fenster") and ids.has("aufloesung") and ids.has("vsync")
	return [ok, "zu lang %s, Spalten %s, passt %s" % [str(bad), col_ok, str(fits)]]


func _pad(button: JoyButton) -> void:
	for p in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.device = 0
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


## M3.15 (Tester-Feedback 16-17-54): Menüs mit dem Controller – Steuerkreuz navigiert, A bestätigt,
## B geht zurück (ui_accept/ui_cancel enthalten Pad-A/B).
func test_pad_accept_cancel() -> Array:
	_save_cfg()
	InputBindings.ui_pad()
	var m := GameMenu.new()
	m.mode = GameMenu.Mode.MAIN
	get_tree().root.add_child(m)
	await _step(2)
	var started := []
	m.start_requested.connect(func(t): started.append(t))
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)   # M4: Eintrag „Partie gegen Rot“
	var on_settings := m.list.current_id() == "settings"
	await _pad(JOY_BUTTON_A)
	var in_settings := m.page == "settings"
	await _pad(JOY_BUTTON_B)
	var back := m.page == "start"
	m.list.focus = m.list.items.map(func(i): return i.id).find("free")
	await _pad(JOY_BUTTON_A)
	m.queue_free()
	await _step(2)
	_restore_cfg()
	var ok: bool = on_settings and in_settings and back and started == [false]
	return [ok, "Steuerkreuz -> Einstellungen %s, A öffnet %s, B zurück %s, A startet %s" % [
		on_settings, in_settings, back, str(started)]]


## M3.16 (Durchsicht S4): „Beenden“ und „Zum Hauptmenü“ fragen nach. Fokus auf „Abbrechen“,
## A dort bzw. B kehrt ohne Folgen zurück (Fokus wieder auf dem Eintrag), erst „Ja“ führt aus.
## Alles mit dem Controller.
func test_quit_and_main_menu_confirm() -> Array:
	_save_cfg()
	InputBindings.setup()
	InputBindings.ui_pad()
	# M4.1 (H4): „Spiel beenden“ gibt es nur im Hauptmenü, „Zum Hauptmenü“ nur im Pausenmenü
	var m := GameMenu.new()
	m.mode = GameMenu.Mode.MAIN
	get_tree().root.add_child(m)
	await _step(2)
	var quits := [0]
	var mains := [0]
	m.quit_action = func(): quits[0] += 1
	var ids: Array = m.list.items.map(func(i): return i.id)
	m.list.focus = ids.find("quit")
	await _pad(JOY_BUTTON_A)
	var asks: bool = m.page == "confirm" and m.list.current_id() == "confirm_no" and quits[0] == 0
	await _pad(JOY_BUTTON_A)             # A auf „Abbrechen“
	var back_a: bool = m.page == "start" and m.list.current_id() == "quit" and quits[0] == 0
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_B)             # B = zurück
	var back_b: bool = m.page == "start" and quits[0] == 0
	m.list.focus = ids.find("quit")
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)             # „Ja, beenden“
	var quit_ok: bool = quits[0] == 1
	m.queue_free()
	m = GameMenu.new()
	m.mode = GameMenu.Mode.PAUSE
	m.quit_action = func(): quits[0] += 1
	get_tree().root.add_child(m)
	await _step(2)
	m.main_menu_requested.connect(func(): mains[0] += 1)
	m.list.focus = m.list.items.map(func(i): return i.id).find("main_menu")
	await _pad(JOY_BUTTON_A)
	var asks_main: bool = m.page == "confirm" and m.list.current_id() == "confirm_no" and mains[0] == 0
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var main_ok: bool = mains[0] == 1 and quits[0] == 1
	m.queue_free()
	await _step(2)
	_restore_cfg()
	var ok: bool = asks and back_a and back_b and quit_ok and asks_main and main_ok
	return [ok, "Rückfrage %s (Fokus Abbrechen), A=Abbrechen zurück %s, B zurück %s, Ja beendet %s; Hauptmenü fragt %s, Ja %s" % [
		asks, back_a, back_b, quit_ok, asks_main, main_ok]]
