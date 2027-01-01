extends TestSuite
## M4 Integration (docs/m4_vertrag.md §6/§7): Partie in der echten Hauptszene (main.tscn, Szenario
## „Partie“). fast: Smoke (alle Dienste angelegt und verdrahtet, Planungstisch, Funk 1–8, Kontingent,
## Sortie startet eine echte KI-Maschine, Zeitraffer bis zum Partieende). slow: komplette Partie
## zweimal (Log-Hash gleich), Leistung der M4-Systeme je Bild.

const TEST_SUITES := {"test_match_full_twice_deterministic": "slow", "test_match_frame_cost": "slow",
	"test_match_live_strike": "slow"}

var _counter: MatchSelftest.ErrorCounter = null


func before_each() -> void:
	Game.scenario_kind = Game.SCENARIO_MATCH
	MatchSetup.zeitraffer = false
	_counter = MatchSelftest.ErrorCounter.new()
	OS.add_logger(_counter)


func after_each() -> void:
	Game.scenario_kind = &""
	MatchSetup.zeitraffer = false
	MatchSetup.config_override = {}
	CrewPlayerController.input_blocked = false
	if _counter != null:
		OS.remove_logger(_counter)
	_counter = null


func _game(frames := 30) -> Game:
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(frames)
	return g


func _free(g: Game) -> void:
	g.queue_free()
	await _step(3)


func _errors() -> String:
	return "" if _counter == null or _counter.errors.is_empty() else "; ".join(_counter.errors)


## Alle Dienste angelegt, Hooks verdrahtet, Spieler und KI im Kontingent, Darstellung da.
func test_match_smoke_services() -> Array:
	var g := await _game()
	var m := g.m4
	var miss := []
	if m == null:
		await _free(g)
		return [false, "keine Partie (MatchSetup fehlt)"]
	for pair in [["SimClock", SimClock.current], ["Registry", GroundTargetRegistry.current], ["Ordnance", OrdnanceSystem.current],
			["Economy", Economy.current], ["Convoys", ConvoyService.current], ["Build", BuildService.current],
			["Match", MatchDirector.current], ["Fires", GroundFires.current], ["Intel", IntelService.current],
			["Roles", RoleService.current], ["Requests", RequestBus.current], ["Radio", RadioReports.current],
			["RoleDesk", RoleDesk.current], ["OrdnancePlanner", OrdnancePlanner.current], ["StructureVisuals", StructureVisuals.current]]:
		if pair[1] == null:
			miss.append(pair[0])
	if not g.scenario is MatchScenario:
		miss.append("MatchScenario")
	var n_struct := m.structure_count()
	if n_struct < 16 or m.structure_visuals.visuals.size() != n_struct:
		miss.append("Gebäude %d / Darstellung %d" % [n_struct, m.structure_visuals.visuals.size()])
	if m.roads_visual == null or m.roads_visual.quads <= 0:
		miss.append("Straßen")
	if m.flak.guns.size() < 4:
		miss.append("Flak %d" % m.flak.guns.size())
	# Handler: W, A, R angemeldet; RoleDesk hüllt die W-Handler ein
	for k in [RoleCommand.DISPATCH_CONVOY, RoleCommand.QUEUE_BUILD, RoleCommand.CHOOSE_RESEARCH, RoleCommand.SET_LOADOUT,
			RoleCommand.SET_FOCUS, RoleCommand.ORDER_SPECIAL_CONVOY, RoleCommand.UNDO]:
		if not m.roles.handler_of(k).is_valid():
			miss.append("Handler " + String(k))
	# Platz-Lager = Lager der Wirtschaft, Platzwagen sind Bodenziele
	var ne := m.eco.nation(Nations.BLUE)
	if g.blue_ops.depot != ne.store(ne.first_of(&"fuel_store").id) or g.blue_ops.bunker != ne.store(ne.first_of(&"ammo_bunker").id):
		miss.append("Platz-Lager nicht gebunden")
	for v in [g.blue_ops.truck, g.blue_ops.cart]:
		if not v.get_children().any(func(c): return c is VehicleTarget):
			miss.append("VehicleTarget " + v.name)
	# Kontingent: jede Maschine in der Welt hält eine; KI wartet abgestellt
	var bp := ne.aircraft
	var rp := m.eco.nation(Nations.RED).aircraft
	var sc := g.scenario as MatchScenario
	if not bp.in_use.has(g.player_aircraft.entity_id) or bp.in_use.size() != 1 + sc.wingmen.size() \
			or rp.in_use.size() != sc.enemies.size() or bp.operational() != 7 or rp.operational() != 7:
		miss.append("Kontingent Blau %s / Rot %s" % [str(bp.to_array()), str(rp.to_array())])
	for br in sc.brains + sc.wing_brains:
		if br.airfield == null or not br.airfield.launch_hold:
			miss.append("Startsperre " + br.name)
	# Funk 1–8 und Planungstisch
	if g.hud.ground_hud.channels.size() != 8:
		miss.append("Funkkanäle %d" % g.hud.ground_hud.channels.size())
	if m.table == null or m.table.point == null or m.table.point.get_action(PlanningTable.ACTION_ID).is_empty():
		miss.append("Planungstisch")
	elif m.post == null or not Workplaces.in_area(m.post.to_local(m.table.global_position)):
		miss.append("Tisch nicht im Gefechtsstand")      # M4.9/M4.9b: im Büro-Anbau hinter der (größeren) Halle
	if m.hud == null or m.hud.prompt == null or m.hud.end_screen == null:
		miss.append("MatchHud")
	var err := _errors()
	if err != "":
		miss.append("Fehler: " + err)
	await _free(g)
	return [miss.is_empty(), "fehlt: %s" % str(miss) if not miss.is_empty() else "Gebäude %d, Flak %d, Kanäle 8" % [n_struct, 4]]


## Planungstisch: öffnen (Kontext PLAN, Figur steht, Karte mit KI-Vorschlag), Rolle Nachschub
## übernehmen, Befehl über die Karte, schließen (zurück zum Sitz-Kontext).
func test_match_planning_table() -> Array:
	var g := await _game()
	var m := g.m4
	var t := m.table
	t.open_for(1, null)
	await _step(2)
	var ctx_plan: bool = g.session.context == InputBindings.Context.PLAN and CrewPlayerController.input_blocked
	var map := t.map
	var has_ai := map != null and map.nation_ai != null
	var is_lagetisch: bool = map != null and map.lagetisch and m.council.is_present(1, Nations.BLUE)
	var no_selector: bool = map != null and map.get_node_or_null("Handover") == null   # M4.7 (L5): Zettel am Steckbrett
	t.close()
	await _step(2)
	# Gefechtsstand: Rolle am Steckbrett übernehmen, Tagesarbeit an der Schreibstube (Nachschub)
	var peg: Interactable = m.post.peg_board.rows[RoleService.Role.SUPPLY].point
	peg.performed.emit(PegBoardVisual.ACT_HANG, null)
	var occ := m.roles.occupant(Nations.BLUE, RoleService.Role.SUPPLY)
	m.post.peg_board.cycle_handover(1)
	var slip_ok := m.handover_policy == RoleService.Policy.SPARING and no_selector
	var wp: Workplace = m.post.workplace(Workplaces.SUPPLY)
	wp.open_for(1, null)
	await _step(2)
	var ctx_wp: bool = g.session.context == InputBindings.Context.PLAN and CrewPlayerController.input_blocked
	var fs := m.eco.nation(Nations.BLUE).first_of(&"fuel_store")
	var r := wp.request(1, RoleCommand.make(RoleCommand.SET_MIN_STOCK, {store_id = fs.id, good = Goods.AVGAS, amount = 3000.0}))
	m.clock.advance_steps(1)
	var applied := m.roles.action_log.any(func(e): return e.kind == RoleCommand.SET_MIN_STOCK and e.ok and e.peer == 1)
	wp.close()
	await _step(2)
	var back: bool = g.session.context == InputBindings.Context.FLIGHT and not CrewPlayerController.input_blocked
	var ok := ctx_plan and has_ai and is_lagetisch and occ == 1 and ctx_wp and r == RoleService.Result.OK \
		and applied and back and slip_ok and _errors() == ""
	await _free(g)
	return [ok, "PLAN %s, KI-Vorschlag %s, Lagetisch %s, Übergabezettel %s, Steckbrett → Inhaber %d, Arbeitsplatz PLAN %s, Befehl %s/%s, zurück %s %s" % [
		ctx_plan, has_ai, is_lagetisch, slip_ok, occ, ctx_wp, r, applied, back, _errors()]]


## Sortie -> echte KI-Maschine: Einteilung, Startsperre fällt, Maschine rollt los; Verlust bucht ab.
func test_match_sortie_launches_ai() -> Array:
	var g := await _game()
	var m := g.m4
	var sp := SquadronPlanner.of(Nations.RED)
	var s := Sortie.new()
	s.kind = Sortie.Kind.PATROL
	s.target_pos = (g.scenario as MatchScenario).field_center(g.scenario.red_field) + Vector3(0, 1200, 0)
	s.window_start_s = 0.0
	s.window_end_s = 600.0
	var id := sp.add(s)
	s.state = Sortie.State.EN_ROUTE
	sp.want[id] = 1
	m.dispatcher.update()
	var e: Dictionary = {}
	for x in m.dispatcher.entries(Nations.RED):
		if x.sortie == s:
			e = x
	var assigned := not e.is_empty() and s.aircraft_ids.size() == 1 and not (e.brain as AIPilotBrain).airfield.launch_hold
	# losrollen (Motor an, Rollen) – nach dem Tanken bzw. spätestens nach der Notstart-Zeit
	var moved := false
	for i in 150:
		await _step(30)
		if not e.is_empty() and (e.brain as AIPilotBrain).airfield.phase != AirfieldPhases.Phase.PARKED:
			moved = true
			break
	var phase_txt: String = (e.brain as AIPilotBrain).airfield.phase_name() if not e.is_empty() else "-"
	# Verlust: Kontingent bucht ab, Sortie wird frei
	var pool := m.eco.nation(Nations.RED).aircraft
	var a: Aircraft = e.aircraft if not e.is_empty() else null
	var lost_before := pool.lost
	if a != null:
		g.spawn_manager._schedule(a)
	var lost_ok := pool.lost == lost_before + 1 and a != null and not pool.in_use.has(a.entity_id)
	# Neustart nur mit freier Maschine: Hangar hat 3 -> Freigabe, Kontingent wieder belegt
	var gate: bool = bool(g.spawn_manager.spawn_gate.call(a)) if a != null else false
	var ok: bool = assigned and moved and lost_ok and gate and pool.in_use.has(a.entity_id) and _errors() == ""
	await _free(g)
	return [ok, "eingeteilt %s, losgerollt %s (%s), Verlust %s, Neustart %s %s" % [assigned, moved, phase_txt, lost_ok, gate, _errors()]]


## Kurze Partie im Zeitraffer (35 min Tempo schnell) in der echten Szene: endet regulär, beide greifen an.
func test_match_short_timelapse() -> Array:
	var r: Dictionary = await MatchSelftest.run(get_tree(), {seed = 2, tempo = "schnell", limit_min = 35.0})
	var c := MatchSelftest.check(r)
	return c


## Komplette Partie (75 min) zweimal mit gleichem Seed: regulär beendet, gleiche Log-Hashes.
func test_match_full_twice_deterministic() -> Array:
	var r1: Dictionary = await MatchSelftest.run(get_tree(), {seed = 1, tempo = "schnell", limit_min = 75.0})
	var r2: Dictionary = await MatchSelftest.run(get_tree(), {seed = 1, tempo = "schnell", limit_min = 75.0})
	var c1 := MatchSelftest.check(r1)
	var c2 := MatchSelftest.check(r2)
	var same: bool = r1.hash == r2.hash and r1.hash != 0
	return [c1[0] and c2[0] and same, "Hash %d/%d; %s" % [r1.hash, r2.hash, c1[1]]]


## Leistung: Zusatzkosten der M4-Systeme je Physikbild (Hauptthread). Ziel Mittel < 1,5 ms,
## Spitze < 4 ms. Gemessen in laufender Partie nach 20 min Zeitraffer (Kolonnen unterwegs).
func test_match_frame_cost() -> Array:
	var g := await _game()
	var m := g.m4
	m.clock.advance_steps(1200)
	await _step(10)
	var r := await MatchPerf.measure(self, m, 1200)
	await _free(g)
	var ok: bool = r.mean_ms < 1.5 and r.max_ms < 4.0 and _errors() == ""
	return [ok, MatchPerf.text(r) + (" " + _errors() if _errors() != "" else "")]


## Echter Jabo-Angriff der KI: Rot kennt die blaue Raffinerie, Sortie STRIKE mit 250 kg, Bodenpersonal
## lädt, Maschine startet, fliegt hin und trifft (Raffinerie beschädigt oder Bombe abgeworfen).
func test_match_live_strike() -> Array:
	var g := await _game(10)
	var m := g.m4
	var ref := m.eco.nation(Nations.BLUE).first_of(&"refinery")
	m.intel.observe_ex(Nations.RED, ref.position + Vector3(0, 800, 0), 800.0, IntelService.Source.RECON_FLIGHT, 1.0, true)
	var sp := SquadronPlanner.of(Nations.RED)
	var s := Sortie.new()
	s.kind = Sortie.Kind.STRIKE
	s.target_id = ref.id
	s.target_pos = ref.position
	s.loadout = StoresState.Loadout.JABO_HEAVY
	s.window_start_s = 0.0
	s.window_end_s = 3600.0
	var id := sp.add(s)
	s.state = Sortie.State.EN_ROUTE
	sp.want[id] = 1
	# M4.7: Abwurf-Kette prüfen, nicht das Flak-Würfelglück – ob die Flak den Angreifer kurz vor dem Abwurf
	# trifft (Zelle 25 % → Rückflug), hing nur vom Startzeitpunkt ab (Bodenabfertigung). Eigene Flak ruht.
	var quiet := 0
	for fg in get_tree().root.find_children("*", "", true, false):
		if fg is FlakGun and (fg as FlakGun).nation_id == Nations.BLUE:
			fg.process_mode = Node.PROCESS_MODE_DISABLED
			quiet += 1
	var released := [false]
	m.ordnance.released.connect(func(_b, _d, _sh): released[0] = true)
	var t := 0.0
	var loaded := false
	while t < 900.0:
		await _step(60)
		t += 1.0
		for e in m.dispatcher.entries(Nations.RED):
			if e.sortie == s and (e.aircraft as Aircraft).stores != null and not (e.aircraft as Aircraft).stores.is_empty():
				loaded = true
		if ref.state != Structure.State.INTACT or (released[0] and m.ordnance.active_count() == 0):
			break
	var ok: bool = loaded and released[0] and _errors() == ""
	var st: String = ["intakt", "beschädigt", "zerstört"][ref.state]
	await _free(g)
	return [ok, "geladen %s, abgeworfen %s, Raffinerie %s nach %.0f s (Flak Blau ruht: %d) %s" % [loaded, released[0], st, t, quiet, _errors()]]


## Bomben für die eigene Maschine: Werkstatt am Tisch übernehmen, SET_LOADOUT (Jabo leicht) über die
## Karte, OrdnancePlanner legt die Lade-Jobs für die abgestellte Spieler-Maschine an.
func test_match_player_loadout_jobs() -> Array:
	var g := await _game(60)
	var m := g.m4
	var pl := g.player_aircraft
	# Gefechtsstand: Werkstatt am Steckbrett übernehmen, Ausrüstung im Werkstattbüro
	var took := PegBoard.hang(m.roles, 1, Nations.BLUE, RoleService.Role.WORKSHOP)
	var wp: Workplace = m.post.workplace(Workplaces.WORKSHOP)
	wp.open_for(1, null)
	await _step(2)
	var acts: Array = wp.content(1).actions
	var offered := acts.any(func(x): return x.get("cmd", {}).get("kind", &"") == RoleCommand.SET_LOADOUT \
		and int(x.cmd.get("aircraft_id", 0)) == pl.entity_id)
	var r := wp.request(1, RoleCommand.make(RoleCommand.SET_LOADOUT,
		{aircraft_id = pl.entity_id, loadout = StoresState.Loadout.JABO_LIGHT}))
	m.clock.advance_steps(1)
	wp.close()
	m.ordnance_planner.tick()
	var jobs := JobBoard.current.open_jobs(pl).filter(func(j): return j is LoadOrdnanceJob)
	var ok: bool = took == RoleService.Result.OK and offered and r == RoleService.Result.OK \
		and not m.ordnance_planner.order_of(pl.entity_id).is_empty() and jobs.size() >= 2 and _errors() == ""
	await _free(g)
	return [ok, "übernommen %s, angeboten %s, Befehl %s, Jobs %d %s" % [took, offered, r, jobs.size(), _errors()]]


## M4.7 (Feedback M4.4 L13 „Runde im Hangar starten, nicht im Flieger“, PO 23.12.): Die Partie beginnt zu Fuß im
## Gefechtsstand – Figur vor dem Steckbrett (Vorderseite, Blick aufs Brett), in der ersten Halle; Cockpit leer,
## Kontext CREW, Boden-HUD an; die eigene Maschine steht am Platz (Startbetankung PO-Entscheidung 6) und lässt sich besteigen.
func test_match_starts_on_foot_in_hall_m4_7() -> Array:
	Game.match_start_in_hall = true
	var g := await _game(40)
	Game.match_start_in_hall = false
	var m := g.m4
	if m == null or m.post == null:
		await _free(g)
		return [false, "kein Gefechtsstand"]
	var crew: CrewCharacter = g.crew
	var pb: Node3D = m.post.peg_board
	var ctx_ok := g.session.context == InputBindings.Context.CREW and g.session.seat == crew.crew_seat
	var cockpit_empty := g.player_aircraft.pilot_seat.controller == null
	var local := pb.to_local(crew.global_position)
	var in_front := local.z > 0.8 and local.z < 2.6 and absf(local.x) < 1.2
	var hall: Node3D = g.blue_ops.get_node("hangar")
	var hl := hall.to_local(crew.global_position)
	# M4.9: Start im Büro-Anbau hinter der Halle (vor dem Steckbrett gleich hinter der Tür)
	var in_hall := Workplaces.in_area(m.post.to_local(crew.global_position)) and hl.z > AirfieldOps.HANGAR_BACK_Z
	var look := CrewCharacter.yaw_forward(crew.look_yaw)
	var faces := look.dot(-pb.global_transform.basis.z) > 0.9
	var fuel := g.player_aircraft.damage.fuel.fraction() if g.player_aircraft.damage != null and g.player_aircraft.damage.fuel != null else 0.0
	var visible := crew.visible and g.hud.ground_hud.visible
	crew.global_position = g.player_aircraft.pilot_seat.entry_position()
	await _step(2)
	var enter := g.seat_service.request_enter(g.session.peer_id, crew, g.player_aircraft.pilot_seat)
	await _step(3)
	var flies := g.session.context == InputBindings.Context.FLIGHT
	var ok := ctx_ok and cockpit_empty and in_front and in_hall and faces and fuel >= MatchRules.first_fuel - 0.01 and visible \
		and enter == SeatService.Result.OK and flies and _errors() == ""
	await _free(g)
	return [ok, "zu Fuß %s, Cockpit leer %s, vor dem Brett %s (%s), im Anbau %s, Blick aufs Brett %s, Tank %.2f, sichtbar %s, Einsteigen %d → Flug %s %s" % [
		ctx_ok, cockpit_empty, in_front, local, in_hall, faces, fuel, visible, enter, flies, _errors()]]


## M4.9 (PO 25.12.): echte Partie mit Hallen-Aufstellung – Spieler zu Fuß im Anbau, jede Maschine (Spieler, KI Blau,
## KI Rot) steht in einer Halle ihres Platzes (verteilt), Motor gesperrt, eine KI mit Auftrag bestellt den Schlepper,
## Funk Kanal 4 kennt „Hinausschleppen“, keine Fehler im Log.
func test_match_aircraft_in_halls_m4_9() -> Array:
	Game.match_start_in_hall = true
	HangarService.start_in_hall = true
	var g := await _game(40)
	Game.match_start_in_hall = false
	HangarService.start_in_hall = false
	var m := g.m4
	if m == null or m.post == null or g.blue_ops == null or g.blue_ops.hangars == null:
		await _free(g)
		return [false, "keine Partie/Hallen"]
	var all_in := HangarService.in_hall(g.player_aircraft)
	var halls := {}
	var sc := g.scenario as MatchScenario
	var fleet: Array = sc.fleet(Nations.BLUE) + sc.fleet(Nations.RED)
	for pair in fleet:
		var a: Aircraft = pair[0]
		var hs := HangarService.for_aircraft(a)
		all_in = all_in and hs != null and hs.hall_of(a) >= 0
		if hs != null:
			halls["%d:%d" % [hs.layout.airfield_index, hs.hall_of(a)]] = true
	var blocked := HangarService.engine_block(g.player_aircraft) != ""
	var in_annex := Workplaces.in_area(m.post.to_local(g.crew.global_position))
	var ai: Array = sc.fleet(Nations.BLUE)[0] if not sc.fleet(Nations.BLUE).is_empty() else []
	var asked := false
	if not ai.is_empty():
		(ai[1] as AIPilotBrain).airfield.launch_hold = false
		await _step(40)
		asked = HangarService.is_pending(ai[0])
	var radio := g.hud.ground_hud.channels.any(func(c): return (c as RadioChannel).commands.any(func(k): return k.id == &"tow_out"))
	var ok: bool = all_in and halls.size() >= 4 and blocked and in_annex and asked and radio and _errors() == ""
	await _free(g)
	return [ok, "alle in Hallen %s (Hallen benutzt %d, %d KI-Maschinen), Motor gesperrt %s, Spieler im Anbau %s, KI bestellt Schlepper %s, Funk %s %s" % [
		all_in, halls.size(), fleet.size(), blocked, in_annex, asked, radio, _errors()]]


## M4.11 S7: Zwei Partien nacheinander in derselben Sitzung (Rückkehr ins Menü = AppShutdown.reset_session):
## gleiche Flugzeug- und Boden-Ids wie in der ersten (früher liefen beide Zähler weiter → Hash/Netz-Ids falsch).
func _ids_of(g: Game) -> Array:
	var air := []
	for e in g.m4.dispatcher.entries(Nations.BLUE):
		air.append((e.aircraft as Aircraft).entity_id)
	var ground := []
	for s: Structure in Economy.current.nation(Nations.BLUE).structures:
		ground.append(s.id)
	return [g.player_aircraft.entity_id if g.player_aircraft != null else -1, air, ground]


func test_second_match_same_ids() -> Array:
	var g1 := await _game(10)
	var a := _ids_of(g1)
	await _free(g1)
	AppShutdown.reset_session()
	Game.scenario_kind = Game.SCENARIO_MATCH
	var g2 := await _game(10)
	var b := _ids_of(g2)
	await _free(g2)
	var ok: bool = a == b and not (a[2] as Array).is_empty()
	return [ok, "Partie 1 %s / Partie 2 %s" % [str(a).left(120), str(b).left(120)]]
