extends TestSuite
## Paket R6 (docs/m4_vertrag.md §3.12): Funk 1–8 (seitenweise), Rollen-Kanäle -> RoleService, Anfrage an
## den Menschen am Tisch, Anfragen im Flug mit Kurzbefehl, Treffermeldung im selben Schritt, keine Zahlen
## in Funk/HUD, Schwerpunkt-Marker, Partieende mit Auszeichnungen.

const SUITE := "fast"
const B := Nations.BLUE

var clock: SimClock
var reg: GroundTargetRegistry
var eco: Economy
var rs: RoleService
var bus: RequestBus
var svc: IntelService
var rr: RadioReports
var desk: RoleDesk


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup() -> void:
	clock = _node(SimClock.new(), "SimClock")
	reg = _node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	bus = _node(RequestBus.new(), "Requests")
	svc = _node(IntelService.new(), "Intel")
	rr = _node(RadioReports.new(), "Radio")
	eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	rr.attach()
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	desk = RoleDesk.create(world, clock, rs)


func _channels() -> Array:
	var chs := RadioChannel.default_channels()
	chs.append_array(RadioChannel.role_channels())
	return chs


func test_radio_8_channels_paged() -> Array:
	var p := RadioPanel.new()
	world.add_child(p)
	p.channels = _channels()
	RadioPanel.save_last(0)
	p.open()
	var page1 := p.entries().map(func(c): return c.number)
	p.cycle_channel(1)
	var page2 := p.entries().map(func(c): return c.number)
	p.choose(2)
	var sel := p.channel().number
	var cmds := p.entries().size()
	p.back()
	p.cycle_channel(1)
	var back1 := p.entries().map(func(c): return c.number)
	RadioPanel.save_last(0)
	var ok: bool = page1 == [1, 2, 3, 4] and page2 == [5, 6, 7, 8] and sel == 6 and cmds == 3 and back1 == [1, 2, 3, 4]
	return [ok, "Seite 1 %s, Seite 2 %s, Ziffer 2 -> Kanal %d (%d Befehle)" % [page1, page2, sel, cmds]]


func test_role_channel_ai_answers() -> Array:
	_setup()
	var chs := _channels()
	var ad := RadioRoleAdapter.new()
	ad.attach(chs, B, 1)
	var field: RadioChannel = chs[6]
	var n := field.send(field.commands[0], null)        # Alarmstart
	clock.advance_steps(1)
	var st := field.send(field.commands[2], null)       # Status?
	clock.advance_steps(1)
	var log_txt := " | ".join(field.log.map(func(e): return e.text))
	var ok: bool = field.number == 7 and n == 1 and st == 1 and desk.desk(B).alarms.size() == 1 \
		and log_txt.contains("verstanden") and log_txt.contains("Platzleitung: Alarmstart") and log_txt.contains("keine Schäden")
	return [ok, "Kanal 7: %s" % log_txt]


func test_role_channel_human_gets_request() -> Array:
	_setup()
	var chs := _channels()
	var ad := RadioRoleAdapter.new()
	ad.attach(chs, B, 1)
	rs.request_take(2, B, RoleService.Role.FIELD)       # Mitspieler am Tisch
	ad.refresh()
	var field: RadioChannel = chs[6]
	var n := field.send(field.commands[0], null)
	var open := bus.open_for(B, RoleService.Role.FIELD)
	var before: int = desk.desk(B).alarms.size()
	var ans := bus.answer(open[0].id, &"accept", 2) if not open.is_empty() else false
	clock.advance_steps(1)
	var ok: bool = field.operator_peer == 2 and n == 1 and open.size() == 1 and before == 0 and ans \
		and desk.desk(B).alarms.size() == 1
	return [ok, "Bediener %d, Anfrage offen %d, nach Annahme Alarm %d" % [field.operator_peer, open.size(), desk.desk(B).alarms.size()]]


func test_request_shortcut_in_flight() -> Array:
	_setup()
	var p := RequestPrompt.new()
	world.add_child(p)
	p.nation_id = B
	p.peer = 1
	rs.request_take(1, B, RoleService.Role.COMMAND)
	var id1 := bus.post(B, RoleService.Role.SUPPLY, RoleService.Role.COMMAND, &"escort", {convoy_id = 0}, 60.0)
	var id2 := bus.post(B, RoleService.Role.FIELD, RoleService.Role.PILOT, &"alarm_start", {}, 60.0)
	bus.post(B, RoleService.Role.FIELD, RoleService.Role.SUPPLY, &"x", {}, 60.0)   # nicht seine Rolle
	var n0 := p.open_requests().size()
	var txt := RequestPrompt.describe(p.current_request())
	var a1 := p.answer(&"decline")
	var cur := p.current_request()
	var a2 := p.answer(&"ai")
	var ok: bool = n0 == 2 and a1 and cur != null and cur.id == id2 and a2 and p.open_requests().is_empty() \
		and txt.contains(" annehmen · ") and bus.get_request(id1) == null
	return [ok, "offen %d, „%s“" % [n0, txt]]


func test_hit_report_within_3s() -> Array:
	_setup()
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var got := []
	EconomyEvents.bus().radio_report.connect(func(n, id): got.append([n, SimClock.now_tick(), RadioReports.text(rr.get_report(id))]))
	var t0 := SimClock.now_tick()
	var ev := DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 1600.0)
	ev.attacker_nation = B
	reg.apply_damage(ev)
	var blue := got.filter(func(g): return g[0] == B)
	var red := got.filter(func(g): return g[0] == Nations.RED)
	var ok: bool = blue.size() == 1 and int(blue[0][1]) - t0 <= 180 and blue[0][2] == "Raffinerie Rot beschädigt – Feind-Kriegskraft gesunken" \
		and red.size() == 1 and String(red[0][2]).begins_with("Raffinerie getroffen")
	return [ok, "Angreifer: %s; Getroffener: %s" % [blue, red]]


func test_no_stock_numbers_in_hud() -> Array:
	_setup()
	var digit := RegEx.create_from_string("[0-9]")
	var bad := []
	var samples := [[&"structure_hit", {type = &"refinery", known = true, state = 2, owner = 1}], [&"own_hit", {type = &"depot", state = 1}],
		[&"plot", {count = "einige", band = 1, heading = 123.0}], [&"vector", {count = "einige", band = 2, bearing = 300.0}],
		[&"status", {role = RoleService.Role.SUPPLY, fill = 0.37, convoys = 2}], [&"status", {role = RoleService.Role.FIELD, damaged = 3, plots = 2}],
		[&"status", {role = RoleService.Role.COMMAND, enemy = "mittel"}], [&"research_done", {name = "Hochoktan-Verfahren"}],
		[&"war_power_change", {frac = -0.3}], [&"repaired", {type = &"depot"}], [&"alarm_start", {count = 3}], [&"raid_seen", {}]]
	for smp in samples:
		var r := RadioReports.RadioReport.new()
		r.key = smp[0]
		r.args = smp[1]
		var t := RadioReports.text(r)
		if digit.search(t) != null or t == String(smp[0]):
			bad.append(t)
	# Plot-Text mit grober Anzahl enthält Spanne -> nur über count_text, Ziffern dort erlaubt? Nein: Funk nennt „2–4 Maschinen“ als Spanne
	var fm := FocusMarker.new()
	world.add_child(fm)
	rs.request_take(1, B, RoleService.Role.COMMAND)
	rs.submit(1, B, RoleService.Role.COMMAND, RoleCommand.make(RoleCommand.SET_FOCUS, {pos = Vector3(100, 0, 100), slot = 1}))
	clock.advance_steps(1)
	var ms := fm.markers()
	for m in ms:
		if digit.search(String(m.label)) != null:
			bad.append(m.label)
	var p := StrategyMap.new()
	p.setup(NationView.new(B), MapAccess.Access.VIEW, 1)
	if digit.search(p.header_text(0.0)) != null:
		bad.append(p.header_text(0.0))
	p.free()          # nie in den Baum gehängt – sonst „41 ObjectDB instances leaked“ am Ende des Testlaufs
	return [bad.is_empty() and ms.size() == 1, "Texte mit Zahlen: %s, Marker %d" % [bad, ms.size()]]


func test_match_end_screen_and_clock() -> Array:
	_setup()
	var md: MatchDirector = _node(MatchDirector.new(), "Match")
	md.setup(eco, clock)
	MatchRules.time_limit_min = 20.0
	clock.advance_steps(60)
	var t0 := MatchEndScreen.time_text(60.0)
	rs.request_take(1, B, RoleService.Role.COMMAND)
	var red_ref := eco.nation(Nations.RED).first_of(&"refinery")
	svc.observe(B, red_ref.position + Vector3(0, 800, 0), 800.0)
	rs.submit(1, B, RoleService.Role.COMMAND, RoleCommand.make(RoleCommand.SET_FOCUS, {target_id = red_ref.id, slot = 0}))
	clock.advance_steps(1)
	red_ref.take_damage(DamageEvent.make(red_ref.id, DamageEvent.Kind.BLAST, 99999.0))
	svc.observe(B, red_ref.position + Vector3(0, 800, 0), 800.0)
	var scr := MatchEndScreen.new()
	world.add_child(scr)
	scr.attach()
	clock.advance_steps(20 * 60)
	var ls := MatchEndScreen.lines(B)
	var aw := MatchEndScreen.awards(B).map(func(a): return a.name)
	var ok: bool = t0.begins_with("Schutzphase") and t0.contains("noch 19 min") and md.phase == MatchDirector.Phase.ENDED \
		and scr.visible and ls[0].contains("Zeitlimit") and aw.has("Stratege") and MatchEndScreen.time_text(1300.0) == "Partie beendet"
	return [ok, "Uhr „%s“, Ende: %s" % [t0, " | ".join(ls)]]


## M4.7 (Feedback M4.6 L17 „stimmen die Anzeigen oben rechts … steht Südwest, aber nicht bei der Basis“): Die Werte
## stimmten (Kurs = Flugrichtung des Verbands), wurden aber als Ort gelesen. Jetzt meldet die Platzleitung den Ort vom
## eigenen Platz aus (Entfernung, Richtung, Planquadrat) und ob der Verband anfliegt; kreisend ohne Kurs.
func test_plot_report_names_place_m4_7() -> Array:
	var field := Vector3(1000, 0, 2000)
	# 8 km südwestlich vom Platz (−X, +Z), fliegt nach Nordost = auf den Platz zu
	var sw := field + Vector3(-5657, 0, 5657)
	var a := {count = "2 Maschinen", band = Plot.AltBand.LOW, heading = 45.0, circling = false}
	a.merge(RadioReports.plot_place(sw, 45.0, field))
	var t1 := RadioReports.plot_text(a)
	a.merge(RadioReports.plot_place(sw, 225.0, field), true)
	a.heading = 225.0
	var t2 := RadioReports.plot_text(a)
	a.circling = true
	var t3 := RadioReports.plot_text(a)
	var over := {count = "1 Maschine", band = 0, heading = 0.0, circling = false}
	over.merge(RadioReports.plot_place(field + Vector3(300, 0, 0), 0.0, field))
	var t4 := RadioReports.plot_text(over)
	var old := RadioReports.plot_text({count = "1 Maschine", band = 0, heading = 270.0, circling = true})
	var ok := t1.contains("etwa 8 km südwestlich vom Platz") and t1.ends_with("Richtung Platz") and not t1.contains("Kurs") \
		and t2.ends_with("fliegt nach Südwest") and t3.ends_with("kreist") and not t3.contains("fliegt") \
		and t4.contains("über dem Platz") and old.contains("Kurs West")
	return [ok, "„%s“ · „%s“ · „%s“ · „%s“ · alt „%s“" % [t1, t2, t3, t4, old]]
