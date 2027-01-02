extends TestSuite
## M3.5: Befehlsrad überarbeitet – Fahrzeuge rufen / zurückschicken, einzelne Mechaniker beauftragen
## (Tanken, Aufmunitionieren, Reparieren, Voll abfertigen), danach Aufräumen (Schlauch ein, Klappen
## zu, Wagen zum Stellplatz, Figur zum Crew-Platz), Selbstbedienung (Automatik aus) und Meldungen.

const StubCrew := preload("res://tests/suites/ai_ground/stub_crew.gd")
const C := GroundCrewBrain.Command


func _setup() -> Dictionary:
	var a := _spawn(true)
	a.damage.fuel.set_fraction(0.2)
	a.weapons.set_ammo_fraction(0.0)
	var tz := DamageModel.Zone.TAIL
	a.damage.hp[tz] = a.damage.hp_max[tz] * 0.7
	var board := JobBoard.new()
	board.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	world.add_child(board)
	var disp := GroundCrewDispatch.new()
	disp.board = board
	disp.depot = FuelDepot.new()
	disp.store = AmmoBunker.new()
	disp.aircraft = [a]
	disp.nation_id = a.nation_id
	var side := Vector3(a.global_transform.basis.x.x, 0.0, a.global_transform.basis.x.z).normalized()
	disp.depot_pos = a.global_position + side * -60.0
	disp.depot.position = disp.depot_pos
	disp.truck_pos = disp.depot_pos + Vector3(0, 0, 8)
	disp.crew_spawn = a.global_position + side * -20.0
	world.add_child(disp)
	var svc := SeatService.new()
	world.add_child(svc)
	var said := []
	disp.crew_report.connect(func(t, _b, _c): said.append(t))
	return {a = a, board = board, disp = disp, side = side, said = said}


func _crew(s: Dictionary, mode: int, start: Vector3, nm := "Mechaniker A") -> GroundCrewBrain:
	var br := GroundCrewBrain.new()
	br.dispatch = s.disp
	br.board = s.board
	br.force_mode = mode
	br.sim_pos = start
	var c := StubCrew.new()
	c.name = nm
	world.add_child(c)
	c.global_position = start
	c.add_child(br)
	c.crew_seat.possess(br)
	s.disp.crews.append(br)
	return br


func _vehicles(s: Dictionary) -> Array:
	var t := FuelTruck.create(2000.0)
	world.add_child(t)
	t.place(s.disp.truck_pos, 0.0)
	t.depot = s.disp.depot
	s.disp.fuel_truck = t
	var cart := AmmoCart.new()
	world.add_child(cart)
	cart.place(s.disp.truck_pos + Vector3(0, 0, -12), 0.0)
	s.disp.ammo_cart = cart
	s.disp.set_home(t, t.global_position)
	s.disp.set_home(cart, cart.global_position)
	return [t, cart]


func _run(max_t: float, until: Callable) -> float:
	var t := 0.0
	while t < max_t:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if until.call():
			break
	return t


func _home_d(s: Dictionary, v: Node3D) -> float:
	var h: Vector3 = s.disp.home_of(v)
	return Vector2(v.global_position.x - h.x, v.global_position.z - h.z).length()


func _spawn_d(br: GroundCrewBrain, s: Dictionary) -> float:
	var p := br.position_now()
	var q: Vector3 = s.disp.crew_spawn
	return Vector2(p.x - q.x, p.z - q.z).length()


## „Tankwagen kommen“: ein freier Mechaniker fährt den Wagen neben die Maschine (Schlauch reicht),
## steigt aus; die Maschine ist danach in Selbstbedienung (KI nimmt ihre Jobs nicht).
func test_call_truck() -> Array:
	var s := _setup()
	var vs := _vehicles(s)
	var t: FuelTruck = vs[0]
	var br := _crew(s, 0, s.disp.truck_pos + Vector3(4, 0, 0))
	var n: int = s.disp.command(C.CALL_TRUCK, s.a)
	var tt := await _run(60.0, func(): return br._leg_for == "" and br.in_vehicle() == null and _home_d(s, t) > 8.0)
	await _step(30)
	var cap: Vector3 = s.a.service_point(ServiceMarkers.SVC_FUEL_CAP)
	var d := t.global_position.distance_to(cap)
	var reserved: Array = s.board.open_jobs(s.a).filter(func(j): return j.reserved)
	var ai_took: bool = s.board.open_jobs(s.a).any(func(j): return j.worker != null)
	var ready: bool = s.said.any(func(x): return String(x).contains("steht bereit"))
	var ok: bool = n == 1 and d < FuelTruck.HOSE_LENGTH and br.in_vehicle() == null and s.disp.is_self_service(s.a) \
		and not reserved.is_empty() and not ai_took and ready
	return [ok, "%.1f s, Wagen %.1f m vom Deckel, reserviert %d, KI arbeitet %s, Meldungen %s" % [tt, d,
		reserved.size(), ai_took, str(s.said)]]


## „Tankwagen zurück“: Schlauch liegt am Boden -> einrollen, zum Stellplatz fahren, zu Fuß zurück.
## M3.18 (Feedback G2): Mit angekoppeltem Schlauch wird der Befehl nicht mehr abgelehnt – der
## Mechaniker geht zum Tankstutzen, koppelt ab, rollt ein und fährt dann zurück.
func test_send_truck_home() -> Array:
	var s := _setup()
	var vs := _vehicles(s)
	var t: FuelTruck = vs[0]
	t.place(s.a.global_position + s.side * 8.0, 0.0)
	var br := _crew(s, 1, s.disp.crew_spawn)
	s.disp.set_self_service(s.a, true)          # Spieler hat selbst getankt (Automatik aus)
	t.hose.couple(s.a, ServiceMarkers.aircraft_point(s.a, ServiceMarkers.SVC_FUEL_CAP))
	var n1: int = s.disp.command(C.TRUCK_HOME, null)
	var tt1 := await _run(240.0, func(): return br._leg_for == "")
	var detached := not t.hose.is_coupled() and t.hose.stowed and _home_d(s, t) < GroundCrewBrain.HOME_R
	var no_refuse: bool = not s.said.any(func(x): return String(x).contains("erst abkoppeln"))
	# Schlauch liegt am Boden (abgekoppelt, nicht eingerollt)
	t.place(s.a.global_position + s.side * 8.0, 0.0)
	t.hose.couple(s.a, ServiceMarkers.aircraft_point(s.a, ServiceMarkers.SVC_FUEL_CAP))
	t.hose.uncouple()
	var lying := not t.hose.stowed
	var n: int = s.disp.command(C.TRUCK_HOME, null)
	var tt := await _run(240.0, func(): return br._leg_for == "")
	var ok: bool = n1 == 1 and detached and no_refuse and lying and n == 1 and t.hose.stowed \
		and _home_d(s, t) < GroundCrewBrain.HOME_R and _spawn_d(br, s) < 2.0 and br.in_vehicle() == null
	return [ok, "angekoppelt: abgekoppelt+zurück %s nach %.0f s; liegend: %.0f s, Schlauch ein %s, Wagen %.1f m vom Stellplatz, Figur %.1f m, %s" % [
		detached, tt1, tt, t.hose.stowed, _home_d(s, t), _spawn_d(br, s), str(s.said)]]


## „Munitionswagen kommen“ und „Munitionswagen zurück“.
func test_call_and_send_cart() -> Array:
	var s := _setup()
	var vs := _vehicles(s)
	var cart: AmmoCart = vs[1]
	var br := _crew(s, 1, s.disp.crew_spawn)
	var n1: int = s.disp.command(C.CALL_CART, s.a)
	await _run(120.0, func(): return br._leg_for == "")
	var hatch: Vector3 = s.a.service_point(ServiceMarkers.SVC_GUN_HATCH_L)
	var d := Vector2(cart.global_position.x - hatch.x, cart.global_position.z - hatch.z).length()
	var n2: int = s.disp.command(C.CART_HOME, null)
	await _run(120.0, func(): return br._leg_for == "")
	var ok: bool = n1 == 1 and n2 == 1 and d < GroundCrewBrain.CART_MAX and _home_d(s, cart) < GroundCrewBrain.HOME_R
	return [ok, "Wagen an der Klappe %.1f m, danach %.1f m vom Stellplatz" % [d, _home_d(s, cart)]]


## Einzelauftrag: Mechaniker A tankt (B arbeitet nicht mit), danach Schlauch ein, Wagen zurück.
func _order(cmd: int) -> Dictionary:
	var s := _setup()
	var vs := _vehicles(s)
	var a_br := _crew(s, 1, s.disp.crew_spawn, "Mechaniker A")
	var b_br := _crew(s, 1, s.disp.crew_spawn + Vector3(0, 0, 2.5), "Mechaniker B")
	var b_worked := [false]
	await _step(30)
	var n: int = s.disp.command(cmd, s.a, a_br)
	var tt := await _run(400.0, func():
		for j in s.board.open_jobs(s.a):
			if j.worker == b_br.body():
				b_worked[0] = true
		return not a_br.ordered and a_br._leg_for == "")
	return {s = s, t = vs[0], cart = vs[1], a = a_br, b = b_br, n = n, tt = tt, b_worked = b_worked[0]}


func test_order_fuel_and_tidy() -> Array:
	var r := await _order(C.FUEL_ONLY)
	var s: Dictionary = r.s
	var t: FuelTruck = r.t
	var ok: bool = r.n == 1 and s.a.damage.fuel.fraction() > 0.99 and s.a.weapons.ammo() == 0 and not r.b_worked \
		and t.hose.stowed and not t.hose.is_coupled() and _home_d(s, t) < GroundCrewBrain.HOME_R \
		and _spawn_d(r.a, s) < 2.0 and s.said.any(func(x): return String(x).contains("Tanken erledigt"))
	return [ok, "%.0f s, Tank %.2f, B half %s, Schlauch ein %s, Wagen %.1f m, %s" % [r.tt, s.a.damage.fuel.fraction(),
		r.b_worked, t.hose.stowed, _home_d(s, t), str(s.said)]]


func test_order_ammo_and_tidy() -> Array:
	var r := await _order(C.AMMO_ONLY)
	var s: Dictionary = r.s
	var a: Aircraft = s.a
	var hatches_closed: bool = s.board.jobs_for(a).filter(func(j): return j is RearmJob).all(func(j): return j.is_done())
	var ok: bool = r.n == 1 and a.weapons.ammo() == a.weapons.ammo_max() and a.damage.fuel.fraction() < 0.21 \
		and not r.b_worked and hatches_closed and _home_d(s, r.cart) < GroundCrewBrain.HOME_R and _spawn_d(r.a, s) < 2.0
	return [ok, "%.0f s, Munition %d, Klappen zu %s, B half %s, Wagen %.1f m" % [r.tt, a.weapons.ammo(),
		hatches_closed, r.b_worked, _home_d(s, r.cart)]]


func test_order_repair_and_tidy() -> Array:
	var r := await _order(C.REPAIR)
	var s: Dictionary = r.s
	var a: Aircraft = s.a
	var tz := DamageModel.Zone.TAIL
	var ok: bool = r.n == 1 and is_equal_approx(a.damage.hp[tz], a.damage.hp_max[tz]) and a.weapons.ammo() == 0 \
		and not r.b_worked and _spawn_d(r.a, s) < 2.0
	return [ok, "%.0f s, Leitwerk %.0f/%.0f, B half %s" % [r.tt, a.damage.hp[tz], a.damage.hp_max[tz], r.b_worked]]


func test_order_full_and_tidy() -> Array:
	var r := await _order(C.FULL_SERVICE)
	var s: Dictionary = r.s
	var a: Aircraft = s.a
	var ok: bool = r.n == 1 and a.damage.fuel.fraction() > 0.99 and a.weapons.ammo() == a.weapons.ammo_max() \
		and not r.b_worked and r.t.hose.stowed and _home_d(s, r.t) < GroundCrewBrain.HOME_R \
		and _home_d(s, r.cart) < GroundCrewBrain.HOME_R and _spawn_d(r.a, s) < 2.0
	return [ok, "%.0f s, Tank %.2f, Munition %d, Wagen %.1f/%.1f m, %s" % [r.tt, a.damage.fuel.fraction(),
		a.weapons.ammo(), _home_d(s, r.t), _home_d(s, r.cart), str(s.said)]]


## Statuszeile „Mechaniker A: tankt – 60 %“ während der Arbeit; „Automatik“ hebt Selbstbedienung auf.
func test_status_and_auto() -> Array:
	var s := _setup()
	_vehicles(s)
	var br := _crew(s, 1, s.disp.crew_spawn)
	await _step(30)
	s.disp.command(C.FUEL_ONLY, s.a, br)
	var seen := [""]
	await _run(200.0, func():
		var st := br.status()
		if st.text == "tankt" and st.progress > 0.3:
			seen[0] = CrewPanel.row_text({name = br.crew_name(), text = st.text, progress = st.progress})
		return seen[0] != "")
	var self_on: bool = s.disp.is_self_service(s.a)
	s.disp.command(C.AUTO, s.a, br)
	await _run(400.0, func(): return s.board.is_serviced(s.a) and s.a.weapons.ammo() == s.a.weapons.ammo_max())
	var ok: bool = seen[0] == "Mechaniker A: tankt" and self_on and not s.disp.is_self_service(s.a) \
		and s.a.weapons.ammo() == s.a.weapons.ammo_max()
	return [ok, "Zeile „%s“, Handbetrieb %s, danach Automatik versorgt %s" % [seen[0], self_on, s.board.is_serviced(s.a)]]


## Funk (M3.5): Aufträge ohne Mechaniker-Wahl gehen an einen freien Mechaniker; Meldepunkte in
## grober Sprache je Kanal (Start, halb, fertig), „Status?“ ohne Prozente.
func test_auto_assign_and_milestones() -> Array:
	var s := _setup()
	_vehicles(s)
	var a_br := _crew(s, 1, s.disp.crew_spawn, "Mechaniker A")
	var b_br := _crew(s, 1, s.disp.crew_spawn + Vector3(0, 0, 2.5), "Mechaniker B")
	s.disp.set_self_service(s.a, true)            # keine Automatik-Jobs
	await _step(30)
	a_br.command(C.PAUSE, null)                   # A ist beschäftigt (Pause) -> B ist frei
	var said := []
	s.disp.crew_report.connect(func(t, _b, c): said.append([c, t]))
	var n: int = s.disp.command(C.FUEL_ONLY, s.a)
	var who_b := b_br.ordered and not a_br.ordered
	var mid := [""]
	await _run(300.0, func():
		if mid[0] == "" and s.a.damage.fuel.fraction() > 0.6:
			mid[0] = s.disp.status_text(&"fuel", s.a)
		return not b_br.ordered and b_br._leg_for == "")
	var fuel_lines: Array = said.filter(func(x): return x[0] == &"fuel").map(func(x): return x[1])
	var has := func(t: String) -> bool: return fuel_lines.any(func(x): return String(x).contains(t))
	var no_pct: bool = said.all(func(x): return not String(x[1]).contains("%"))
	var ok: bool = n == 1 and who_b and has.call("Fange an zu tanken") and has.call("Halb voll") \
		and has.call("Tank voll") and no_pct and not mid[0].contains("%") and mid[0].begins_with("Tanke noch")
	return [ok, "an B %s, Kanal fuel %s, Status „%s“" % [who_b, fuel_lines, mid[0]]]


## Kanal Reparatur: Mechaniker rufen (wartet an der Maschine), wegschicken; Kanal 4: alle wegschicken.
func test_mechanic_call_send_and_all_home() -> Array:
	var s := _setup()
	var vs := _vehicles(s)
	var br := _crew(s, 1, s.disp.crew_spawn)
	await _step(10)
	(vs[0] as FuelTruck).place(s.a.global_position + s.side * 8.0, 0.0)
	var n1: int = s.disp.command(C.CALL_MECH, s.a)
	await _run(120.0, func(): return br._leg_for == "")
	var at_ac: float = br.position_now().distance_to(s.a.global_position)
	var standby: bool = br.command_kind == C.STANDBY and br.status().text == "wartet an der Maschine"
	var n2: int = s.disp.command(C.MECH_HOME, s.a)
	await _run(120.0, func(): return br._leg_for == "")
	var home1 := _spawn_d(br, s)
	var n3: int = s.disp.command(C.ALL_HOME, s.a)
	await _run(200.0, func(): return br._leg_for == "")
	var ok: bool = n1 == 1 and at_ac < 4.0 and standby and n2 == 1 and home1 < 2.0 and n3 == 1 \
		and _home_d(s, vs[0]) < GroundCrewBrain.HOME_R and s.disp.is_self_service(s.a)
	return [ok, "an der Maschine %.1f m, Bereitschaft %s, zurück %.1f m, Tankwagen %.1f m vom Stellplatz" % [
		at_ac, standby, home1, _home_d(s, vs[0])]]


## M3.15 (Tester-Feedback 16-09-36 „fahrzeug steck“): Munitionswagen steht mit der Nase dicht vor
## dem Leitwerk, der Stellplatz liegt seitlich – vorher bremste er unbegrenzt vor dem Leitwerk.
## Jetzt: zurücksetzen (gegengelenkt) und weiterfahren, notfalls umsetzen.
func test_cart_unstick_behind_tail() -> Array:
	var s := _setup()
	var vs := _vehicles(s)
	var cart: AmmoCart = vs[1]
	var a: Aircraft = s.a
	var back := a.global_transform.basis.z
	back.y = 0.0
	back = back.normalized()
	var d := a.data
	var tail := a.global_transform * Vector3(0, 0, d.fuselage_box_center.z + d.fuselage_box_size.z * 0.5 - 0.8)
	var p := tail + back * (cart.body_length * 0.5 + 1.2)
	cart.place(Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z), atan2(back.x, back.z))
	s.disp.set_self_service(s.a, true)          # keine Automatik-Jobs (nur der Befehl)
	var br := _crew(s, 0, cart.driver_seat.entry_position() + back * 1.5)
	await _run(1.0, func(): return false)
	var n: int = s.disp.command(C.CART_HOME, null)
	# M4.13: mit der Fahrzeug-Wegsuche plant der Fahrer das Zurücksetzen selbst (Rückwärtsstück im Weg) – gezählt
	# wird, dass der Wagen rückwärts fuhr (alte Fahrweise: Befreien-Zähler), nie umgesetzt
	var min_v := [0.0]
	var t := await _run(120.0, func():
		min_v[0] = minf(min_v[0], cart.speed)
		return _home_d(s, cart) < GroundCrewBrain.HOME_R)
	var reversed: bool = br.unstick_count[0] >= 1 or min_v[0] < -0.3
	var ok: bool = n == 1 and _home_d(s, cart) < GroundCrewBrain.HOME_R and reversed and br.unstick_count[1] == 0
	return [ok, "zu Hause nach %.0f s (%.1f m), zurückgesetzt %s (Befreien %d×, rückwärts bis %.1f m/s), umgesetzt %d×" % [
		t, _home_d(s, cart), reversed, br.unstick_count[0], min_v[0], br.unstick_count[1]]]


## M3.16 (Durchsicht S6): Rückfall „umsetzen“ nach 30 s. (a) Steht eine Figur im Fahrweg, zählt
## die Wartezeit nicht (kein Umsetzen). (b) Sieht die Kamera aus der Nähe zu, wird nicht umgesetzt.
## (c) Sonst nur auf eine freie Stelle: nicht in die Figur am Ziel und nicht ins Flugzeug.
func test_cart_teleport_only_to_free_unseen_spot() -> Array:
	var s := _setup()
	var vs := _vehicles(s)
	var cart: AmmoCart = vs[1]
	var a: Aircraft = s.a
	s.disp.set_self_service(a, true)
	var br := _crew(s, 0, s.disp.crew_spawn)
	await _step(2)
	var fwd := cart.forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	# (a) Figur 3 m vor der Front, Ziel dahinter
	var walker := CrewTestUtil.make_crew(world, cart.global_position + fwd * (cart.body_length * 0.5 + 2.0))
	await _step(2)
	br._drive_goal = cart.global_position + fwd * 25.0
	var i := PilotIntent.new()
	for k in 80:
		br._drive_blocked(cart, 25.0)
		br._unstick(cart, 25.0, 0.0, i, 0.5)
	var waited: bool = br.unstick_count[1] == 0 and br._mover_block
	# (c) Ziel 1,5 m neben der Flügelspitze, die Figur steht genau dort; Kamera weit weg ->
	# umsetzen auf eine freie Stelle (weder Figur noch Flügel)
	var goal: Vector3 = a.global_position + s.side * (a.data.wing_box_size.x * 0.5 + 1.5)
	walker.global_position = goal
	await _step(2)
	br._drive_goal = goal
	br._mover_block = false
	# (b) Kamera 20 m vor dem Wagen, schaut auf ihn
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(cart.global_position + Vector3(0, 5, 0) - fwd * 20.0, cart.global_position)
	br.view_probe = func(): return cam
	var d0 := cart.global_position.distance_to(goal)
	for k in 70:
		br._unstick(cart, d0, 0.0, i, 0.5)
	var seen_hold: bool = br.unstick_count[1] == 0
	cam.look_at_from_position(cart.global_position + Vector3(0, 5, 0) - fwd * 20.0, cart.global_position - fwd * 60.0)
	cam.global_position = cart.global_position + Vector3(0, 300, 0) - fwd * 200.0
	for k in 70:
		br._unstick(cart, d0, 0.0, i, 0.5)
		if br.unstick_count[1] > 0:
			break
	var moved: bool = br.unstick_count[1] == 1
	var p := cart.global_position
	var obs := GroundNav.aircraft_boxes(a)
	var clear_ac := GroundNav.min_dist(obs, p.x, p.z)
	var clear_walker := Vector2(p.x - walker.global_position.x, p.z - walker.global_position.z).length()
	var half: float = maxf(cart.body_length * 0.5, cart.body_radius)
	var free_spot: bool = clear_ac > half and clear_walker > half + 0.3
	br.view_probe = Callable()
	walker.queue_free()
	cam.queue_free()
	var ok: bool = waited and seen_hold and moved and free_spot
	return [ok, "Figur im Weg: wartet ohne Umsetzen %s; Kamera sieht zu: kein Umsetzen %s; sonst umgesetzt %s, Abstand Flugzeug %.1f m, Figur %.1f m (halbe Länge %.1f)" % [
		waited, seen_hold, moved, clear_ac, clear_walker, half]]


## M3.17 (Feedback F6/F7/F9): Platz mit Layout. Tankwagen kommt auf die Seite des Tankstutzens
## (über das Heck, parallel), Munitionswagen hinter das Leitwerk (M4.13); beide halten Abstand zum Flugzeug
## (keine Berührung, kein Befreien/Umsetzen nötig), stehen nicht aneinander, der angekoppelte
## Schlauch geht nicht durch Rumpf, Flügel oder Propeller; zurück fahren beide ohne Hängenbleiben.
func test_vehicles_around_parked_aircraft() -> Array:
	var s := _setup()
	var a: Aircraft = s.a
	var lay := AirfieldLayout.make_default(0, 1300.0)
	var p0: Vector3 = world.runway_spawn()
	a.place_on_ground(p0, Vector3(0, 0, 1))
	lay.center = Vector3(p0.x, 0.0, p0.z) - lay.parking_positions[0]
	s.disp.layout = lay
	var vs := _vehicles(s)
	var t: FuelTruck = vs[0]
	var cart: AmmoCart = vs[1]
	t.place(lay.to_scene(lay.vehicle_spawns[0]), 0.0)
	cart.place(lay.to_scene(lay.vehicle_spawns[1]), 0.0)
	s.disp.set_home(t, t.global_position)
	s.disp.set_home(cart, cart.global_position)
	await _step(2)
	var br := _crew(s, 0, lay.to_scene(lay.crew_spawn))
	var br2 := _crew(s, 0, lay.to_scene(lay.crew_spawn) + Vector3(2, 0, 0), "Mechaniker B")
	var boxes := func(): return GroundNav.aircraft_boxes(a)
	var min_d := [INF]
	var track := func():
		for v in [t, cart]:
			var hw: float = maxf(v.body_radius, 1.12)
			var hl: float = v.body_length * 0.5
			for c in [Vector3(-hw, 0, -hl), Vector3(hw, 0, -hl), Vector3(-hw, 0, hl), Vector3(hw, 0, hl), Vector3(0, 0, -hl), Vector3(0, 0, hl)]:
				var q: Vector3 = v.global_transform * c
				min_d[0] = minf(min_d[0], GroundNav.min_dist(boxes.call(), q.x, q.z))
		return false
	s.disp.command(C.CALL_TRUCK, a)
	var t1 := await _run(90.0, func(): track.call(); return br._leg_for == "" and br2._leg_for == "" and _home_d(s, t) > 20.0 \
		and t.seat_speed() < 0.1 and t.driver_seat.controller == null)
	s.disp.command(C.CALL_CART, a)
	var t2 := await _run(90.0, func(): track.call(); return br._leg_for == "" and br2._leg_for == "" and _home_d(s, cart) > 20.0 \
		and cart.seat_speed() < 0.1 and cart.driver_seat.controller == null)
	var inv := a.global_transform.affine_inverse()
	var cap_l := ServiceMarkers.aircraft_point(a, ServiceMarkers.SVC_FUEL_CAP)
	var tl := inv * t.global_position
	var cl := inv * cart.global_position
	var cap_side := signf(tl.x) == signf(cap_l.x)
	# M4.13: Munitionswagen hinter dem Leitwerk auf der Längsachse (vorher Spurseite = Schleppspur; daneben der
	# Rollweg der Nachbarmaschine)
	var lane_side: bool = absf(cl.x) < 1.5 and cl.z > 6.0
	var parallel := absf(t.forward().dot(-a.global_transform.basis.z)) > 0.9
	var gap := _vehicle_gap(t, cart)
	# Schlauch ankoppeln: keine Punkte im Flugzeug
	t.hose.couple(a, cap_l)
	await _step(2)
	var hits := _hose_hits(t.hose, a)
	t.hose.stow()
	s.disp.command(C.TRUCK_HOME, null)
	s.disp.command(C.CART_HOME, null)
	var t3 := await _run(150.0, func(): track.call(); return _home_d(s, t) < GroundCrewBrain.HOME_R \
		and _home_d(s, cart) < GroundCrewBrain.HOME_R and t.driver_seat.controller == null and cart.driver_seat.controller == null)
	var home := _home_d(s, t) < GroundCrewBrain.HOME_R and _home_d(s, cart) < GroundCrewBrain.HOME_R
	var unst: int = br.unstick_count[0] + br.unstick_count[1] + br2.unstick_count[0] + br2.unstick_count[1]
	var ok: bool = cap_side and lane_side and parallel and gap > 4.0 and hits == 0 and min_d[0] > 1.0 \
		and unst == 0 and home and t1 < 90.0 and t2 < 90.0
	return [ok, "Tankwagen %.0f s (Stutzenseite %s, parallel %s), Wagen %.0f s (hinter dem Leitwerk %s), Abstand Wagen %.1f m, Schlauch im Flugzeug %d, min. Abstand Flugzeug %.2f m, Befreien %d, zurück %s nach %.0f s" % [
		t1, cap_side, parallel, t2, lane_side, gap, hits, min_d[0], unst, home, t3]]


static func _vehicle_gap(a: GroundVehicle, b: GroundVehicle) -> float:
	var ob := GroundNav._box(b.global_transform, Vector3.ZERO, Vector2(maxf(b.body_radius, 1.12), b.body_length * 0.5))
	var best := INF
	var hw := maxf(a.body_radius, 1.12)
	var hl := a.body_length * 0.5
	for ix in 5:
		for iz in 9:
			var p := a.global_transform * Vector3(-hw + 2.0 * hw * ix / 4.0, 0, -hl + 2.0 * hl * iz / 8.0)
			best = minf(best, GroundNav.dist_to(ob, p.x, p.z))
	return best


## Schlauchpunkte (fein abgetastet) in Rumpf-/Flügelbox oder Propellerkreis.
static func _hose_hits(h: FuelHose, a: Aircraft) -> int:
	var d := a.data
	var inv := a.global_transform.affine_inverse()
	var pc := ServiceMarkers.aircraft_point(a, "pivot_propeller")
	var n := 0
	var pts := h.points()
	for i in range(1, pts.size() - 1):
		for k in 4:
			var p := inv * pts[i].lerp(pts[i + 1], k / 4.0)
			var fc := d.fuselage_box_center
			var fs := d.fuselage_box_size * 0.5
			var wc := d.wing_box_center
			var ws := d.wing_box_size * 0.5
			if (absf(p.x - fc.x) < fs.x - 0.05 and absf(p.y - fc.y) < fs.y and absf(p.z - fc.z) < fs.z) \
					or (absf(p.x - wc.x) < ws.x and absf(p.y - wc.y) < ws.y and absf(p.z - wc.z) < ws.z) \
					or (Vector2(p.x - pc.x, p.y - pc.y).length() < 1.55 and absf(p.z - pc.z) < 0.4):
				n += 1
	return n


# --- M3.18 (Feedback M3.17, Gruppe A) ------------------------------------------------------

## Zwei Mechaniker, Maschine steht, Automatik aus (Funk-Betrieb).
func _two_crews(fuel: float, ammo: float, layout := false) -> Dictionary:
	var s := _setup()
	var a: Aircraft = s.a
	a.damage.fuel.set_fraction(fuel)
	a.weapons.set_ammo_fraction(ammo)
	var tz := DamageModel.Zone.TAIL
	a.damage.hp[tz] = a.damage.hp_max[tz]
	if layout:
		var lay := AirfieldLayout.make_default(0, 1300.0)
		var p0: Vector3 = world.runway_spawn()
		a.place_on_ground(p0, Vector3(0, 0, 1), false)
		a.damage.fuel.set_fraction(fuel)
		a.weapons.set_ammo_fraction(ammo)
		lay.center = Vector3(p0.x, 0.0, p0.z) - lay.parking_positions[0]
		s.disp.layout = lay
	var vs := _vehicles(s)
	if layout:
		var lay: AirfieldLayout = s.disp.layout
		vs[0].place(lay.to_scene(lay.vehicle_spawns[0]), 0.0)
		vs[1].place(lay.to_scene(lay.vehicle_spawns[1]), 0.0)
		s.disp.set_home(vs[0], vs[0].global_position)
		s.disp.set_home(vs[1], vs[1].global_position)
		s.disp.crew_spawn = lay.to_scene(lay.crew_spawn)
	s.disp.set_self_service(a, true)
	s.t = vs[0]
	s.cart = vs[1]
	s.ba = _crew(s, 1, s.disp.crew_spawn, "Mechaniker A")
	s.bb = _crew(s, 1, s.disp.crew_spawn + Vector3(0, 0, 2.5), "Mechaniker B")
	return s


func _all_home(s: Dictionary) -> bool:
	return _home_d(s, s.t) < GroundCrewBrain.HOME_R and _home_d(s, s.cart) < GroundCrewBrain.HOME_R \
		and _spawn_d(s.ba, s) < 2.5 and _spawn_d(s.bb, s) < 2.5 and s.t.hose.stowed and not s.t.hose.is_coupled() \
		and s.ba._leg_for == "" and s.bb._leg_for == "" and s.ba.in_vehicle() == null and s.bb.in_vehicle() == null


func _count(said: Array, part: String) -> int:
	return said.filter(func(x): return String(x).contains(part)).size()


## G1/G2 (Bericht „volle abfertigung hat garnicht funktioniert“): Munition voll, Tank halb, Funk
## „Kompletter Ablauf“ an beide Mechaniker. Vorher: „Voll abfertigen erledigt“ sofort bzw. beim
## Aufmunitionieren-Funk, Tankwagen blieb mit angekoppeltem Schlauch stehen. Jetzt: B meldet
## „Munition ist voll – helfe beim Tanken“ und geht an die Maschine, „Voll abfertigen erledigt“
## kommt genau einmal und erst, wenn getankt, abgekoppelt, eingerollt und alles am Stellplatz ist.
func test_full_service_ammo_full_fuel_half() -> Array:
	var s := await _full_service_case(false)
	return s.res


## Wie oben, aber wie im Tester-Log: mitten im Tanken Funk „Aufmunitionieren“ (Munition voll).
## Der Tank-Job darf dabei weder Bearbeiter noch Aufräumen verlieren.
func test_full_service_with_ammo_call_midway() -> Array:
	var s := await _full_service_case(true)
	return s.res


func _full_service_case(ammo_call: bool) -> Dictionary:
	var s := _two_crews(0.5, 1.0)
	var a: Aircraft = s.a
	await _step(10)
	var n: int = s.disp.command(C.FULL_SERVICE, a)
	var early := [false]
	var b_near := [INF]
	var called := [false]
	var tt := await _run(400.0, func():
		b_near[0] = minf(b_near[0], s.bb.position_now().distance_to(a.global_position))
		if _count(s.said, "Voll abfertigen erledigt") > 0 and not _all_home(s):
			early[0] = true
		if ammo_call and not called[0] and s.t.hose.is_coupled():
			called[0] = true
			s.disp.command(C.AMMO_ONLY, a)
		return _count(s.said, "Voll abfertigen erledigt") > 0 and _all_home(s))
	await _step(30)
	var done: int = _count(s.said, "Voll abfertigen erledigt")
	var reserved: int = s.board.open_jobs(a).size()
	var help: bool = _count(s.said, "Munition ist") > 0 and _count(s.said, "helfe beim Tanken") > 0
	var ok: bool = n == 2 and a.damage.fuel.fraction() > 0.99 and done == 1 and not early[0] and _all_home(s) \
		and help and b_near[0] < 5.0 and reserved == 0 and (called[0] or not ammo_call)
	s.res = [ok, "%.0f s, Tank %.2f, Meldung erledigt %d× (zu früh %s), alles zurück %s, B an der Maschine %.1f m, offen %d, Funk %s" % [
		tt, a.damage.fuel.fraction(), done, early[0], _all_home(s), b_near[0], reserved, str(s.said)]]
	return s


## PO zu G3: Abflug mitten im Ablauf (Schlauch angekoppelt) -> Abbruch, Schlauch ab und ein,
## beide Wagen zurück, beide Mechaniker am Crew-Platz.
func test_takeoff_midway_all_home() -> Array:
	var s := _two_crews(0.2, 0.0)
	var a: Aircraft = s.a
	await _step(10)
	s.disp.command(C.FULL_SERVICE, a)
	await _run(200.0, func(): return s.t.hose.is_coupled() and _home_d(s, s.cart) > 8.0)
	var coupled: bool = s.t.hose.is_coupled()
	var b := Basis.looking_at(TestWorld.RUNWAY_DIR, Vector3.UP)
	a.place(Transform3D(b, a.global_position + Vector3(0, 400, 0)), 80.0, 0.8, true, false)
	var tt := await _run(300.0, func(): return _all_home(s))
	var ok: bool = coupled and _all_home(s) and s.board.open_jobs(a).is_empty() and _count(s.said, "abgebrochen") == 1
	return [ok, "Schlauch war dran %s, nach %.0f s alles zurück %s (Tankwagen %.1f m, Munitionswagen %.1f m, A %.1f m, B %.1f m), %s" % [
		coupled, tt, _all_home(s), _home_d(s, s.t), _home_d(s, s.cart), _spawn_d(s.ba, s), _spawn_d(s.bb, s), str(s.said)]]


## PO zu G3: Abschuss mitten im Ablauf (Maschine zerstört am Platz) -> ebenso Abbruch und Aufräumen.
func test_destroyed_midway_all_home() -> Array:
	var s := _two_crews(0.2, 0.0)
	var a: Aircraft = s.a
	await _step(10)
	s.disp.command(C.FULL_SERVICE, a)
	await _run(200.0, func(): return s.t.hose.is_coupled())
	var coupled: bool = s.t.hose.is_coupled()
	a.damage.is_destroyed = true
	var tt := await _run(300.0, func(): return _all_home(s))
	var ok: bool = coupled and _all_home(s) and s.board.open_jobs(a).is_empty()
	return [ok, "Schlauch war dran %s, nach %.0f s alles zurück %s, %s" % [coupled, tt, _all_home(s), str(s.said)]]


## G3: Neue Maschine (Respawn) mitten im Ablauf, Einstellung „Nur auf Funk“: alte Aufträge weg,
## Personal räumt auf; klare Meldung; neue Aufträge nur „wartet auf Funk“ (KI nimmt sie nicht).
func test_respawn_clears_orders_and_tells_player() -> Array:
	var s := _two_crews(0.2, 0.0)
	var a: Aircraft = s.a
	s.disp.player_aircraft = [a]
	s.disp.auto_exclude.erase(a)
	await _step(10)
	s.disp.command(C.FULL_SERVICE, a)
	await _run(200.0, func(): return s.t.hose.is_coupled())
	var old_ids: Array = s.board.open_jobs(a).map(func(j): return j.id)
	var msg: String = s.disp.on_respawned(a)
	var tt := await _run(300.0, func(): return _all_home(s))
	await _step(30)
	var open: Array = s.board.open_jobs(a)
	var stale: bool = open.any(func(j): return old_ids.has(j.id))
	var all_wait: bool = open.all(func(j): return j.reserved and j.worker == null)
	var ok: bool = msg == GroundCrewDispatch.RESPAWN_TEXT and _count(s.said, "Neue Maschine bereit") == 1 \
		and _all_home(s) and not stale and all_wait and s.disp.awaiting_radio(a)
	return [ok, "Meldung „%s“, nach %.0f s alles zurück %s, alte Aufträge übrig %s, neue nur wartend %s (%d)" % [
		msg, tt, _all_home(s), stale, all_wait, open.size()]]


## PO zu G3: Automatik (KI-Maschine) – nach der Abfertigung fährt freies Personal die Wagen zurück
## und geht zum Crew-Platz (vorher blieben sie neben der Maschine stehen).
func test_auto_service_tidies_after() -> Array:
	var s := _setup()
	var a: Aircraft = s.a
	var tz := DamageModel.Zone.TAIL
	a.damage.hp[tz] = a.damage.hp_max[tz]
	var vs := _vehicles(s)
	s.t = vs[0]
	s.cart = vs[1]
	s.ba = _crew(s, 1, s.disp.crew_spawn, "Mechaniker A")
	s.bb = _crew(s, 1, s.disp.crew_spawn + Vector3(0, 0, 2.5), "Mechaniker B")
	var serviced := [false]
	var tt := await _run(500.0, func():
		serviced[0] = serviced[0] or (a.damage.fuel.fraction() > 0.99 and a.weapons.ammo() == a.weapons.ammo_max())
		return serviced[0] and _all_home(s))
	var ok: bool = serviced[0] and _all_home(s)
	return [ok, "versorgt %s, nach %.0f s alles zurück %s (Tankwagen %.1f m, Munitionswagen %.1f m), %s" % [
		serviced[0], tt, _all_home(s), _home_d(s, s.t), _home_d(s, s.cart), str(s.said)]]
