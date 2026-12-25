extends TestSuite
## M4.3 (Feedback K3): Das Funkgerät ist auch im Flugzeug bedienbar (Tab / Controller L3), Kanäle 1–8 in
## Seiten (←/→ bzw. LB/RB), Befehle gehen als Anfrage ans Gerät. Im Flug gehören Pfeiltasten und Pad-
## Tasten (LB/RB, Kreuz, A, B) dem Funk, das Flugzeug bekommt sie dann nicht; LB öffnet im Flug kein Funkgerät
## (dort ist LB das Seitenruder); Trimmung (B + Kreuz) und Gas/Fahrwerk bleiben unberührt.

const SUITE := "fast"


func _key(code: int, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	return e


func _feed(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _pad(button: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _game() -> Game:
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(40)
	return g


func test_radio_opens_in_flight_with_keyboard() -> Array:
	var g := await _game()
	var gh: GroundHud = g.hud.ground_hud
	gh.channels.append_array(RadioChannel.role_channels())
	var ctx0: int = g.session.context
	var closed_before := not gh.radio.is_open
	gh.radio_input(_key(KEY_TAB))
	await _step(5)       # _process schloss das Funkgerät im Flug früher sofort wieder
	var open := gh.radio.is_open
	var captured := RadioPanel.flight_capture
	gh.radio_input(_key(KEY_RIGHT))        # Seite 2: Kanäle 5–8
	var page2 := gh.radio.entries().map(func(c): return c.number)
	gh.radio_input(_key(KEY_2))             # Kanal 6 Nachschub
	var ch := gh.radio.channel()
	var cmds := gh.radio.entries().size()
	gh.radio_input(_key(KEY_BACKSPACE))
	gh.radio_input(_key(KEY_TAB))
	await _step(3)
	var closed := not gh.radio.is_open
	var cap_off := not RadioPanel.flight_capture
	g.queue_free()
	await _step(2)
	var ok: bool = ctx0 == InputBindings.Context.FLIGHT and closed_before and open and captured and page2 == [5, 6, 7, 8] \
		and ch != null and ch.number == 6 and cmds == 3 and closed and cap_off
	return [ok, "Flug %s, offen %s, Seite 2 %s, Kanal %s mit %d Befehlen, wieder zu %s, Aufnahme aus %s" % [ctx0 == 0, open, page2,
		ch.number if ch != null else -1, cmds, closed, cap_off]]


func test_radio_pad_l3_opens_lb_does_not() -> Array:
	var g := await _game()
	var gh: GroundHud = g.hud.ground_hud
	gh.radio_input(_pad(JOY_BUTTON_LEFT_SHOULDER))       # LB = Seitenruder im Flug
	var lb_closed := not gh.radio.is_open
	gh.radio_input(_pad(JOY_BUTTON_LEFT_STICK))
	await _step(3)
	var open := gh.radio.is_open
	gh.radio_input(_pad(JOY_BUTTON_DPAD_DOWN))
	gh.radio_input(_pad(JOY_BUTTON_A))                   # Kanal 2 → Befehle
	var stage_cmd := gh.radio.stage == RadioPanel.Stage.COMMANDS
	gh.radio_input(_pad(JOY_BUTTON_B))
	var back_channels := gh.radio.stage == RadioPanel.Stage.CHANNELS
	gh.radio_input(_pad(JOY_BUTTON_LEFT_STICK))
	await _step(3)
	var closed := not gh.radio.is_open
	g.queue_free()
	await _step(2)
	return [lb_closed and open and stage_cmd and back_channels and closed,
		"LB öffnet nicht %s, L3 öffnet %s, Kreuz↓+A Befehle %s, B zurück %s, L3 schließt %s" % [lb_closed, open, stage_cmd, back_channels, closed]]


func test_flight_ignores_arrows_while_radio_open() -> Array:
	InputBindings.setup()
	var pc := PlayerController.new()
	RadioPanel.flight_capture = false
	_feed(_key(KEY_LEFT))
	_feed(_key(KEY_A))
	var free_roll := pc._strength("kb_roll_left")
	RadioPanel.flight_capture = true
	var held_arrow_a := pc._strength("kb_roll_left")        # A gehört weiter dem Flug
	_feed(_key(KEY_A, false))
	var arrow_only := pc._strength("kb_roll_left")           # nur ← = blättert im Funk, rollt nicht
	_feed(_key(KEY_LEFT, false))
	RadioPanel.flight_capture = false
	pc.free()
	var ok: bool = free_roll == 1.0 and held_arrow_a == 1.0 and arrow_only == 0.0
	return [ok, "frei %.1f, Funk offen mit A %.1f, nur ← %.1f" % [free_roll, held_arrow_a, arrow_only]]


func test_flight_bindings_have_no_conflict_with_trim_gas_gear() -> Array:
	InputBindings.setup()
	var tok := func(a: StringName) -> String: return KeyGlyphs.token(a, true)
	# Funk im Flug: L3 – nicht B/Kreuz (Trimmung B + Kreuz, Gas Kreuz ↑↓, Fahrwerk Kreuz →, Notausstieg Kreuz ←)
	var radio_pad: String = tok.call(&"radio_flight")
	var taken := []
	for a in InputBindings.CONTEXT_ACTIONS[InputBindings.Context.FLIGHT]:
		if a != &"radio_flight" and tok.call(a) == radio_pad:
			taken.append(a)
	var key_taken := []
	for a in InputBindings.actions_for(InputBindings.Context.FLIGHT):
		if a != &"radio_flight" and KeyGlyphs.token(a, false) == KeyGlyphs.token(&"radio_flight", false):
			key_taken.append(a)
	var ok: bool = radio_pad == "L3" and taken.is_empty() and key_taken.is_empty()
	return [ok, "Funk im Flug: Pad %s (doppelt belegt: %s), Taste %s (doppelt: %s)" % [radio_pad, taken, KeyGlyphs.token(&"radio_flight", false), key_taken]]


func test_ground_crew_commands_refused_in_the_air() -> Array:
	var g := await _game()
	var gh: GroundHud = g.hud.ground_hud
	var a: Aircraft = g.player_aircraft
	a.place(Transform3D(Basis.IDENTITY, a.global_position + Vector3(0, 400, 0)), 80.0, 0.7, false)
	await _step(10)
	var fuel: RadioChannel = gh.channels[0]
	var n0 := fuel.log.size()
	gh._on_radio_command(fuel, fuel.commands[2])     # Volltanken
	var refused: bool = fuel.log.size() == n0 + 1 and String(fuel.log[-1].text).contains("In der Luft")
	g.queue_free()
	await _step(2)
	return [refused, "Tankwart in der Luft: %s" % (fuel.log[-1].text if not fuel.log.is_empty() else "keine Antwort")]


func test_key_bar_shows_funk_in_flight_within_six() -> Array:
	var C := InputBindings.Context
	var sets := [
		{"ctx": C.FLIGHT, "combat": true, "agl": 800.0, "eject_possible": true},
		{"ctx": C.FLIGHT, "agl": 800.0, "pad": true, "gear_down": true},
		{"ctx": C.FLIGHT, "on_ground": true, "engine_off": true, "parking_brake": true, "speed_kmh": 0.0},
	]
	var bad := []
	var texts := []
	for st in sets:
		var e := KeyBar.entries_for(st)
		var labels := e.map(func(x): return String(x[1]))
		texts.append(labels)
		if e.size() > 6 or not e.any(func(x): return x[0] == &"radio_flight"):
			bad.append(labels)
	var calm := KeyBar.entries_for(sets[1]).map(func(x): return String(x[1]))
	var open := KeyBar.entries_for({"ctx": C.FLIGHT, "radio_open": true}).map(func(x): return x[0])
	var ok: bool = bad.is_empty() and calm.has("Kniekarte") and open.has(&"radio_flight") and not open.has(&"crew_wheel")
	return [ok, "Fehler %s; Leisten %s" % [bad, texts]]


## M4.9: offene Anfrage steht im Funkmenü (L3), Kreuz + A beantwortet sie; ohne Anfrage keine Einträge.
func test_radio_answers_request_with_pad() -> Array:
	var kind := Game.scenario_kind
	Game.scenario_kind = Game.SCENARIO_MATCH     # Anfragen gibt es nur in der Partie (MatchHud)
	var g := await _game()
	Game.scenario_kind = kind
	var gh: GroundHud = g.hud.ground_hud
	var bus := RequestBus.current
	var n: int = gh.radio.request_prompt.nation_id
	var post := func() -> int:
		return bus.post(n, RoleService.Role.FIELD, RoleService.Role.PILOT, &"alarm_start", {}, 120.0)
	gh.radio_input(_pad(JOY_BUTTON_LEFT_STICK))
	var none := gh.radio.request_rows().is_empty()
	var h0 := gh.radio.panel_height()
	var first: int = post.call()
	await _step(3)
	# Anfrage kam bei offenem Gerät: die Markierung bleibt auf den Kanälen (A nimmt nichts an)
	var no_jump := gh.radio.request_rows().size() == 3 and gh.radio.req_cursor == -1 and gh.radio.panel_height() > h0
	gh.radio_input(_pad(JOY_BUTTON_LEFT_STICK))
	await _step(3)
	gh.radio_input(_pad(JOY_BUTTON_LEFT_STICK))
	var marked := gh.radio.req_cursor == 0
	gh.radio_input(_pad(JOY_BUTTON_A))
	var accepted := bus.get_request(first) == null and not gh.radio.is_open
	var second: int = post.call()
	await _step(3)
	gh.radio_input(_pad(JOY_BUTTON_LEFT_STICK))
	gh.radio_input(_pad(JOY_BUTTON_DPAD_DOWN))
	var down := gh.radio.req_cursor == 1
	var r := bus.get_request(second)
	var choice := [&""]
	bus.resolved.connect(func(_r, c): choice[0] = c)
	gh.radio_input(_pad(JOY_BUTTON_A))
	var declined: bool = r != null and bus.get_request(second) == null and choice[0] == &"decline"
	g.queue_free()
	await _step(2)
	return [none and no_jump and marked and accepted and down and declined,
		"ohne Anfrage leer %s, kein Sprung %s, markiert %s, angenommen %s, ↓ %s, abgelehnt %s" % [none, no_jump, marked, accepted, down, declined]]


func test_request_hint_names_the_device() -> Array:
	InputBindings.setup()
	var r := RequestBus.Request.new()
	r.kind = &"alarm_start"
	r.from_role = RoleService.Role.FIELD
	r.deadline_s = SimClock.now_s() + 100.0
	var keys := RequestPrompt.describe(r)
	var pad := RequestPrompt.describe(r, true)
	var ground := RequestPrompt.describe(r, true, &"crew_wheel")
	var ok := keys.contains("Y annehmen") and not keys.contains("L3") and pad.contains("L3 (Funkmenü)") \
		and not pad.contains("Y annehmen") and ground.contains("LB (Funkmenü)")
	return [ok, "%s | %s | %s" % [keys, pad, ground]]
