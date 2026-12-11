extends TestSuite
## Paket W3 (docs/m4_vertrag.md §3.2/§6, plan_m4 §6 Bauzeiten, §9 Unterstände): Bautrupps,
## Reparatur/Wiederaufbau/Behelf, Neubau an Bauplätzen, Behelfsbrücke an der Furt, Bauholz,
## Verlust unter Angriff. Test-Graph aus test_convoys (Bauhof am Flugplatz, Werk am Depot).

const SUITE := "fast"
const GRAPH := preload("res://tests/suites/economy/test_convoys.gd")

var eco: Economy
var cs: ConvoyService
var bs: BuildService
var reg: GroundTargetRegistry
var step := 0
var events := []


func _setup() -> void:
	step = 0
	events = []
	reg = GroundTargetRegistry.new()
	world.add_child(reg)
	eco = Economy.new()
	world.add_child(eco)
	var B := Nations.BLUE
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"refinery"), B, &"t_refinery", Vector3(60, 0, 40))
	eco.add_structure(Economy.load_def(&"timber_yard"), B, &"t_yard", Vector3(4000, 0, 30))
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
	eco.add_structure(Economy.load_def(&"creek_bridge"), B, GRAPH.BRIDGE_SITE, Vector3(2015, 0, 0))
	eco.add_structure(Economy.load_def(&"revetment"), B, &"t_rev", Vector3(3950, 0, 60), 0.0)
	eco.sites.append({id = &"t_slot", type = &"build_slot", nation = B, pos = Vector3(3900, 0, -40), yaw = 0.0})
	eco.sites.append({id = &"t_ford", type = &"ford", nation = B, pos = Vector3(2015, 0, 1500), yaw = 0.0})
	var g: Dictionary = GRAPH.graph()
	g.edges[7]["ford_site"] = &"t_ford"
	cs = ConvoyService.new()
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_dict(g))
	bs = BuildService.new()
	world.add_child(bs)
	bs.setup(eco, cs)
	EconomyEvents.bus().crew_event.connect(func(id, k, t): events.append([step, id, k, t]))


func _run(n: int) -> void:
	for i in n:
		step += 1
		eco.tick(step)
		cs.tick(step)
		bs.tick(step)


func _run_until_done(o: BuildOrder, max_s := 4000) -> void:
	var t := 0
	while o.state != BuildOrder.State.DONE and t < max_s:
		_run(1)
		t += 1


func _work_s(target: int) -> int:
	var s0 := -1
	var s1 := -1
	for e in events:
		if e[3] == target and e[2] == &"started" and s0 < 0:
			s0 = e[0]
		if e[3] == target and e[2] == &"done":
			s1 = e[0]
	return s1 - s0 if s0 >= 0 and s1 >= 0 else -1


func _ref() -> Structure:
	return eco.structure_at(&"t_refinery")


func test_repair_times() -> Array:
	var res := []
	for kind in [BuildOrder.Kind.REPAIR, BuildOrder.Kind.REBUILD, BuildOrder.Kind.MAKESHIFT]:
		EntityIds.reset()
		_setup()
		var r := _ref()
		r.take_damage(DamageEvent.make(r.id, DamageEvent.Kind.BLAST, 5000.0 if kind == BuildOrder.Kind.REBUILD else 1000.0))
		var o := BuildOrder.make(kind, Nations.BLUE, r.id)
		bs.queue(Nations.BLUE, o)
		_run_until_done(o)
		res.append([_work_s(r.id), r.state, r.makeshift])
		for n in [bs, cs, eco, reg]:
			n.free()
	# Soll (plan_m4 §6 Raffinerie): Reparatur 6 min, Wiederaufbau 15 min, Behelf 50 % von 6 min
	var want := [360.0, 900.0, 180.0]
	var ok := true
	for i in 3:
		ok = ok and absf(res[i][0] - want[i]) <= want[i] * 0.1 and res[i][1] == Structure.State.INTACT
	ok = ok and not res[0][2] and res[2][2]
	return [ok, "Arbeitszeit Reparatur %d s, Wiederaufbau %d s, Behelf %d s (Soll 360/900/180, Behelf-Flag %s)" % [
		res[0][0], res[1][0], res[2][0], res[2][2]]]


func test_makeshift_breaks_on_hit() -> Array:
	_setup()
	var r := _ref()
	r.take_damage(DamageEvent.make(r.id, DamageEvent.Kind.BLAST, 1000.0))
	var o := BuildOrder.make(BuildOrder.Kind.MAKESHIFT, Nations.BLUE, r.id)
	bs.queue(Nations.BLUE, o)
	_run_until_done(o)
	var mul := r.output_mul()
	r.take_damage(DamageEvent.make(r.id, DamageEvent.Kind.BULLET, 1.0))
	return [is_equal_approx(mul, 0.6) and r.state == Structure.State.DESTROYED,
		"Behelf Leistung %.1f, nach einem Treffer Zustand %d" % [mul, r.state]]


func test_crew_drives_to_site() -> Array:
	_setup()
	var r := _ref()
	r.take_damage(DamageEvent.make(r.id, DamageEvent.Kind.BLAST, 1000.0))
	var o := BuildOrder.make(BuildOrder.Kind.REPAIR, Nations.BLUE, r.id)
	bs.queue(Nations.BLUE, o)
	_run(60)
	var cr: Dictionary = bs.crews(Nations.BLUE)[0]
	var p0: Vector3 = cr.position
	var driving: bool = o.state == BuildOrder.State.DRIVING and o.work_done_s == 0.0 and cr.state == &"driving"
	_run(200)
	var p1: Vector3 = bs.crews(Nations.BLUE)[0].position
	_run_until_done(o)
	var t_start := -1
	var t_dep := -1
	for e in events:
		if e[2] == &"departed" and t_dep < 0:
			t_dep = e[0]
		if e[2] == &"started" and t_start < 0:
			t_start = e[0]
	# Fahrt Bauhof (4 km) -> Raffinerie dauert ≈ 8 min; vorher keine Arbeit.
	var ok: bool = driving and p1.x < p0.x - 1000.0 and t_start - t_dep > 400 and o.state == BuildOrder.State.DONE
	return [ok, "fährt %s, Position x %.0f -> %.0f, Abfahrt %d s, Arbeitsbeginn %d s" % [driving, p0.x, p1.x, t_dep, t_start]]


func test_crew_lost_under_attack() -> Array:
	_setup()
	var r := _ref()
	r.take_damage(DamageEvent.make(r.id, DamageEvent.Kind.BLAST, 1000.0))
	var o := BuildOrder.make(BuildOrder.Kind.REPAIR, Nations.BLUE, r.id)
	bs.queue(Nations.BLUE, o)
	_run(120)
	var c := cs.get_convoy(bs.crews(Nations.BLUE)[0].id)
	var hit := reg.apply_damage(DamageEvent.make(c.trucks[0].id, DamageEvent.Kind.BLAST, 200.0))
	_run(1)
	var lost: bool = bs.crews(Nations.BLUE)[0].state == &"lost" and o.state != BuildOrder.State.WORKING  # Trupp 2 übernimmt
	_run_until_done(o, 5000)
	var kinds := events.map(func(e): return e[2])
	var ok: bool = hit and lost and kinds.has(&"lost") and kinds.has(&"replaced") and o.state == BuildOrder.State.DONE \
		and r.state == Structure.State.INTACT
	return [ok, "Treffer %s, verloren %s, Ereignisse %s" % [hit, lost, kinds]]


func test_no_timber_blocks() -> Array:
	_setup()
	var yard: GoodsStore = eco.store_of(eco.structure_at(&"t_yard").id)
	yard.amounts[Goods.TIMBER] = 0.5
	var r := _ref()
	r.take_damage(DamageEvent.make(r.id, DamageEvent.Kind.BLAST, 1000.0))
	var o := BuildOrder.make(BuildOrder.Kind.REPAIR, Nations.BLUE, r.id)
	bs.queue(Nations.BLUE, o)
	_run(30)
	var blocked: bool = o.state == BuildOrder.State.BLOCKED and o.blocked_reason == &"no_timber" and bs.crews(Nations.BLUE)[0].state == &"idle"
	var ev_blocked := events.filter(func(e): return e[2] == &"blocked").size()
	yard.amounts[Goods.TIMBER] = 6.0
	_run_until_done(o)
	var used := 6.0 - yard.available(Goods.TIMBER)
	var ok: bool = blocked and ev_blocked == 1 and o.state == BuildOrder.State.DONE and absf(used - 2.0) < 0.01
	return [ok, "blockiert %s (%d Meldung), danach fertig %s, Bauholz verbraucht %.1f t" % [blocked, ev_blocked, o.state == BuildOrder.State.DONE, used]]


func test_new_build_on_slot() -> Array:
	_setup()
	var o := BuildOrder.make(BuildOrder.Kind.NEW_BUILD, Nations.BLUE, 0, &"t_slot", &"flak_position")
	var id := bs.queue(Nations.BLUE, o)
	var dup := bs.queue(Nations.BLUE, BuildOrder.make(BuildOrder.Kind.NEW_BUILD, Nations.BLUE, 0, &"t_slot", &"decoy"))
	var bad := bs.queue(Nations.BLUE, BuildOrder.make(BuildOrder.Kind.NEW_BUILD, Nations.BLUE, 0, &"t_slot", &"refinery"))
	_run_until_done(o)
	var s := eco.structure_at(&"t_slot")
	var w := _work_s(s.id if s != null else -1)
	var again := bs.queue(Nations.BLUE, BuildOrder.make(BuildOrder.Kind.NEW_BUILD, Nations.BLUE, 0, &"t_slot", &"decoy"))
	var ok: bool = id != 0 and dup == 0 and bad == 0 and s != null and s.def.id == &"flak_position" \
		and reg.get_target(s.id) != null and again == 0
	return [ok, "Neubau Flak-Stellung %s, doppelt %d, nicht baubar %d, danach belegt %d" % [s != null, dup, bad, again]]


func test_makeshift_bridge_at_ford() -> Array:
	_setup()
	var bridge := eco.structure_at(GRAPH.BRIDGE_SITE)
	bridge.take_damage(DamageEvent.make(bridge.id, DamageEvent.Kind.BLAST, 5000.0))
	var v0 := float(cs.net.edges[7].speed_kmh)
	var o := BuildOrder.make(BuildOrder.Kind.MAKESHIFT_BRIDGE, Nations.BLUE, 0, &"t_ford")
	bs.queue(Nations.BLUE, o)
	_run_until_done(o, 6000)
	var mb := eco.structure_at(&"t_ford")
	var v1 := float(cs.net.edges[7].speed_kmh)
	var t0: int = events.filter(func(e): return e[2] == &"started")[0][0]
	var t1: int = events.filter(func(e): return e[2] == &"done")[0][0]
	var w := t1 - t0
	mb.take_damage(DamageEvent.make(mb.id, DamageEvent.Kind.BLAST, 1000.0))
	var v2 := float(cs.net.edges[7].speed_kmh)
	var ok: bool = v0 == 6.0 and v1 == 15.0 and v2 == 6.0 and mb.def.id == &"makeshift_bridge" and absf(w - 300.0) <= 30.0
	return [ok, "Furt %.0f km/h, mit Behelfsbrücke %.0f km/h (Bau %d s), zerstört %.0f km/h" % [v0, v1, w, v2]]


func test_commands_and_client() -> Array:
	_setup()
	var rs := RoleService.new()
	world.add_child(rs)
	bs.register_handlers(rs)
	var r := _ref()
	r.take_damage(DamageEvent.make(r.id, DamageEvent.Kind.BLAST, 1000.0))
	var bridge := eco.structure_at(GRAPH.BRIDGE_SITE)
	bridge.take_damage(DamageEvent.make(bridge.id, DamageEvent.Kind.BLAST, 5000.0))
	var F := RoleService.Role.FIELD
	rs.submit(0, Nations.BLUE, F, RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.REPAIR, target_id = r.id}}))
	rs.submit(0, Nations.BLUE, F, RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.NEW_BUILD, site_id = &"t_slot", def_id = &"decoy"}}))
	rs.drain()
	var q := bs.queue_of(Nations.BLUE)
	var ids := [q[1].id, q[0].id]
	rs.submit(0, Nations.BLUE, F, RoleCommand.make(RoleCommand.REORDER_BUILD, {ids = ids}))
	rs.submit(0, Nations.BLUE, RoleService.Role.COMMAND, RoleCommand.make(RoleCommand.ORDER_EMERGENCY_REPAIR, {structure_id = bridge.id}))
	rs.drain()
	var first: BuildOrder = bs.queue_of(Nations.BLUE)[0]
	rs.submit(0, Nations.BLUE, F, RoleCommand.make(RoleCommand.CANCEL_BUILD, {order_id = ids[1]}))
	rs.drain()
	Authority.simulate_client = true
	var c := [bs.queue(Nations.BLUE, BuildOrder.make(BuildOrder.Kind.REBUILD, Nations.BLUE, bridge.id)),
		bs.reorder(Nations.BLUE, PackedInt64Array()), bs.cancel(Nations.BLUE, first.id)]
	bs.tick(1)
	Authority.simulate_client = false
	var log_ok: Array = rs.action_log.map(func(e): return e.ok)
	var ok: bool = log_ok == [true, true, true, true, true] and first.target_id == bridge.id and first.kind == BuildOrder.Kind.REBUILD \
		and bs.queue_of(Nations.BLUE).size() == 2 and c == [0, false, false]
	return [ok, "Befehle %s, Spitze %s, Client %s" % [log_ok, first.to_array(), c]]


func test_revetment_shelter() -> Array:
	_setup()
	var rev := eco.structure_at(&"t_rev")
	var inside := eco.shelter_mul(Nations.BLUE, Vector3(3952, 0, 58))
	var outside := eco.shelter_mul(Nations.BLUE, Vector3(3900, 0, 60))
	var foreign := eco.shelter_mul(Nations.RED, Vector3(3952, 0, 58))
	rev.take_damage(DamageEvent.make(rev.id, DamageEvent.Kind.BLAST, 5000.0))
	var gone := eco.shelter_mul(Nations.BLUE, Vector3(3952, 0, 58))
	var ok: bool = is_equal_approx(inside, 0.2) and outside == 1.0 and foreign == 1.0 and gone == 1.0
	return [ok, "im Wall %.1f, daneben %.1f, fremde Nation %.1f, Wall zerstört %.1f" % [inside, outside, foreign, gone]]
