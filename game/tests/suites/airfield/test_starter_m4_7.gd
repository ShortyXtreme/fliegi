extends TestSuite
## M4.7 Paket 1 (Feedback M4.6 L24, 15-44-11 „sound fehler anlasser sound die ganze zeit“): Eine KI-Maschine
## mit defektem Motor stand am Abstellplatz; AirfieldPhases._parked rief in jedem Takt auto_start(), der Motor
## fiel nach dem Durchdrehen auf AUS zurück und wurde sofort neu angelassen – Anlasser-Klang alle 2 s.
## Jetzt: kein Versuch bei Grund, den kein Schalter behebt; nach höchstens MAX_START_TRIES Fehlversuchen
## Aufgabe mit Funkmeldung; der Klang läuft nur während des Anlassvorgangs.

const SUITE := "fast"


func _setup() -> Dictionary:
	var l := AirfieldLayout.make_default(0, 1300.0, 60.0, Nations.BLUE)
	l.center = Vector3.ZERO
	var xf := l.parking_transform(2)
	var a := Aircraft.create(load(FIGHTER), false)
	a.nation_id = Nations.BLUE
	world.add_child(a)
	a.place_on_ground(xf.origin, -xf.basis.z)
	var ec := EngineControl.of(a)
	ec.cold()
	var ph := AirfieldPhases.new()
	ph.setup(l, null, 2)
	var disp := GroundCrewDispatch.new()
	disp.nation_id = Nations.BLUE
	disp.center = xf.origin
	disp.radius = 600.0
	world.add_child(disp)
	var said := []
	disp.crew_report.connect(func(t, _b, _c): said.append(t))
	return {a = a, ec = ec, ph = ph, said = said}


func _run(s: Dictionary, seconds: float, each := Callable()) -> void:
	var i := PilotIntent.new()
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		s.ph.tick(s.a, i, 1.0 / 60.0)
		if each.is_valid():
			each.call(t)


## Fall 15-44-11: Motor defekt – 60 s am Abstellplatz: kein Anlassen, eine Funkmeldung mit Grund.
func test_dead_engine_no_starter_loop() -> Array:
	var s := _setup()
	var a: Aircraft = s.a
	a.damage.hp[DamageModel.Zone.ENGINE] = 0.0
	await _run(s, 60.0)
	var msgs: Array = s.said.filter(func(x): return String(x).contains("springt nicht an"))
	var ok: bool = s.ec.starter_count == 0 and msgs.size() == 1 and String(msgs[0]).contains("Motor defekt") \
		and s.ph.phase == AirfieldPhases.Phase.PARKED
	return [ok, "Anlassversuche %d in 60 s, Funk %s, Phase %s" % [s.ec.starter_count, str(msgs), s.ph.phase_name()]]


## Defekt erst während des Anlassens (vorher Endlosschleife): höchstens MAX_START_TRIES Versuche, dann
## Aufgabe; nach der Reparatur springt er an und die Maschine rollt los.
func test_gives_up_after_tries_and_restarts_after_repair() -> Array:
	var s := _setup()
	var a: Aircraft = s.a
	var hp_max: float = a.damage.hp_max[DamageModel.Zone.ENGINE]
	# Motor stirbt im Durchdrehen (wie ein Treffer kurz vorher): der Versuch scheitert erst am Ende
	var kill := func(_t):
		if s.ec.phase == EngineControl.Phase.CRANK:
			a.damage.engine_dead = true
	await _run(s, 90.0, kill)
	var tries: int = s.ec.starter_count
	var gave_up: String = s.ph.start_gave_up
	var msgs: Array = s.said.filter(func(x): return String(x).contains("springt nicht an"))
	# Werkstatt repariert
	a.damage.engine_dead = false
	a.damage.hp[DamageModel.Zone.ENGINE] = hp_max
	var whine_after_start := [false]
	await _run(s, 20.0, func(_t):
		if s.ec.is_running() and s.ec.whine_playing():
			whine_after_start[0] = true)
	var ok: bool = tries >= 1 and tries <= AirfieldPhases.MAX_START_TRIES and gave_up != "" and msgs.size() == 1 \
		and s.ec.is_running() and s.ph.phase != AirfieldPhases.Phase.PARKED and not whine_after_start[0]
	return [ok, "Versuche %d (max %d), aufgegeben „%s“, Funk %d×; nach Reparatur läuft %s, Phase %s" % [
		tries, AirfieldPhases.MAX_START_TRIES, gave_up, msgs.size(), s.ec.is_running(), s.ph.phase_name()]]


## Gesunde Maschine: genau ein Anlassvorgang, Motor läuft, kein Funk.
func test_healthy_engine_starts_once() -> Array:
	var s := _setup()
	await _run(s, 10.0)
	var ok: bool = s.ec.starter_count == 1 and s.ec.is_running() and s.said.is_empty()
	return [ok, "Anlassversuche %d, läuft %s, Funk %s" % [s.ec.starter_count, s.ec.is_running(), str(s.said)]]


## M4.4 L12 („2tes ki flugzeug startet nicht von alleine, ergründen warum“): ohne Auftrag des Staffelplaners
## bleibt die KI-Maschine gewollt stehen – Panel (GroundHudData) und F8-Bericht nennen jetzt den Grund.
func test_waiting_ai_tells_why() -> Array:
	var s := _setup()
	var a: Aircraft = s.a
	var br := AIPilotBrain.new()
	br.airfield = s.ph
	a.add_child(br)
	a.pilot_seat.possess(br)
	s.ph.launch_hold = true
	await _run(s, 3.0)
	var panel: String = GroundHudData.aircraft_status(a).get("state", "")
	var f8 := FeedbackReport._ai_aircraft_text(a, 10.0)
	s.ph.launch_hold = false
	var after: String = s.ph.wait_reason()
	var ok: bool = panel.contains("wartet auf Auftrag") and f8.contains("Abgestellt · wartet auf Auftrag") and after == ""
	return [ok, "Panel „%s“, F8 „%s“, ohne Sperre „%s“" % [panel, f8, after]]
