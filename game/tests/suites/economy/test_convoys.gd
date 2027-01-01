extends TestSuite
## Paket W2 (docs/m4_vertrag.md §3.2/§6): Straßennetz und Kolonnen auf einem Test-Graphen
## (Hauptroute über eine Bachbrücke, Umweg über eine Furt). Unabhängig von der Karte (W5).

const SUITE := "fast"

const BRIDGE_SITE := &"t_bridge"

var eco: Economy
var cs: ConvoyService
var reg: GroundTargetRegistry
var step := 0


## Depot (0,0) – Straße – Bachbrücke (2.000 m) – Straße – Flugplatz (4.000 m); Furt-Umweg 1,5 km südlich.
static func graph() -> Dictionary:
	var p := PackedVector3Array([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(2000, 0, 0), Vector3(2030, 0, 0),
		Vector3(3000, 0, 0), Vector3(4000, 0, 0), Vector3(1000, 0, 1500), Vector3(2000, 0, 1500),
		Vector3(2030, 0, 1500), Vector3(3000, 0, 1500)])
	var R := RoadNet.EdgeKind.ROAD
	var e := [{a = 0, b = 1, kind = R, width = 5.0}, {a = 1, b = 2, kind = R, width = 5.0},
		{a = 2, b = 3, kind = RoadNet.EdgeKind.BRIDGE, width = 4.0, bridge_site = BRIDGE_SITE},
		{a = 3, b = 4, kind = R, width = 5.0}, {a = 4, b = 5, kind = R, width = 5.0},
		{a = 1, b = 6, kind = R, width = 4.0}, {a = 6, b = 7, kind = R, width = 4.0},
		{a = 7, b = 8, kind = RoadNet.EdgeKind.FORD, width = 4.0}, {a = 8, b = 9, kind = R, width = 4.0},
		{a = 9, b = 4, kind = R, width = 4.0}]
	return {nodes = p, edges = e}


func _setup(trucks_per := 2, convoys_per := 3) -> void:
	step = 0
	reg = GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	world.add_child(reg)
	eco = Economy.new()
	eco.name = "Economy"
	world.add_child(eco)
	eco.rules = eco.rules.duplicate()
	eco.rules.trucks_per_convoy = trucks_per
	eco.rules.convoys_per_nation = convoys_per
	for ne in eco.nations:
		ne.rules = eco.rules
	var B := Nations.BLUE
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"aircraft_factory"), B, &"t_factory", Vector3(10, 0, 30))
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
	eco.add_structure(Economy.load_def(&"ammo_bunker"), B, &"t_bunker", Vector3(4000, 0, -20))
	eco.add_structure(Economy.load_def(&"hangar"), B, &"t_hangar", Vector3(4030, 0, 0))
	eco.add_structure(Economy.load_def(&"creek_bridge"), B, BRIDGE_SITE, Vector3(2015, 0, 0))
	eco.nation(B).aircraft.ready = 3
	cs = ConvoyService.new()
	cs.name = "Convoys"
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_dict(graph()))


func _site(id: StringName) -> int:
	return eco.structure_at(id).id


func _store(id: StringName) -> Object:
	return eco.store_of(_site(id))


func _run(n: int) -> void:
	for i in n:
		step += 1
		eco.tick(step)
		cs.tick(step)


func _events(kind: StringName) -> Array:
	return Array(EconomyEvents.bus().event_log).filter(func(e: String): return e.contains(":convoy:") and e.ends_with("," + kind))


func _run_until(c: Convoy, state: int, max_s: int) -> int:
	var t := 0
	while c.state != state and t < max_s:
		_run(1)
		t += 1
	return t


func test_route_astar() -> Array:
	var net := RoadNet.from_dict(graph())
	var r := net.route(0, 5)
	var t_main := net.eta(r)
	var r2 := net.route(0, 5, PackedInt32Array([2]))
	var t_ford := net.eta(r2)
	net.block_bridge(BRIDGE_SITE)
	var r3 := net.route(0, 5)
	var none := net.route(0, 5, PackedInt32Array([7]))
	var xf := r.point_at(net, 2015.0)
	var ok: bool = r.nodes == PackedInt32Array([0, 1, 2, 3, 4, 5]) and r2.edges == r3.edges and r2.edges.has(7) \
		and none.is_empty() and absf(xf.origin.x - 2015.0) < 0.01 and absf(r.length_m - 4000.0) < 0.01 \
		and t_ford / t_main > 1.6 and t_ford / t_main < 2.0 and absf(r.yaw_at(net, 10.0) - PI / 2.0) < 1e-4
	return [ok, "Haupt %s %.0f s, Furt %s %.0f s (×%.2f), gesperrt ohne Furt leer %s, Punkt %s" % [
		r.nodes, t_main, r2.nodes, t_ford, t_ford / t_main, none.is_empty(), xf.origin]]


func test_convoy_delivers() -> Array:
	_setup()
	EconomyEvents.bus().log_enabled = true
	var depot: GoodsStore = _store(&"t_depot")
	var fuel: FuelDepot = _store(&"t_fuel")
	var f0 := fuel.available(Goods.AVGAS)
	var d0 := depot.available(Goods.AVGAS)
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 2400.0})
	var c := cs.get_convoy(id)
	var eta0 := cs.eta(id)
	var t := _run_until(c, Convoy.State.UNLOADING, 2000)
	_run_until(c, Convoy.State.IDLE, 2000)
	var got := fuel.available(Goods.AVGAS) - f0
	var ok: bool = id != 0 and absf(got - 2400.0) < 0.01 and absf(d0 - depot.available(Goods.AVGAS) - 2400.0) < 0.01 \
		and c.at_store == _site(&"t_depot") and absf(t - eta0) <= 2.0 \
		and _events(&"departed").size() == 1 and _events(&"arrived").size() == 1 and _events(&"unloaded").size() == 1 \
		and _events(&"returning").size() == 1 and c.cargo_dict().is_empty()
	return [ok, "Tanklager +%.0f l, ETA %.0f s, Ankunft nach %d s, zurück am Depot %s" % [got, eta0, t, c.at_store == _site(&"t_depot")]]


func test_bridge_reroute() -> Array:
	_setup()
	EconomyEvents.bus().log_enabled = true
	var fuel: FuelDepot = _store(&"t_fuel")
	var f0 := fuel.available(Goods.AVGAS)
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 1200.0})
	var c := cs.get_convoy(id)
	_run(120 + 150)   # laden, dann 150 s Fahrt (≈ 1.250 m, vor der Brücke)
	var eta_before := cs.eta(id)
	var bridge := eco.structure_at(BRIDGE_SITE)
	bridge.take_damage(DamageEvent.make(bridge.id, DamageEvent.Kind.BLAST, 2000.0))
	var rerouted_now := _events(&"rerouted").size()          # im selben Aufruf = 0 s Verzug
	var via_ford := c.route.edges.has(7)
	var eta_after := cs.eta(id)
	_run_until(c, Convoy.State.RETURNING, 3000)
	var got := fuel.available(Goods.AVGAS) - f0
	var ratio: float = (eta_after + 150.0) / (eta_before + 150.0)
	var ok: bool = rerouted_now == 1 and via_ford and eta_after > eta_before and absf(got - 1200.0) < 0.01 \
		and bridge.state == Structure.State.DESTROYED
	return [ok, "Umleitung sofort %s über Furt %s, ETA %.0f -> %.0f s (Fahrt ×%.2f), geliefert %.0f l" % [
		rerouted_now == 1, via_ford, eta_before, eta_after, ratio, got]]


func test_ford_speed() -> Array:
	_setup()
	cs.on_bridge_state(BRIDGE_SITE, false)
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AMMO_792: 5000.0})
	var c := cs.get_convoy(id)
	_run_until(c, Convoy.State.DRIVING, 500)
	var t_in := -1
	var t_out := -1
	var t := 0
	while c.state == Convoy.State.DRIVING and t < 2000:
		_run(1)
		t += 1
		var ei := c.route.edges[c.route.edge_index_at(cs.net, c.progress_m)]
		if ei == 7 and t_in < 0:
			t_in = t
		if t_in >= 0 and ei != 7 and t_out < 0:
			t_out = t
	var dur := t_out - t_in
	var want := 30.0 / (6.0 / 3.6)
	return [absf(dur - want) <= 1.5, "Furt 30 m in %d s (soll %.0f s bei 6 km/h)" % [dur, want]]


func test_truck_lost_cargo_split() -> Array:
	_setup()
	EconomyEvents.bus().log_enabled = true
	var depot: GoodsStore = _store(&"t_depot")
	var fuel: FuelDepot = _store(&"t_fuel")
	depot.amounts[Goods.AVGAS] = 10000.0
	var d0 := depot.available(Goods.AVGAS)
	var f0 := fuel.available(Goods.AVGAS)
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 4800.0, Goods.AMMO_792: 20000.0})
	var c := cs.get_convoy(id)
	_run(120 + 200)
	var t0 := c.trucks[0]
	var load0 := t0.cargo.duplicate(true)
	var applied := reg.apply_damage(DamageEvent.make(t0.id, DamageEvent.Kind.BLAST, 200.0))
	var lost0 := t0.lost
	_run_until(c, Convoy.State.IDLE, 3000)
	var road := cs.goods_on_road(Nations.BLUE, Goods.AVGAS)
	var road_a := cs.goods_on_road(Nations.BLUE, Goods.AMMO_792)
	var delivered := fuel.available(Goods.AVGAS) - f0
	var balance: float = (d0 - depot.available(Goods.AVGAS)) - delivered - road.wrecks - road.burned
	var bunker_note := (_store(&"t_bunker") as AmmoBunker).available(Goods.AMMO_792)
	# M4.2: der zweite Lkw fährt am Wrack vorbei und birgt Kisten (Kisten ≤ verbrannte Hälfte, Bilanz bleibt)
	var ok: bool = applied and lost0 and absf(balance) < 0.01 and road.burned > 0.0 and road.wrecks <= road.burned + 0.01 \
		and _events(&"truck_lost").size() == 1 and _events(&"lost").is_empty() and c.alive_trucks().size() == 1 \
		and absf(delivered - 1200.0) < 0.01 and road_a.burned == 0.0 and not load0.is_empty()
	return [ok, "Lkw 1 verloren %s (Ladung %s): verbrannt %.0f l, Kisten %.0f l, geliefert %.0f l, Bilanz %.3f, Bunker %d" % [
		lost0, load0, road.burned, road.wrecks, delivered, balance, bunker_note]]


func _signature(with_camera: bool) -> int:
	EntityIds.reset()
	EconomyEvents.reset()
	_setup()
	var cam: Camera3D = null
	if with_camera:
		cam = Camera3D.new()
		world.add_child(cam)
		cam.global_position = Vector3(2000, 300, 0)
		cam.current = true
	cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 1800.0})
	cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_bunker"), {Goods.AMMO_792: 15000.0})
	_run(400)
	cs.halt(cs.convoys(Nations.BLUE)[1].id, true)
	_run(800)
	var h := str(cs.to_array()).hash() ^ str(eco.to_array()).hash()
	for n in [cs, eco, reg]:
		n.free()
	if cam != null:
		cam.free()
	return h


func test_convoy_independent_of_camera() -> Array:
	var a := _signature(false)
	var b := _signature(true)
	return [a == b and a != 0, "Zustand ohne/mit Kamera %d / %d" % [a, b]]


## Abnahme W2: 8 Kolonnen (je 3 Lkw) < 0,3 ms je Physik-Tick (ein Schritt alle 60 Ticks).
func test_perf_8_convoys() -> Array:
	_setup(3, 4)
	# Zweite Nation auf demselben Netz: 4 weitere Kolonnen
	var R := Nations.RED
	var rd := eco.add_structure(Economy.load_def(&"depot"), R, &"r_depot", Vector3(4000, 0, 0))
	var rf := eco.add_structure(Economy.load_def(&"fuel_store"), R, &"r_fuel", Vector3(0, 0, 0))
	for i in 4:
		cs._create(R, Convoy.Kind.TRUCKS, i + 1, rd.id, 3)
	for c in cs.convoys(Nations.BLUE):
		if c.kind == Convoy.Kind.TRUCKS:
			cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 600.0, Goods.AMMO_792: 5000.0})
	for i in 4:
		cs.dispatch(R, rd.id, rf.id, {Goods.AMMO_792: 5000.0})
	_run(200)
	var moving := 0
	for c in cs._convoys:
		if c.is_moving():
			moving += 1
	var t0 := Time.get_ticks_usec()
	var n := 300
	for i in n:
		step += 1
		cs.tick(step)
	var per_step := (Time.get_ticks_usec() - t0) / 1000.0 / n
	var per_tick := per_step / SimClock.TICKS_PER_STEP
	return [per_tick < 0.3 and per_step < 3.0 and moving == 8,
		"%d Kolonnen fahren, %.3f ms je Schritt = %.4f ms je Physik-Tick" % [moving, per_step, per_tick]]


func test_lowloader_delivers() -> Array:
	_setup()
	var ne := eco.nation(Nations.BLUE)
	var fac := eco.structure_at(&"t_factory")
	fac.input_store.amounts[Goods.TIMBER] = 0.0
	(fac.output_store as GoodsStore).put(Goods.AIRCRAFT, 2.0)
	ne.aircraft.add_built(2)
	var r0 := ne.aircraft.ready
	var ll: Convoy = null
	for c in cs.convoys(Nations.BLUE):
		if c.kind == Convoy.Kind.LOWLOADER:
			ll = c
	_run(1)
	var left := ll.state == Convoy.State.LOADING or ll.state == Convoy.State.DRIVING
	_run_until(ll, Convoy.State.RETURNING, 3000)
	var ok: bool = left and ne.aircraft.ready == r0 + 2 and ne.aircraft.in_transit == 0 \
		and Goods.available(fac.output_store, Goods.AIRCRAFT) == 0.0
	return [ok, "Tieflader fährt selbst %s, Hangar %d -> %d, unterwegs %d" % [left, r0, ne.aircraft.ready, ne.aircraft.in_transit]]


func test_forest_halt() -> Array:
	_setup()
	EconomyEvents.bus().log_enabled = true
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 600.0})
	var c := cs.get_convoy(id)
	_run(120 + 60)
	var eta0 := cs.eta(id)
	var ok_h := cs.halt(id, true)
	var vis := reg.get_target(c.trucks[0].id).visibility
	var eta1 := cs.eta(id)
	var p0 := c.progress_m
	_run(119)
	var still := c.state == Convoy.State.HALT and c.progress_m == p0
	_run(2)
	var vis2 := reg.get_target(c.trucks[0].id).visibility
	var ok: bool = ok_h and is_equal_approx(vis, 0.3) and absf(eta1 - eta0 - 120.0) < 1.0 and still \
		and c.state == Convoy.State.DRIVING and vis2 == 1.0 and _events(&"halted").size() == 1 and _events(&"resumed").size() == 1
	return [ok, "Halt %s, Sichtbarkeit %.1f -> %.1f, ETA %.0f -> %.0f s, steht 2 min %s" % [ok_h, vis, vis2, eta0, eta1, still]]


func test_client_rejected() -> Array:
	_setup()
	Authority.simulate_client = true
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 600.0})
	Authority.simulate_client = false
	var id2 := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 600.0})
	_run(150)
	var c := cs.get_convoy(id2)
	var p := c.progress_m
	Authority.simulate_client = true
	var h := cs.halt(id2, true)
	cs.tick(999)
	var hit := reg.apply_damage(DamageEvent.make(c.trucks[0].id, DamageEvent.Kind.BLAST, 500.0))
	Authority.simulate_client = false
	var ok: bool = id == 0 and id2 != 0 and not h and c.progress_m == p and not hit and not c.trucks[0].lost
	return [ok, "Client dispatch %d, halt %s, Treffer %s, Fortschritt gleich %s" % [id, h, hit, c.progress_m == p]]


func test_commands_via_role_service() -> Array:
	_setup()
	var rs := RoleService.new()
	rs.name = "Roles"
	world.add_child(rs)
	cs.register_handlers(rs)
	eco.register_handlers(rs)
	var B := Nations.BLUE
	var S := RoleService.Role.SUPPLY
	var fuel_id := _site(&"t_fuel")
	eco.nation(B).set_min_stock(fuel_id, Goods.AVGAS, 7000.0)
	var res := [rs.submit(0, B, S, RoleCommand.make(RoleCommand.DISPATCH_CONVOY, {from_store = _site(&"t_depot"),
		to_store = _site(&"t_bunker"), cargo = {Goods.BOMB50: 8.0}, escort = false}))]
	res.append(rs.submit(0, B, RoleService.Role.COMMAND, RoleCommand.make(RoleCommand.ORDER_SPECIAL_CONVOY, {to_store = fuel_id})))
	rs.drain()
	var cv := cs.convoys(B)
	var special := cs.special_cargo(B, fuel_id)
	_run(130)
	res.append(rs.submit(0, B, S, RoleCommand.make(RoleCommand.CONVOY_HALT, {convoy_id = cv[0].id, forest = false})))
	rs.drain()
	var halted := cv[0].state == Convoy.State.HALT
	_run(50)
	res.append(rs.submit(0, B, S, RoleCommand.make(RoleCommand.CONVOY_RESUME, {convoy_id = cv[0].id})))
	rs.drain()
	var log_ok: Array = rs.action_log.map(func(e): return e.ok)
	var ok: bool = log_ok == [true, true, true, true] and halted and cv[0].state == Convoy.State.DRIVING \
		and cv[0].ordered_by_role == S and cv[1].ordered_by_role == RoleService.Role.COMMAND \
		and cv[1].to_store == fuel_id and special.has(Goods.AVGAS)
	return [ok, "Befehle %s, Halt %s, Sonderkonvoi %s" % [log_ok, halted, special]]


func test_reroute_home_without_way() -> Array:
	_setup()
	EconomyEvents.bus().log_enabled = true
	var depot: GoodsStore = _store(&"t_depot")
	var d0 := depot.available(Goods.AMMO_792)
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_bunker"), {Goods.AMMO_792: 10000.0})
	var c := cs.get_convoy(id)
	_run(120 + 100)
	cs.net.blocked[7] = true     # Furt unpassierbar (Hochwasser)
	cs.on_bridge_state(BRIDGE_SITE, false)
	var home := c.leg == Convoy.Leg.BACK and c.state == Convoy.State.RETURNING
	_run_until(c, Convoy.State.IDLE, 2000)
	var ok: bool = home and absf(depot.available(Goods.AMMO_792) - d0) < 0.01 and _events(&"returning").size() == 1 \
		and c.cargo_dict().is_empty()
	return [ok, "kehrt um %s, Munition wieder im Depot %s" % [home, absf(depot.available(Goods.AMMO_792) - d0) < 0.01]]


## Haken für Paket A1: Tank-Lkw fängt durch Bordwaffen Feuer (SimRng), brennt aus, Ladung verbrennt ganz.
func test_fuel_truck_fire() -> Array:
	_setup()
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 1200.0})
	var c := cs.get_convoy(id)
	_run(150)
	var t := c.trucks[0]
	var hits := 0
	while not t.is_burning() and hits < 12:
		reg.apply_damage(DamageEvent.make(t.id, DamageEvent.Kind.BULLET, 5.0))
		hits += 1
	var burning := t.is_burning()
	_run(21)
	var road := cs.goods_on_road(Nations.BLUE, Goods.AVGAS)
	var ok: bool = burning and t.lost and absf(road.burned - 1200.0) < 0.01 and road.wrecks == 0.0
	return [ok, "Brand nach %d Treffern %s, nach 20 s Wrack %s, verbrannt %.0f l" % [hits, burning, t.lost, road.burned]]


## M4.11 K1: Brücke wird unter der fahrenden Kolonne gesperrt. Früher drehte _drive/_replan auf der
## gesperrten laufenden Kante endlos um (Spiel fror ein). Jetzt fährt die Kolonne von der Kante herunter
## (Umkehr), ohne bei weiteren Umplanungen hin- und herzupendeln, und kommt über die Furt an.
func _onto_bridge(c: Convoy) -> bool:
	var t := 0
	while c.progress_m < 2004.0 and t < 2000:
		_run(1)
		t += 1
	return c.progress_m >= 2004.0 and c.progress_m < 2030.0 and c.route.edges[c.route.edge_index_at(cs.net, c.progress_m)] == 2


func test_bridge_blocked_under_convoy() -> Array:
	_setup()
	EconomyEvents.bus().log_enabled = true
	var fuel: FuelDepot = _store(&"t_fuel")
	var f0 := fuel.available(Goods.AVGAS)
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 1200.0})
	var c := cs.get_convoy(id)
	var on_bridge := _onto_bridge(c)
	cs.on_bridge_state(BRIDGE_SITE, false)
	var dir0 := c.route.nodes.slice(0, 2)
	cs.on_bridge_state(&"anderes", true)     # weitere Umplanung darf die Fahrtrichtung nicht umkehren
	var dir1 := c.route.nodes.slice(0, 2)
	_run(3)
	var off_bridge := c.route.edges[c.route.edge_index_at(cs.net, c.progress_m)] != 2
	_run_until(c, Convoy.State.RETURNING, 3000)
	var got := fuel.available(Goods.AVGAS) - f0
	var ok: bool = on_bridge and dir0 == PackedInt32Array([3, 2]) and dir1 == dir0 and off_bridge \
		and c.route.edges.has(7) and absf(got - 1200.0) < 0.01
	return [ok, "auf Brücke %s, Umkehr %s/%s, herunter %s, geliefert %.0f l" % [on_bridge, dir0, dir1, off_bridge, got]]


func test_resume_on_blocked_edge() -> Array:
	_setup()
	EconomyEvents.bus().log_enabled = true
	var fuel: FuelDepot = _store(&"t_fuel")
	var f0 := fuel.available(Goods.AVGAS)
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AVGAS: 1200.0})
	var c := cs.get_convoy(id)
	var on_bridge := _onto_bridge(c)
	var halted := cs.halt(id, false)
	cs.on_bridge_state(BRIDGE_SITE, false)
	var res := cs.resume(id)
	_run(5)
	var off_bridge := c.route.edges[c.route.edge_index_at(cs.net, c.progress_m)] != 2
	_run_until(c, Convoy.State.RETURNING, 3000)
	var got := fuel.available(Goods.AVGAS) - f0
	var ok: bool = on_bridge and halted and res and off_bridge and absf(got - 1200.0) < 0.01
	return [ok, "auf Brücke %s, Halt %s, weiter %s, herunter %s, geliefert %.0f l" % [on_bridge, halted, res, off_bridge, got]]
