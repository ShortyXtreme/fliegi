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
	var t0 := Time.get_ticks_usec()
	var r: int = f.call()
	var dt := Time.get_ticks_usec() - t0
	await _frames(10)
	var mx := 0
	var at := 0
	for i in _frame_us.size():
		if _frame_us[i] > mx:
			mx = _frame_us[i]
			at = i
	var pp: Array = _proc[at] if at < _proc.size() else [0.0, 0.0]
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
	pl.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
	await _frames(60)
	var svc := SeatService.current
	var crew: CrewCharacter = g.crew
	var truck: GroundVehicle = ops.truck
	var rows: Array = []
	if "teile" in ua:
		var gh: Node = g.session.ground_hud
		rows.append(await _switch("nur Boden-HUD sichtbar", func():
			g.session._set_active(gh, true)
			return 0))
		g.session._set_active(gh, false)
		rows.append(await _switch("nur Fußkamera aktiv", func():
			g.session._set_active(g.crew_camera, true)
			return 0))
		g.session._set_active(g.crew_camera, false)
		g.session._set_active(g.camera_rig, true)
		rows.append(await _switch("nur Figur sichtbar", func():
			crew.visible = true
			crew.process_mode = Node.PROCESS_MODE_INHERIT
			return 0))
		crew.visible = false
		crew.process_mode = Node.PROCESS_MODE_DISABLED
	for k in rounds:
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
