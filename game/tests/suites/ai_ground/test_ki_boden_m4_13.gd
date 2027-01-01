extends TestSuite
## M4.13 Boden-KI (PO 01.01.): Szenarien zu den gemeldeten Fällen – Wagen fahren selbständig um Gebäude und Maschinen,
## halten vor Personen und geschleppten Maschinen, lösen Begegnungen auf schmalen Wegen ohne Verklemmung, ohne
## Umsetzen und ohne Berührung. Jede Fahrt über das echte Personal (GroundCrewBrain mit Stub-Figur) und die echte
## Wegsuche (VehicleNav/VehiclePlanner/VehicleDriver/GroundTraffic).

const StubCrew := preload("res://tests/suites/ai_ground/stub_crew.gd")
const C := GroundCrewBrain.Command


func _setup(with_aircraft := true) -> Dictionary:
	var a: Aircraft = _spawn(true) if with_aircraft else null
	if a != null:
		a.damage.fuel.set_fraction(1.0)
		a.weapons.set_ammo_fraction(1.0)
	var board := JobBoard.new()
	board.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	world.add_child(board)
	var disp := GroundCrewDispatch.new()
	disp.board = board
	disp.depot = FuelDepot.new()
	disp.store = AmmoBunker.new()
	disp.aircraft = [a] if a != null else []
	disp.nation_id = Nations.BLUE
	var base: Vector3 = a.global_position if a != null else world.runway_spawn()
	disp.depot_pos = base + Vector3(-200, 0, 0)
	disp.depot.position = disp.depot_pos
	disp.truck_pos = base + Vector3(-60, 0, 0)
	disp.crew_spawn = base + Vector3(-40, 0, 0)
	world.add_child(disp)
	var svc := SeatService.new()
	world.add_child(svc)
	if a != null:
		disp.set_self_service(a, true)
	return {a = a, board = board, disp = disp, base = Vector3(base.x, 0.0, base.z), nodes = []}


func _crew(s: Dictionary, start: Vector3, nm: String) -> GroundCrewBrain:
	var br := GroundCrewBrain.new()
	br.dispatch = s.disp
	br.board = s.board
	br.force_mode = 0
	br.sim_pos = start
	var c := StubCrew.new()
	c.name = nm
	world.add_child(c)
	c.global_position = start
	c.add_child(br)
	c.crew_seat.possess(br)
	s.disp.crews.append(br)
	return br


func _truck(s: Dictionary, p: Vector3, yaw: float) -> FuelTruck:
	var t := FuelTruck.create(2000.0)
	world.add_child(t)
	t.place(Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z), yaw)
	t.depot = s.disp.depot
	s.disp.fuel_truck = t
	return t


func _cart(s: Dictionary, p: Vector3, yaw: float) -> AmmoCart:
	var c := AmmoCart.new()
	world.add_child(c)
	c.place(Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z), yaw)
	s.disp.ammo_cart = c
	return c


## Wand/Gebäude: Hindernis der Wegsuche und fester Körper (Kollision).
func _wall(s: Dictionary, c: Vector3, half: Vector2, yaw := 0.0) -> Node3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(half.x * 2.0, 4.0, half.y * 2.0)
	cs.shape = bs
	cs.position = Vector3(0, 2.0, 0)
	body.add_child(cs)
	world.add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, WorldGround.height_at(c.x, c.z), c.z))
	GroundNav.register_static(body, Vector3.ZERO, half)
	s.nodes.append(body)
	return body


## Rechteck eines Wagens als Box (GroundNav-Format).
static func _vbox(v: GroundVehicle) -> PackedFloat32Array:
	return GroundNav._box(v.global_transform, Vector3.ZERO, Vector2(maxf(v.body_radius, 1.12), v.body_length * 0.5))


## Kleinster Abstand des Wagen-Grundrisses (Ecken, Kanten, Mitte) zu den Boxen obs; negativ = Eindringen.
static func _min_gap(v: GroundVehicle, obs: Array) -> float:
	var hw := maxf(v.body_radius, 1.12)
	var hl := v.body_length * 0.5
	var best := INF
	for ix in 3:
		for iz in 5:
			var q := v.global_transform * Vector3(-hw + hw * ix, 0, -hl + hl * 0.5 * iz)
			best = minf(best, GroundNav.min_dist(obs, q.x, q.z))
	return best


func _run(max_t: float, until: Callable, each := Callable()) -> float:
	var t := 0.0
	while t < max_t:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if each.is_valid():
			each.call()
		if until.call():
			break
	return t


func _d(v: Node3D, p: Vector3) -> float:
	return Vector2(v.global_position.x - p.x, v.global_position.z - p.z).length()


## Sprungprüfung: größter Weg je Bild über Fahrt × dt hinaus (m).
class JumpWatch:
	var last := {}
	var worst := 0.0
	func feed(vs: Array) -> void:
		for v: GroundVehicle in vs:
			var p := v.global_position
			if last.has(v):
				var d := Vector2(p.x - last[v].x, p.z - last[v].z).length()
				worst = maxf(worst, d - absf(v.speed) / 60.0 - 0.02)
			last[v] = p


## Bericht „fahrzeug durch haus gefahren“ / „steht in gebäude“: Gebäude quer zwischen Tankwagen und Ziel, das Ziel
## liegt halb im Gebäude. Der Wagen fährt außen herum (nie näher als 0,3 m), hält vor dem Gebäude statt darin, ohne
## Umsetzen, ohne Sprung.
func test_drives_around_building_never_inside() -> Array:
	var s := _setup(false)
	var b: Vector3 = s.base
	var house := _wall(s, b + Vector3(20, 0, 0), Vector2(6.0, 14.0))
	var t := _truck(s, b, -PI * 0.5)            # Front nach +X (zum Haus)
	var goal := b + Vector3(40, 0, 0)
	var inside_goal := b + Vector3(25, 0, 3)     # im Haus
	var br := _crew(s, t.driver_seat.entry_position(), "Mechaniker A")
	await _step(2)
	s.disp.set_home(t, goal)
	s.disp.command(C.TRUCK_HOME, null)
	var hob := [GroundNav._box(house.global_transform, Vector3.ZERO, Vector2(6.0, 14.0))]
	var gap := [INF]
	var jw := JumpWatch.new()
	var t1 := await _run(90.0, func(): return _d(t, goal) < GroundCrewBrain.HOME_R and br._leg_for == "",
		func(): gap[0] = minf(gap[0], _min_gap(t, hob)); jw.feed([t]))
	var arrived := _d(t, goal) < GroundCrewBrain.HOME_R
	var gap1: float = gap[0]
	# zweites Ziel im Haus: Wagen steht davor, nicht darin
	s.disp.set_home(t, inside_goal)
	s.disp.command(C.TRUCK_HOME, null)
	var at := [""]
	var t2 := await _run(90.0, func(): return br._leg_for == "" and t.driver_seat.controller == null,
		func():
			var g := _min_gap(t, hob)
			if g < gap[0]:
				gap[0] = g
				at[0] = "%s v %.2f Fahrer %s" % [t.global_position.snapped(Vector3.ONE * 0.01), t.speed, t.driver_seat.controller != null]
			jw.feed([t]))
	print("  kleinster Abstand bei ", at[0])
	var outside := GroundNav.dist_to(hob[0], t.global_position.x, t.global_position.z) > 0.0
	var ok: bool = arrived and gap[0] > 0.3 and outside and br.unstick_count[1] == 0 and jw.worst < 0.05
	return [ok, "um das Haus %s nach %.0f s, Ziel im Haus: steht %s davor nach %.0f s, kleinster Abstand %.2f m (erste Fahrt %.2f m), umgesetzt %d, Sprung %.2f m, Pläne %d" % [
		arrived, t1, "außen" if outside else "INNEN", t2, gap[0], gap1, br.unstick_count[1], jw.worst, br.vnav_stats.plans]]


## Frontal auf schmalem Weg: Tankwagen und Munitionswagen fahren sich in einer 6 m breiten, 40 m langen Gasse
## entgegen (zu schmal zum Aneinander-vorbei). Einer hat Vorfahrt, der andere setzt auf seiner Spur zurück und wartet;
## beide kommen an – ohne Verklemmung, ohne Berührung (Wagen und Wände), ohne Umsetzen.
func test_frontal_narrow_lane_no_deadlock() -> Array:
	var s := _setup(false)
	var b: Vector3 = s.base
	# lange Wände: außen herum gibt es keinen Weg (die Gasse ist der einzige)
	var w1 := _wall(s, b + Vector3(0, 0, -6.0), Vector2(20.0, 3.0))
	var w2 := _wall(s, b + Vector3(0, 0, 6.0), Vector2(20.0, 3.0))
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			_wall(s, b + Vector3(sx * 21.0, 0, sz * 40.0), Vector2(1.0, 37.0))
	var t := _truck(s, b + Vector3(-34, 0, 0), -PI * 0.5)   # Front +X
	var c := _cart(s, b + Vector3(34, 0, 0), PI * 0.5)      # Front −X
	var ga := b + Vector3(40, 0, 0)
	var gb := b + Vector3(-40, 0, 0)
	var ba := _crew(s, t.driver_seat.entry_position(), "Mechaniker A")
	var bb := _crew(s, c.driver_seat.entry_position(), "Mechaniker B")
	await _step(2)
	s.disp.set_home(t, ga)
	s.disp.set_home(c, gb)
	ba.command(C.TRUCK_HOME, null)
	bb.command(C.CART_HOME, null)
	var walls := [GroundNav._box(w1.global_transform, Vector3.ZERO, Vector2(20, 3)), GroundNav._box(w2.global_transform, Vector3.ZERO, Vector2(20, 3))]
	var gap_v := [INF]
	var gap_w := [INF]
	var jw := JumpWatch.new()
	var tt := await _run(240.0, func(): return _d(t, ga) < GroundCrewBrain.HOME_R and _d(c, gb) < GroundCrewBrain.HOME_R,
		func():
			gap_v[0] = minf(gap_v[0], _min_gap(t, [_vbox(c)]))
			gap_w[0] = minf(gap_w[0], minf(_min_gap(t, walls), _min_gap(c, walls)))
			jw.feed([t, c]))
	var both := _d(t, ga) < GroundCrewBrain.HOME_R and _d(c, gb) < GroundCrewBrain.HOME_R
	var tele: int = ba.unstick_count[1] + bb.unstick_count[1]
	var retreats: int = ba.vnav_stats.retreats + bb.vnav_stats.retreats
	var ok: bool = both and gap_v[0] > 0.2 and gap_w[0] > 0.1 and tele == 0 and jw.worst < 0.05
	return [ok, "beide am Ziel %s nach %.0f s, Platz gemacht %d×, Abstand Wagen %.2f m, Wand %.2f m, umgesetzt %d, Sprung %.2f m, Rückfälle %d/%d" % [
		both, tt, retreats, gap_v[0], gap_w[0], tele, jw.worst, ba.vnav_stats.fallbacks, bb.vnav_stats.fallbacks]]


## Bericht „Flugzeug in Tanker“ / „Schlepper bleibt hängen, Flieger in Munitionswagen“: Eine Maschine wird quer über
## den Weg des Munitionswagens geschleppt. Der Wagen plant nicht in den Schleppweg, hält vor der geschleppten Maschine
## (Vorfahrt) und fährt danach weiter; kein Grundriss-Punkt des Wagens kommt der Maschine näher als 0,5 m.
func test_vehicle_yields_to_towed_aircraft() -> Array:
	var s := _setup(true)
	var a: Aircraft = s.a
	var b: Vector3 = Vector3(a.global_position.x, 0, a.global_position.z)
	# Schlepp-Auftrag von Hand: gerader Weg quer (Nase −X), die Maschine fährt kinematisch mit TOW_SPEED
	var hs := HangarService.new()
	world.add_child(hs)
	hs.enabled = true
	var j := HangarService.Job.new()
	j.aircraft = a
	j.phase = 1
	j.spot = -1
	var pts := []
	var from := b + Vector3(14, 0, 0)
	var to := b + Vector3(-40, 0, 0)
	hs._line(pts, from, to, Vector3(-1, 0, 0))
	hs._resample(j, pts)
	hs.jobs[a] = j
	hs._set_pose(a, from, Vector3(-1, 0, 0))
	var cart := _cart(s, b + Vector3(-4, 0, -16), PI)        # Front +Z, Ziel jenseits des Schleppwegs
	var goal := b + Vector3(-4, 0, 26)
	var br := _crew(s, cart.driver_seat.entry_position(), "Mechaniker A")
	await _step(2)
	s.disp.set_home(cart, goal)
	s.disp.command(C.CART_HOME, null)
	var gap := [INF]
	var waited := [0.0]
	var t := await _run(150.0, func(): return _d(cart, goal) < GroundCrewBrain.HOME_R and not hs.jobs.has(a) and br._leg_for == "",
		func():
			gap[0] = minf(gap[0], _min_gap(cart, GroundNav.aircraft_boxes(a)))
			if br._mover_block:
				waited[0] += 1.0 / 60.0)
	hs.jobs.clear()
	var arrived := _d(cart, goal) < GroundCrewBrain.HOME_R
	var ok: bool = arrived and gap[0] > 0.5 and br.unstick_count[1] == 0
	return [ok, "Wagen am Ziel %s nach %.0f s, gewartet auf die Maschine %.0f s, kleinster Abstand %.2f m, umgesetzt %d" % [
		arrived, t, waited[0], gap[0], br.unstick_count[1]]]


## Rücksicht auf Fußgänger: Eine Person steht mitten im Fahrweg. Der Wagen hält mit Abstand davor (≥ 1 m Grundriss –
## Person) und fährt nach kurzem Warten um sie herum; er fährt sie nie an.
func test_vehicle_stops_for_person_then_drives_around() -> Array:
	var s := _setup(false)
	var b: Vector3 = s.base
	var t := _truck(s, b, -PI * 0.5)
	var goal := b + Vector3(60, 0, 0)
	var person := CrewTestUtil.make_crew(world, b + Vector3(25, 0, 0))
	var br := _crew(s, t.driver_seat.entry_position(), "Mechaniker A")
	await _step(2)
	s.disp.set_home(t, goal)
	s.disp.command(C.TRUCK_HOME, null)
	var gap := [INF]
	var tt := await _run(90.0, func(): return _d(t, goal) < GroundCrewBrain.HOME_R and br._leg_for == "",
		func(): gap[0] = minf(gap[0], _min_gap(t, [GroundNav._circle(person.global_position, 0.3)])))
	var arrived := _d(t, goal) < GroundCrewBrain.HOME_R
	person.queue_free()
	var ok: bool = arrived and gap[0] > 0.9 and br.unstick_count[1] == 0
	return [ok, "am Ziel %s nach %.0f s, kleinster Abstand zur Person %.2f m, umgesetzt %d, Neuplanungen %d" % [
		arrived, tt, gap[0], br.unstick_count[1], br.vnav_stats.replans]]


## Stau an einer Engstelle: Tankwagen, Munitionswagen und der Schlepper wollen gleichzeitig durch dieselbe 8-m-Lücke
## zwischen zwei Gebäuden (kreuzende Wege). Alle kommen innerhalb der Zeitgrenze an, ohne Berührung untereinander.
func test_three_way_jam_resolves() -> Array:
	var s := _setup(false)
	var b: Vector3 = s.base
	_wall(s, b + Vector3(0, 0, -12.0), Vector2(6.0, 8.0))
	_wall(s, b + Vector3(0, 0, 12.0), Vector2(6.0, 8.0))
	var t := _truck(s, b + Vector3(-30, 0, -10), -PI * 0.5)
	var c := _cart(s, b + Vector3(30, 0, 8), PI * 0.5)
	var tug := TowTug.new()
	world.add_child(tug)
	tug.home = b + Vector3(-30, 0, 14)
	tug._place_at(b + Vector3(30, 0, -8), Vector3(-1, 0, 0))
	var ga := b + Vector3(35, 0, -6)
	var gb := b + Vector3(-35, 0, 6)
	var ba := _crew(s, t.driver_seat.entry_position(), "Mechaniker A")
	var bb := _crew(s, c.driver_seat.entry_position(), "Mechaniker B")
	await _step(2)
	s.disp.set_home(t, ga)
	s.disp.set_home(c, gb)
	ba.command(C.TRUCK_HOME, null)
	bb.command(C.CART_HOME, null)
	tug.go_home([])
	var gap := [INF]
	var jw := JumpWatch.new()
	var tt := await _run(240.0, func(): return _d(t, ga) < GroundCrewBrain.HOME_R and _d(c, gb) < GroundCrewBrain.HOME_R \
			and tug.state == TowTug.State.PARKED,
		func():
			tug.tick(1.0 / 60.0)
			var tb := GroundNav._box(tug.global_transform, Vector3(0, 0, 0.05), Vector2(TowTug.SIZE.x * 0.5, TowTug.SIZE.z * 0.5))
			gap[0] = minf(gap[0], minf(_min_gap(t, [_vbox(c), tb]), _min_gap(c, [tb])))
			jw.feed([t, c]))
	var all_in := _d(t, ga) < GroundCrewBrain.HOME_R and _d(c, gb) < GroundCrewBrain.HOME_R and tug.state == TowTug.State.PARKED
	var ok: bool = all_in and gap[0] > 0.2 and ba.unstick_count[1] + bb.unstick_count[1] == 0 and tug.fallbacks == 0 and jw.worst < 0.05
	tug.queue_free()
	return [ok, "alle angekommen %s nach %.0f s, kleinster Abstand %.2f m, umgesetzt %d, Schlepper-Rückfälle %d, Sprung %.2f m" % [
		all_in, tt, gap[0], ba.unstick_count[1] + bb.unstick_count[1], tug.fallbacks, jw.worst]]


# --- Personal: Arbeit verteilen (Bericht „nur einer läuft und arbeitet“, „KI steht und macht nix“) ---------------

const CENTER := Vector3(700, 0, -250)


func _ops(spots: Array) -> Dictionary:
	var l := AirfieldLayout.make_default(0, TerrainWorld.RUNWAY_LENGTH, TerrainWorld.RUNWAY_WIDTH, Nations.BLUE)
	l.center = CENTER
	var board := JobBoard.new()
	board.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	world.add_child(board)
	var host := Node3D.new()
	world.add_child(host)
	var planes := []
	for sp in spots:
		var a := Aircraft.create(load(FIGHTER), false)
		a.nation_id = Nations.BLUE
		a.name = "Blau %d" % (sp + 1)
		host.add_child(a)
		var xf := l.parking_transform(sp)
		a.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
		planes.append(a)
	var ops := AirfieldOps.new()
	world.add_child(ops)
	ops.setup(l, board, host, [])
	GroundCrewBrain.player_probe = func(): return [planes[0].global_position]
	return {l = l, board = board, host = host, planes = planes, ops = ops}


func _free_ops(s: Dictionary) -> void:
	GroundCrewBrain.player_probe = Callable()
	for br in GroundCrewBrain.all.duplicate():
		var bd: Node = br.body()
		(bd if bd != null else br).queue_free()
	for k in ["ops", "host", "board"]:
		s[k].queue_free()
	await _step(2)


## Zwei KI-Maschinen leer auf dem Platz, zwei Mechaniker: beide arbeiten (jeder ≥ 25 % der Arbeitszeit – der Tankwart
## bleibt beim Pumpen am Schlauch), keiner steht
## bei offenen, freien Aufträgen herum (Leerlauf ≤ 10 s), beide Maschinen werden fertig.
func test_work_is_shared_between_crews() -> Array:
	var s := await _ops([1, 3])
	var board: JobBoard = s.board
	var idle := {}
	var t := 0.0
	var done := false
	while t < 300.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		for br: GroundCrewBrain in s.ops.brains:
			if br.state == GroundCrewBrain.State.IDLE and br.job_id == 0 and br._leg_for == "":
				var free := board.open_jobs().filter(func(j): return not j.reserved and j.worker == null and br._job_allowed(j))
				if not free.is_empty():
					idle[br.crew_name()] = float(idle.get(br.crew_name(), 0.0)) + 1.0 / 60.0
		done = s.planes.all(func(a): return board.is_serviced(a) and a.damage.fuel.fraction() > 0.97 and a.weapons.ammo() == a.weapons.ammo_max())
		if done and t > 5.0:
			break
	var works: Array = s.ops.brains.map(func(b): return b.work_time)
	var total: float = works.reduce(func(a, b): return a + b, 0.0)
	var share := INF
	for w in works:
		share = minf(share, w / maxf(total, 1e-3))
	var idle_max := 0.0
	for k in idle:
		idle_max = maxf(idle_max, idle[k])
	var txt := "fertig %s nach %.0f s, Arbeit %s, kleinster Anteil %.0f %%, Leerlauf bei freien Aufträgen %s" % [
		done, t, str(works.map(func(w): return snappedf(w, 1.0))), share * 100.0, str(idle)]
	await _free_ops(s)
	return [done and share >= 0.25 and idle_max <= 10.0, txt]


# --- Leistung und Determinismus der Fahrzeug-Wegsuche ------------------------------------------------------------

## Vier typische Fahrten auf dem Platz (Stellplatz ↔ Halteplätze an zwei Maschinen, mit Hallen/Lager/Bunker) gleichzeitig
## angefordert: VehicleNav rechnet sie verteilt über die Bilder (je Bild höchstens das Budget), alle werden fertig, und
## zweimal gerechnet ergeben sie bitgleiche Wege (deterministisch, nach Arbeitseinheiten statt Uhrzeit).
func test_vehicle_planning_spread_and_deterministic() -> Array:
	var s := await _ops([1, 4])
	await _step(3)
	var ops: AirfieldOps = s.ops
	var reqs := []
	for a: Aircraft in s.planes:
		for cart in [false, true]:
			var v: GroundVehicle = ops.cart if cart else ops.truck
			var br: GroundCrewBrain = ops.brains[0]
			var leg := br._spot_leg(v, a, ops.dispatch.vehicle_spot(a, cart), cart)
			reqs.append([v, leg.pos, br._goal_yaw_for(leg)])
	var runs := []
	var frame_max := 0
	var frames := 0
	for rep in 2:
		var ps := []
		for r in reqs:
			ps.append(VehicleNav.submit(VehicleNav.plan_for(r[0], r[1], r[2], [r[0]])))
		var guard := 0
		while ps.any(func(p): return not p.done()) and guard < 3000:
			var t0 := Time.get_ticks_usec()
			VehicleNav._frame = -1
			VehicleNav.pump()
			frame_max = maxi(frame_max, Time.get_ticks_usec() - t0)
			guard += 1
		frames = maxi(frames, guard)
		runs.append(ps)
	var same := true
	var ok_all := true
	var lens := []
	for k in reqs.size():
		var p1: VehiclePlanner = runs[0][k]
		var p2: VehiclePlanner = runs[1][k]
		ok_all = ok_all and p1.ok()
		same = same and p1.path_p == p2.path_p and p1.path_yaw == p2.path_yaw and p1.path_rev == p2.path_rev
		lens.append(snappedf(p1.length, 0.1))
	var txt := "Wege %s m, alle fertig %s, bitgleich %s, Bilder %d, teuerstes Bild %.1f ms (Budget %d Einheiten)" % [
		str(lens), ok_all, same, frames, frame_max / 1000.0, VehicleNav.budget]
	await _free_ops(s)
	return [ok_all and same and frame_max < 25000 and frames < 600, txt]
