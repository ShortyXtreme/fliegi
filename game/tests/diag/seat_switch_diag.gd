extends SceneTree
## M4.2 (Punkt 4, F8-Berichte M4.0: Einzelbilder 25–35 ms beim Ein-/Aussteigen): Hauptszene, Spieler steigt
## mehrfach aus dem Flugzeug, in den Tankwagen, wieder aus und ins Flugzeug. Gemessen werden die Zeit des
## Sitzwechsels selbst (request_exit/request_enter mit allen Signal-Empfängern, Hauptthread) und die
## längsten der nächsten 10 Bilder, je Wechsel. headless = nur CPU-Seite (keine Shader-Kompilierung).
##   godot --headless --path . --script res://tests/diag/seat_switch_diag.gd [-- partie] [runden]

var g: Game
var _frame_us: Array[int] = []
var _proc: Array = []
var _last := 0
var _hold: Node = null
var _hold_child := ""


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		_frame_us.append(now - _last)
		_proc.append([Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	_last = now


func _switch(label: String, f: Callable) -> Dictionary:
	await _frames(30)
	_frame_us.clear()
	_proc.clear()
	await _frames(10)
	var base := 0
	for x in _frame_us:
		base = maxi(base, x)
	_frame_us.clear()
	_proc.clear()
	var p0 := GroundNav.stat_paths
	var pu0 := GroundNav.stat_path_us
	GroundNav.stat_path_max_us = 0
	var t0 := Time.get_ticks_usec()
	var r: int = f.call()
	var dt := Time.get_ticks_usec() - t0
	if "teilzeiten" in OS.get_cmdline_user_args():
		var gh: GroundHud = g.hud.ground_hud
		var b := JobBoard.current
		for pair in [["aircraft_status", func(): GroundHudData.aircraft_status(g.player_aircraft, b, g.crew)],
				["interaction", func(): GroundHudData.interaction(g.crew, b, false)],
				["crew_gather", func(): CrewPanel.gather(gh.crew_list(), gh.dispatch)],
				["key_state", func(): KeyBar.entries_for(gh.key_state())],
				["aircraft_status 2", func(): GroundHudData.aircraft_status(g.player_aircraft, b, g.crew)]]:
			var u := Time.get_ticks_usec()
			pair[1].call()
			print("  %s %.2f ms" % [pair[0], (Time.get_ticks_usec() - u) / 1000.0])
	if _hold_child != "":
		var ch := g.hud.ground_hud.get(_hold_child) as Node
		ch.process_mode = Node.PROCESS_MODE_DISABLED
		ch.set("visible", false)
		await process_frame
		ch.process_mode = Node.PROCESS_MODE_INHERIT
		ch.set("visible", true)
		_hold_child = ""
	if _hold != null:   # Ursachensuche: diesen Teilbaum ein Bild später laufen lassen
		_hold.process_mode = Node.PROCESS_MODE_DISABLED
		await process_frame
		_hold.process_mode = Node.PROCESS_MODE_INHERIT
		_hold = null
	await _frames(10)
	var mx := 0
	var at := 0
	for i in _frame_us.size():
		if _frame_us[i] > mx:
			mx = _frame_us[i]
			at = i
	var pp: Array = _proc[at] if at < _proc.size() else [0.0, 0.0]
	print("  %s: Wegsuchen %d, zusammen %.1f ms, längste %.1f ms" % [label, GroundNav.stat_paths - p0,
		(GroundNav.stat_path_us - pu0) / 1000.0, GroundNav.stat_path_max_us / 1000.0])
	return {label = label, result = r, call_ms = dt / 1000.0, frame_ms = mx / 1000.0, base_ms = base / 1000.0,
		at = at, proc = pp, marks = FrameProbe.take()}


func _run() -> void:
	var ua := OS.get_cmdline_user_args()
	if "partie" in ua:
		Game.scenario_kind = Game.SCENARIO_MATCH
	var rounds := 3
	for a in ua:
		if a.is_valid_int():
			rounds = int(a)
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	process_frame.connect(_on_frame)
	await _frames(120)
	var pl: Aircraft = g.player_aircraft
	var ops: AirfieldOps = g.blue_ops
	var lay: AirfieldLayout = ops.layout
	var spot: int = g.spawn_manager.free_spot(lay, pl)
	var xf := lay.parking_transform(maxi(spot, 0))
	pl.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(1.0, 1.0) if "voll" in ua else ServiceState.make(0.15, 0.0))
	await _frames(60)
	if "schriften" in ua:   # wie der Ladebildschirm (headless gibt es keinen)
		print("  Schriften vorbereitet in %.1f ms" % HudFontWarmup.run())
	if "fontzeit" in ua:
		for args in [[false, 13.0], [true, 13.0], [false, 13.0], [true, 20.0]]:
			var u := Time.get_ticks_usec()
			HudStyle.text_width(GroundHud.radio_hint_text(), args[1], args[0])
			print("  text_width fett=%s %.0f: %.2f ms" % [args[0], args[1], (Time.get_ticks_usec() - u) / 1000.0])
	if "ohne_hinweis" in ua:
		g.hud.ground_hud.radio_hint_shown = true
	var svc := SeatService.current
	var crew: CrewCharacter = g.crew
	var truck: GroundVehicle = ops.truck
	var rows: Array = []
	for a in ua:
		if a.begins_with("warm="):   # Teil vorab einmal aktiv schalten (Ursachensuche)
			var part := a.substr(5)
			var n: Node = {"hud": g.session.ground_hud, "kamera": g.crew_camera, "figur": crew}.get(part)
			g.session._set_active(n, true)
			if part == "figur":
				crew.visible = true
			await _frames(5)
			g.session._set_active(n, false)
			if part == "figur":
				crew.visible = false
			if part == "kamera":
				g.session._set_active(g.camera_rig, true)
			await _frames(30)
	for k in rounds:
		for a in ua:
			if a.begins_with("kind=") and k == 0:
				_hold_child = a.substr(5)
			if a.begins_with("halt=") and k == 0:
				_hold = {"ops": g.blue_ops, "hud": g.hud, "m4": g.m4, "crew": crew, "session": g.session,
					"ghud": g.hud.ground_hud, "combat": g.hud.combat}.get(a.substr(5))
		rows.append(await _switch("Flugzeug → zu Fuß", func(): return svc.request_exit(1, pl.pilot_seat)))
		crew.global_position = truck.driver_seat.entry_position()
		rows.append(await _switch("zu Fuß → Tankwagen", func(): return svc.request_enter(1, crew, truck.driver_seat)))
		rows.append(await _switch("Tankwagen → zu Fuß", func(): return svc.request_exit(1, truck.driver_seat)))
		crew.global_position = pl.pilot_seat.entry_position()
		rows.append(await _switch("zu Fuß → Flugzeug", func(): return svc.request_enter(1, crew, pl.pilot_seat)))
	print("| Wechsel | Ergebnis | Aufruf (ms) | längstes Bild danach (ms, Bild Nr.) | davon process / physics (ms) | Vergleich: längstes Bild davor (ms) | Marken |")
	print("|---|---|---|---|---|---|---|")
	for r in rows:
		print("| %s | %d | %.2f | %.1f (%d) | %.1f / %.1f | %.1f | %s |" % [r.label, r.result, r.call_ms, r.frame_ms, r.at,
			r.proc[0], r.proc[1], r.base_ms, ", ".join(r.marks)])
	AppShutdown.quit(self)
