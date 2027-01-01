extends TestSuite
## KI-Sprache (docs/ki_sprache_nobodywho.md §4): Adapter CrewVoice mit Attrappen-Modell (CrewVoiceMock) –
## Aus = kein Knoten und unverändert, Umformulierung nur Anzeige, Prüfung (Ziffern/Englisch/Länge), Zeitlimit →
## Textbaustein, Zusammenfassen gleicher Zeilen, freie Befehle → feste Befehle (nur angebotene), Simulation und
## Sprechprotokoll unverändert (Determinismus).

const B := Nations.BLUE
const R := Nations.RED
const OPTS := [[&"follow", "Komm mit"], [&"help", "Hilf hier"], [&"deputy", "Vertritt mich (wenn ich fliege)"]]

var _prev_enabled := false


func before_each() -> void:
	_prev_enabled = CrewVoice.enabled


func after_each() -> void:
	CrewVoice.enabled = _prev_enabled
	if CrewVoice.current != null and is_instance_valid(CrewVoice.current):
		CrewVoice.current.queue_free()
	CrewVoice.current = null


func _voice(reply: Callable, delay := 0.0) -> Array:
	CrewVoice.enabled = true
	var m := CrewVoiceMock.new()
	m.reply = reply
	m.delay_s = delay
	m.tree = world.get_tree()
	var v := CrewVoice.ensure(world, m)
	return [v, m]


func test_voice_off_no_node_unchanged() -> Array:
	CrewVoice.enabled = false
	var v := CrewVoice.ensure(world, CrewVoiceMock.new())
	var shown := CrewVoice.shown(B, 3, "Jawohl, ich komme mit.")
	var menu := CrewTalkMenu.new()
	menu.options = OPTS.duplicate()
	var ok: bool = v == null and CrewVoice.current == null and shown == "Jawohl, ich komme mit." \
		and GameSettings.option("ki_sprache")[5] == "aus"
	menu.free()
	return [ok, "Knoten %s, Anzeige „%s“, Standard %s" % [v, shown, GameSettings.option("ki_sprache")[5]]]


func test_rephrase_uses_model_and_context() -> Array:
	var r := _voice(func(_s, _u): return "Jawohl, Herr Leutnant – ich folge Ihnen.")
	var v: CrewVoice = r[0]
	var m: CrewVoiceMock = r[1]
	var got := []
	v.rephrase(B, 4, &"answer", "Jawohl, ich komme mit.", {name = "Uffz. Brandt", posten = "Pilot", tut = "wartet"},
		func(t): got.append(t))
	await _step(2)
	var shown := CrewVoice.shown(B, 4, "Jawohl, ich komme mit.")
	var other := CrewVoice.shown(B, 4, "Eine andere Zeile.")
	var ok: bool = got == ["Jawohl, Herr Leutnant – ich folge Ihnen."] and shown == got[0] and other == "Eine andere Zeile." \
		and m.last_user.contains("Uffz. Brandt") and m.last_user.contains("Jawohl, ich komme mit.") \
		and m.last_system.contains("Keine Zahlen") and v.stats.ok == 1
	return [ok, "Rückruf %s, Anzeige „%s“, andere „%s“, Aufforderung „%s“" % [got, shown, other, m.last_user]]


func test_sanitize_rules() -> Array:
	var cases := {
		"Kolonne 2 rollt.": "",
		"Yes, I am ready and the plane is fine.": "",
		"Verstanden, ich übernehme.\nZweite Zeile": "Verstanden, ich übernehme.",
		"<think>hm</think>„Bin unterwegs!“": "Bin unterwegs!",
		"Meldung: Alles ruhig am Platz.": "Alles ruhig am Platz.",
		"Uffz. Brandt: Maschine klar.": "Maschine klar.",
		"x": "",
	}
	var bad := []
	for k in cases:
		var s := CrewVoice.sanitize(k, "Uffz. Brandt")
		if s != cases[k]:
			bad.append("%s → %s" % [k.c_escape(), s])
	var long := CrewVoice.sanitize("Sehr ".repeat(40))
	var ok := bad.is_empty() and long == ""
	return [ok, "falsch %s, zu lang „%s“" % [bad, long]]


func test_rejected_output_falls_back() -> Array:
	var r := _voice(func(_s, _u): return "Roger, we have 3 bandits.")
	var v: CrewVoice = r[0]
	var got := []
	v.rephrase(B, 5, &"alarm", "Alarm! Los, los!", {}, func(t): got.append(t))
	await _step(2)
	var ok: bool = got == ["Alarm! Los, los!"] and v.stats.rejected == 1 and CrewVoice.shown(B, 5, "Alarm! Los, los!") == "Alarm! Los, los!"
	return [ok, "Rückruf %s, verworfen %d" % [got, v.stats.rejected]]


func test_timeout_falls_back_and_cancels() -> Array:
	# Spielzeit (der Läufer nutzt --fixed-fps): vor dem Zeitlimit kein Rückruf, danach genau einer mit dem Textbaustein
	var r := _voice(func(_s, _u): return "Viel zu spät.", CrewVoice.TIMEOUT_S + 1.0)
	var v: CrewVoice = r[0]
	var m: CrewVoiceMock = r[1]
	var got := []
	v.rephrase(B, 6, &"landed", "Zurück. Die Maschine braucht Sprit.", {}, func(t): got.append(t))
	await world.get_tree().create_timer(CrewVoice.TIMEOUT_S - 0.3).timeout
	var early := got.size()
	await world.get_tree().create_timer(1.8).timeout
	var ok: bool = early == 0 and got == ["Zurück. Die Maschine braucht Sprit."] and v.stats.timeouts == 1 \
		and m.cancels == 1 and not v.busy \
		and CrewVoice.shown(B, 6, "Zurück. Die Maschine braucht Sprit.") == "Zurück. Die Maschine braucht Sprit."
	return [ok, "vor Limit %d, Rückrufe %s, Zeitlimit %d, Abbruch %d" % [early, got, v.stats.timeouts, m.cancels]]


func test_dedupe_queue_and_not_ready() -> Array:
	var r := _voice(func(_s, u: String): return "Neu: " + u.get_slice("„", 1).trim_suffix("“"), 0.1)
	var v: CrewVoice = r[0]
	var m: CrewVoiceMock = r[1]
	var a := []
	var b := []
	var c := []
	v.rephrase(B, 7, &"answer", "Bin dabei.", {}, func(t): a.append(t))
	v.rephrase(B, 7, &"answer", "Bin dabei.", {}, func(t): a.append(t))      # gleiche Zeile: ein Aufruf
	v.rephrase(B, 8, &"answer", "Gern, ich bleibe hier.", {}, func(t): b.append(t))   # wartet
	v.rephrase(B, 9, &"vote", "Dafür.", {}, func(t): c.append(t))             # Abstimmung bleibt wörtlich
	await world.get_tree().create_timer(0.6).timeout
	var calls := m.calls
	m.ready = false
	var d := []
	v.rephrase(B, 10, &"answer", "Verstanden, keine Vertretung.", {}, func(t): d.append(t))
	var ok: bool = a == ["Neu: Bin dabei.", "Neu: Bin dabei."] and b == ["Neu: Gern, ich bleibe hier."] and c == ["Dafür."] \
		and calls == 2 and d == ["Verstanden, keine Vertretung."]
	return [ok, "a %s, b %s, Stimme %s, Aufrufe %d, ohne Modell %s" % [a, b, c, calls, d]]


func test_command_keywords_only_offered() -> Array:
	var cases := {
		"Komm mal mit, Brandt!": &"follow",
		"Folgen Sie mir bitte.": &"follow",
		"Pack mit an!": &"help",
		"Hilf hier": &"help",
		"Übernimm mein Pult, wenn ich fliege": &"deputy",
		"Vertretung beenden": &"",        # nicht angeboten (deputy_off fehlt) → nicht das Gegenteil auslösen
		"Komm und hilf mir": &"",         # zwei gleich starke Treffer → nicht raten
		"Wie ist das Wetter?": &"",
	}
	var bad := []
	for k in cases:
		var got := CrewVoiceCommands.match_keywords(k, OPTS)
		if got != cases[k]:
			bad.append("%s → %s" % [k, got])
	var off := CrewVoiceCommands.match_keywords("Vertretung beenden", [[&"deputy_off", "Vertretung beenden"]])
	var ok := bad.is_empty() and off == &"deputy_off"
	return [ok, "falsch %s, beenden %s" % [bad, off]]


func test_command_model_checked() -> Array:
	var r := _voice(func(_s, _u): return "")
	var v: CrewVoice = r[0]
	var m: CrewVoiceMock = r[1]
	var got := []
	m.pick = func(_s, _u, _c): return "help"
	v.parse_command("Kannst du mir zur Seite stehen?", OPTS, func(k): got.append(k))
	await _step(2)
	m.pick = func(_s, _u, _c): return "deputy_off"     # nicht angeboten
	v.parse_command("Lass gut sein mit dem Pult", OPTS, func(k): got.append(k))
	await _step(2)
	m.pick = func(_s, _u, _c): return "keiner"
	v.parse_command("Wie spät ist es?", OPTS, func(k): got.append(k))
	await _step(2)
	var choices_ok: bool = m.last_user.contains("follow = Komm mit")
	var ok: bool = got == [&"help", &"", &""] and choices_ok and m.calls == 3
	return [ok, "Ergebnisse %s, Auswahl im Text %s" % [got, choices_ok]]


func test_talk_menu_text_sends_fixed_command() -> Array:
	CrewVoice.enabled = false
	var menu := CrewTalkMenu.new()
	menu.options = OPTS.duplicate()
	world.add_child(menu)
	menu.submit_text("Pack mal mit an, bitte!")
	var sent := menu.last_result
	var menu2 := CrewTalkMenu.new()
	menu2.options = OPTS.duplicate()
	world.add_child(menu2)
	menu2.submit_text("Singen Sie ein Lied!")
	var none := menu2.last_result
	menu2.queue_free()
	await _step(1)
	var ok: bool = sent != -1 and none == -1
	return [ok, "gesendet %d, unverstanden %d" % [sent, none]]


# --- Determinismus: Simulation mit und ohne KI-Sprache gleich ---------------------------------------------------

var clock: SimClock
var roster: CrewRoster


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup() -> void:
	clock = _node(SimClock.new(), "SimClock")
	_node(GroundTargetRegistry.new(), "GroundTargets")
	var eco: Economy = _node(Economy.new(), "Economy")
	var rs: RoleService = _node(RoleService.new(), "Roles")
	var bus: RequestBus = _node(RequestBus.new(), "Requests")
	var svc: IntelService = _node(IntelService.new(), "Intel")
	_node(RadioReports.new(), "Radio")
	eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	RoleDesk.create(world, clock, rs)
	Gefechtsstand.create_services(world, clock, rs, bus)
	roster = _node(CrewRoster.new(), "CrewRoster")
	roster.setup(clock, rs, [], {B: [10, 11, 12], R: [20, 21, 22]})


func _run(with_voice: bool) -> Array:
	_setup()
	var shown := [0]
	if with_voice:
		var v: CrewVoice = _voice(func(_s, _u): return "Umformuliert, Herr Leutnant.")[0]
		roster.said.connect(func(n, pid, text, concept):
			v.rephrase(n, pid, concept, text, {}, func(_t): shown[0] += 1))
	for i in 12:
		clock.advance_steps(100)
		await _step(1)
	var out := [roster.to_array(), roster.talk_log.map(func(e): return e[4]), shown[0]]
	for c in world.get_children():
		c.queue_free()
	await _step(2)
	EconomyEvents.reset()
	EntityIds.reset()
	CrewVoice.enabled = false
	return out


func test_simulation_unchanged_with_voice() -> Array:
	var a: Array = await _run(false)
	var b: Array = await _run(true)
	var ok: bool = a[0] == b[0] and a[1] == b[1] and (a[1] as Array).size() > 0 and int(b[2]) > 0
	return [ok, "Zustand gleich %s, Protokoll gleich %s (%d Zeilen), angezeigt mit KI %d" % [a[0] == b[0], a[1] == b[1],
		(a[1] as Array).size(), b[2]]]
