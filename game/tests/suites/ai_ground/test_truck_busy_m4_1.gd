extends TestSuite
## M4.1 (Feedback M4.0 H6): Spieler ruft „Volltanken“, während der Tankwagen eine andere Maschine
## betankt (Schlauch angekoppelt). Vorher fuhr der Wagen mit angekoppeltem Schlauch los, kreiste und
## blieb stehen. Jetzt: Tankwart meldet „Tanke gerade …, komme danach“, tankt fertig, koppelt ab,
## rollt ein und fährt dann ohne Kreisen zum Spieler; der Wagen bewegt sich nie mit angekoppeltem Schlauch.

const StubCrew := preload("res://tests/suites/ai_ground/stub_crew.gd")
const C := GroundCrewBrain.Command


func _plane(pos: Vector3, fuel: float, dir := TestWorld.RUNWAY_DIR) -> Aircraft:
	var a := Aircraft.create(load(FIGHTER), false)
	world.add_child(a)
	a.place_on_ground(pos, dir)
	a.damage.fuel.set_fraction(fuel)
	return a


func test_call_truck_while_busy_queues() -> Array:
	# Platz wie im Spiel (AirfieldLayout, Fahrspur, Abstellplätze), abseits der Testpiste
	var l := AirfieldLayout.make_default(0, 1300.0, 60.0, Nations.BLUE)
	l.center = Vector3.ZERO
	var xo := l.parking_transform(3)
	var xm := l.parking_transform(1)
	var other := _plane(xo.origin, 0.55, -xo.basis.z)
	var me := _plane(xm.origin, 0.3, -xm.basis.z)
	var board := JobBoard.new()
	board.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	world.add_child(board)
	var disp := GroundCrewDispatch.new()
	disp.board = board
	disp.depot = FuelDepot.new()
	disp.store = AmmoBunker.new()
	disp.aircraft = [other, me]
	disp.player_aircraft = [me]
	disp.setup_from_layout(l)
	world.add_child(disp)
	world.add_child(SeatService.new())
	var said := []
	disp.crew_report.connect(func(t, _b, ch): said.append([ch, t]))
	var t := FuelTruck.create(2000.0)
	world.add_child(t)
	t.place(disp.truck_pos, 0.0)
	t.depot = disp.depot
	disp.depot.position = disp.depot_pos
	disp.fuel_truck = t
	disp.set_home(t, t.global_position)
	var brs := []
	for k in 2:
		var br := GroundCrewBrain.new()
		br.dispatch = disp
		br.board = board
		br.force_mode = 0
		br.sim_pos = disp.crew_spawn + Vector3(0, 0, k * 2.5)
		var c := StubCrew.new()
		c.name = "Mechaniker %s" % ["A", "B"][k]
		world.add_child(c)
		c.global_position = br.sim_pos
		c.add_child(br)
		c.crew_seat.possess(br)
		disp.crews.append(br)
		brs.append(br)
	await _step(30)
	# Mechaniker A tankt die andere Maschine, bis gepumpt wird (Schlauch angekoppelt)
	disp.command(C.FUEL_ONLY, other, brs[0])
	var t0 := 0.0
	while t0 < 240.0 and not t.hose.is_coupled():
		await get_tree().physics_frame
		t0 += 1.0 / 60.0
	var coupled_first := t.hose.is_coupled()
	# Spieler ruft „Volltanken“ (ohne Mechaniker-Wahl, wie über Funk)
	var uns0 := 0
	for b in brs:
		uns0 += b.unstick_count[0] + b.unstick_count[1]
	var n: int = disp.command(C.FUEL_ONLY, me)
	var queued := disp.truck_queued(me)
	var moved_coupled := 0.0
	var p_prev := t.global_position
	var turn := 0.0
	var cum := 0.0
	var cum_lo := 0.0
	var cum_hi := 0.0
	var h_prev := t.heading
	var drive_t := 0.0
	var tt := 0.0
	while tt < 600.0:
		await get_tree().physics_frame
		tt += 1.0 / 60.0
		var step := Vector2(t.global_position.x - p_prev.x, t.global_position.z - p_prev.z).length()
		if t.hose.is_coupled():
			moved_coupled += step
		elif absf(t.speed) > 0.3:
			# Kreisen = Kurs dreht sich in eine Richtung um mehr als 360° (Spanne des aufsummierten Kurses)
			cum += wrapf(t.heading - h_prev, -PI, PI)
			cum_lo = minf(cum_lo, cum)
			cum_hi = maxf(cum_hi, cum)
			turn = cum_hi - cum_lo
			drive_t += 1.0 / 60.0
		p_prev = t.global_position
		h_prev = t.heading
		if me.damage.fuel.fraction() > 0.99 and not t.hose.is_coupled() and brs.all(func(b): return not b.ordered):
			break
	var unstuck := -uns0          # nur nach dem Funkruf zählen (Anfahrt zur ersten Maschine ist nicht Teil des Falls)
	for b in brs:
		unstuck += b.unstick_count[0] + b.unstick_count[1]
	var told: bool = said.any(func(x): return x[0] == &"fuel" and String(x[1]).contains("Tanke gerade"))
	var ok: bool = coupled_first and n == 1 and queued and told and other.damage.fuel.fraction() > 0.99 \
		and me.damage.fuel.fraction() > 0.99 and moved_coupled < 0.05 and turn < TAU and unstuck == 0
	return [ok, "gekoppelt %s, vorgemerkt %s, Funk %s; andere %.2f, Spieler %.2f nach %.0f s; Weg mit Schlauch %.2f m, Kursspanne %.0f°, Befreien %d" % [
		coupled_first, queued, told, other.damage.fuel.fraction(), me.damage.fuel.fraction(), tt, moved_coupled,
		rad_to_deg(turn), unstuck]]


func test_coupled_truck_never_drives() -> Array:
	var a := _spawn(true)
	var t := FuelTruck.create(2000.0)
	world.add_child(t)
	var side := Vector3(a.global_transform.basis.x.x, 0.0, a.global_transform.basis.x.z).normalized()
	t.place(a.global_position + side * 8.0, 0.0)
	t.hose.couple(a, ServiceMarkers.aircraft_point(a, ServiceMarkers.SVC_FUEL_CAP))
	var c := CrewTestUtil.FixedCrewController.new()
	c.pi.throttle = 1.0
	t.add_child(c)
	t.driver_seat.possess(c)
	var p0 := t.global_position
	await _step(120)
	var d_locked := t.global_position.distance_to(p0)
	t.hose.uncouple()
	await _step(90)
	var d_free := t.global_position.distance_to(p0)
	var ok := d_locked < 0.01 and d_free > 0.5 and t.drive_lock_reason() == ""
	return [ok, "gekoppelt %.3f m, abgekoppelt %.2f m" % [d_locked, d_free]]
