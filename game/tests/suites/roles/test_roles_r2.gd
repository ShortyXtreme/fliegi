extends TestSuite
## Paket R2 (docs/m4_vertrag.md §3.9): Rollen echt – R-Befehle über RoleService.submit, Befehlspunkte,
## Schwerpunkte (90 s Sperre), Rückgängig 30 s, Übergabezettel und Bericht nach der Landung, Anfragen mit
## Frist, Lagebesprechung, Ablösen eines KI-Piloten (PO 05.12.), Dienstbilanz.

const SUITE := "fast"

var clock: SimClock
var reg: GroundTargetRegistry
var eco: Economy
var rs: RoleService
var bus: RequestBus
var svc: IntelService
var desk: RoleDesk
var rr: RadioReports
var cs: ConvoyService
var bs: BuildService
var seqs: Array = []

const B := Nations.BLUE
const C := RoleService.Role.COMMAND
const S := RoleService.Role.SUPPLY
const F := RoleService.Role.FIELD


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


## convoys = Test-Straßennetz aus economy/test_convoys (Depot -> Tanklager) statt der Ersatz-Standorte.
func _setup(convoys := false) -> void:
	seqs = []
	clock = _node(SimClock.new(), "SimClock")
	reg = _node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	bus = _node(RequestBus.new(), "Requests")
	svc = _node(IntelService.new(), "Intel")
	rr = _node(RadioReports.new(), "Radio")
	if convoys:
		eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
		eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
		eco.add_structure(Economy.load_def(&"creek_bridge"), B, &"t_bridge", Vector3(2015, 0, 0))
		eco.add_structure(Economy.load_def(&"refinery"), Nations.RED, &"r_ref", Vector3(9000, 0, 0))
		eco.register(clock)
		cs = _node(ConvoyService.new(), "Convoys")
		cs.setup(eco, RoadNet.from_dict(load("res://tests/suites/economy/test_convoys.gd").graph()), clock)
		bs = _node(BuildService.new(), "Build")
		bs.setup(eco, cs, clock)
		cs.register_handlers(rs)
		bs.register_handlers(rs)
	else:
		eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	desk = RoleDesk.create(world, clock, rs)
	rs.command_queued.connect(func(seq, _n, _r, _p, _c): seqs.append(seq))


func _submit(peer: int, role: int, kind: StringName, args := {}) -> bool:
	var before := rs.action_log.size()
	if rs.submit(peer, B, role, RoleCommand.make(kind, args)) != RoleService.Result.OK:
		return false
	clock.advance_steps(1)
	return rs.action_log.size() > before and bool(rs.action_log.back().ok)


func _red(def_id: StringName) -> Structure:
	return eco.nation(Nations.RED).first_of(def_id)


func test_focus_known_only_and_lock() -> Array:
	_setup()
	rs.request_take(1, B, C)
	var ref := _red(&"refinery")
	var unknown := _submit(1, C, RoleCommand.SET_FOCUS, {target_id = ref.id, slot = 0})
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var ok1 := _submit(1, C, RoleCommand.SET_FOCUS, {target_id = ref.id, slot = 0})
	var locked := _submit(1, C, RoleCommand.SET_FOCUS, {pos = Vector3(100, 0, 100), slot = 0})
	var other_slot := _submit(1, C, RoleCommand.SET_FOCUS, {pos = Vector3(100, 0, 100), slot = 1})
	clock.advance_steps(91)
	var after := _submit(1, C, RoleCommand.SET_FOCUS, {pos = Vector3(200, 0, 0), slot = 0})
	var bad_slot := _submit(1, C, RoleCommand.SET_FOCUS, {pos = Vector3(200, 0, 0), slot = 2})
	var d := desk.desk(B)
	var ok: bool = not unknown and ok1 and not locked and other_slot and after and not bad_slot \
		and (d.focus[0].pos as Vector3).is_equal_approx(Vector3(200, 0, 0))
	return [ok, "unbekannt %s, bekannt %s, Verlegen <90 s %s, zweiter Slot %s, nach 90 s %s" % [unknown, ok1, locked, other_slot, after]]


func test_command_points() -> Array:
	_setup()
	rs.request_take(1, B, C)
	var ref := _red(&"refinery")
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var d := desk.desk(B)
	var cp0 := d.command_points
	var raid0 := _submit(1, C, RoleCommand.ORDER_MAJOR_RAID, {target_id = ref.id})
	clock.advance_steps(180)
	var cp1 := d.command_points
	var raid1 := _submit(1, C, RoleCommand.ORDER_MAJOR_RAID, {target_id = ref.id})
	var cp2 := d.command_points
	var n_raids := d.raids.size()
	var own := eco.nation(B).first_of(&"refinery")
	var rep0 := _submit(1, C, RoleCommand.ORDER_EMERGENCY_REPAIR, {structure_id = own.id})   # kein BuildService
	clock.advance_steps(5 * 180)
	var cp3 := d.command_points
	var ok: bool = cp0 == 2 and not raid0 and cp1 == 3 and raid1 and cp2 == 0 and n_raids == 1 and d.raids.is_empty() \
		and not rep0 and cp3 == RoleDesk.CP_MAX
	return [ok, "Start %d, Großangriff mit 2 %s, nach 3 min %d, Großangriff %s -> %d, Höchstwert %d" % [cp0, raid0, cp1, raid1, cp2, cp3]]


func test_undo_30s() -> Array:
	_setup()
	rs.request_take(1, B, S)
	rs.request_take(2, B, C)
	var fs := eco.nation(B).first_of(&"fuel_store")
	var ne := eco.nation(B)
	_submit(1, S, RoleCommand.SET_MIN_STOCK, {store_id = fs.id, good = Goods.AVGAS, amount = 3000.0})
	var seq1: int = seqs.back()
	_submit(1, S, RoleCommand.SET_MIN_STOCK, {store_id = fs.id, good = Goods.AVGAS, amount = 5000.0})
	var seq2: int = seqs.back()
	var foreign := _submit(2, C, RoleCommand.UNDO, {command_seq = seq2})     # anderer Peer
	var u2 := _submit(1, S, RoleCommand.UNDO, {command_seq = seq2})
	var v_after := ne.min_stock_of(fs.id, Goods.AVGAS)
	clock.advance_steps(31)
	var late := _submit(1, S, RoleCommand.UNDO, {command_seq = seq1})
	# Schwerpunkt rückgängig
	_submit(2, C, RoleCommand.SET_FOCUS, {pos = Vector3(5, 0, 5), slot = 1})
	var set_now := not (desk.desk(B).focus[1] as Dictionary).is_empty()
	var u4 := _submit(2, C, RoleCommand.UNDO, {command_seq = seqs.back()})
	var ok: bool = not foreign and u2 and is_equal_approx(v_after, 3000.0) and not late and set_now and u4 \
		and (desk.desk(B).focus[1] as Dictionary).is_empty()
	return [ok, "fremder Peer %s, rückgängig %s -> %.0f l, nach 31 s %s, Schwerpunkt zurück %s" % [foreign, u2, v_after, late, u4]]


func test_undo_build_orders() -> Array:
	_setup(true)
	rs.request_take(1, B, F)
	var dep := eco.structure_at(&"t_depot")
	dep.take_damage(DamageEvent.make(dep.id, DamageEvent.Kind.BLAST, dep.hp_max() * 0.5))
	var fuel := eco.structure_at(&"t_fuel")
	fuel.take_damage(DamageEvent.make(fuel.id, DamageEvent.Kind.BLAST, fuel.hp_max() * 0.5))
	_submit(1, F, RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.REPAIR, target_id = dep.id}})
	_submit(1, F, RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.REPAIR, target_id = fuel.id}})
	var q_seq: int = seqs.back()
	var n2 := bs.queue_of(B).size()
	var ids := PackedInt64Array()
	for o in bs.queue_of(B):
		ids.append(o.id)
	var rev := ids.duplicate()
	rev.reverse()
	_submit(1, F, RoleCommand.REORDER_BUILD, {ids = Array(rev)})
	var r_seq: int = seqs.back()
	var u_r := _submit(1, F, RoleCommand.UNDO, {command_seq = r_seq})
	var order_back: bool = bs.queue_of(B)[0].id == ids[0]
	var u_q := _submit(1, F, RoleCommand.UNDO, {command_seq = q_seq})
	var n_after := bs.queue_of(B).size()
	var keep_id: int = bs.queue_of(B)[0].id
	_submit(1, F, RoleCommand.CANCEL_BUILD, {order_id = keep_id})
	var c_seq: int = seqs.back()
	var n_cancel := bs.queue_of(B).size()
	var u_c := _submit(1, F, RoleCommand.UNDO, {command_seq = c_seq})
	var ok: bool = n2 == 2 and u_r and order_back and u_q and n_after == 1 and n_cancel == 0 and u_c \
		and bs.queue_of(B).size() == 1 and bs.queue_of(B)[0].target_id == dep.id
	return [ok, "Liste 2, Umsortieren zurück %s, Auftrag zurück %s (%d), Streichen zurück %s (%d)" % [u_r and order_back, u_q, n_after, u_c, bs.queue_of(B).size()]]


func test_undo_dispatch_returns_cargo() -> Array:
	_setup(true)
	rs.request_take(1, B, S)
	var dep := eco.structure_at(&"t_depot")
	var fuel := eco.structure_at(&"t_fuel")
	var st: Object = eco.nation(B).store(dep.id)
	Goods.put(st, Goods.AVGAS, 3000.0)
	var before := Goods.available(st, Goods.AVGAS)
	_submit(1, S, RoleCommand.DISPATCH_CONVOY, {from_store = dep.id, to_store = fuel.id, cargo = {Goods.AVGAS: 1200.0}})
	var seq: int = seqs.back()
	var loaded := Goods.available(st, Goods.AVGAS)
	var u := _submit(1, S, RoleCommand.UNDO, {command_seq = seq})
	var back := Goods.available(st, Goods.AVGAS)
	var idle := true
	for c in cs.convoys(B):
		if c.kind == Convoy.Kind.TRUCKS:
			idle = idle and c.state == Convoy.State.IDLE and c.cargo_dict().is_empty()
	var ok: bool = loaded < before - 1000.0 and u and is_equal_approx(back, before) and idle
	return [ok, "Depot %.0f -> geladen %.0f -> zurück %.0f l, Kolonnen frei %s" % [before, loaded, back, idle]]


func test_handover_policy_and_flight_report() -> Array:
	_setup()
	rs.request_take(1, B, S)
	var fs := eco.nation(B).first_of(&"fuel_store")
	var ai_before := rs.submit(0, B, S, RoleCommand.make(RoleCommand.SET_MIN_STOCK, {store_id = fs.id, good = Goods.AVGAS, amount = 1.0}))
	desk.begin_flight(1, RoleService.Policy.SPARING)
	var pol := rs.policy(B, S)
	var drives := rs.ai_drives(B, S)
	clock.advance_steps(5)
	rs.submit(0, B, S, RoleCommand.make(RoleCommand.SET_MIN_STOCK, {store_id = fs.id, good = Goods.AVGAS, amount = 2000.0}))
	rs.submit(0, B, S, RoleCommand.make(RoleCommand.SET_MIN_STOCK, {store_id = fs.id, good = Goods.AVGAS, amount = 2500.0}))
	rs.submit(0, B, C, RoleCommand.make(RoleCommand.CLEAR_FOCUS, {slot = 0}))     # fremde Rolle, nicht im Bericht
	clock.advance_steps(1)
	var lines := desk.end_flight(1)
	var back := not rs.ai_drives(B, S) and not rs.is_away(1)
	var txt := " | ".join(lines)
	var ok: bool = ai_before == RoleService.Result.OCCUPIED and pol == RoleService.Policy.SPARING and drives and back \
		and lines.size() == 1 and txt.contains("Mindestbestand") and txt.contains("2×")
	return [ok, "Zettel %d, KI führt im Flug %s, Bericht: %s" % [pol, drives, txt]]


func test_request_escort_expires_to_ai() -> Array:
	_setup(true)
	rs.request_take(1, B, S)
	var dep := eco.structure_at(&"t_depot")
	Goods.put(eco.nation(B).store(dep.id), Goods.AVGAS, 3000.0)
	_submit(1, S, RoleCommand.DISPATCH_CONVOY, {from_store = dep.id, to_store = eco.structure_at(&"t_fuel").id,
		cargo = {Goods.AVGAS: 1200.0}})
	var cid := 0
	for c in cs.convoys(B):
		if c.state == Convoy.State.LOADING:
			cid = c.id
	var ev := []
	EconomyEvents.bus().request_expired.connect(func(id): ev.append(["exp", id]))
	EconomyEvents.bus().request_answered.connect(func(id, ch): ev.append(["ans", id, ch]))
	var ok_req := _submit(1, S, RoleCommand.REQUEST_ESCORT, {convoy_id = cid})
	var open_cmd := bus.open_for(B, C).size()
	clock.advance_steps(121)
	var rid := cs.get_convoy(cid).escort_request
	var ok: bool = ok_req and open_cmd == 1 and rid > 0 and ev == [["exp", rid], ["ans", rid, &"accept"]]
	return [ok, "Anfrage an Einsatzleiter %d, nach Frist: %s" % [open_cmd, ev]]


func test_alarm_and_vector() -> Array:
	_setup()
	rs.request_take(1, B, F)
	var got := []
	desk.alarm_ordered.connect(func(n, c): got.append([n, c]))
	var a := _submit(1, F, RoleCommand.ALARM_START, {count = 2})
	var p := Plot.new()
	p.position = Vector3(3000, 1500, 0)
	p.count_min = 2
	p.count_max = 4
	p.seen_s = SimClock.now_s()
	var pid := svc.intel(B).add_plot(p)
	var v_bad := _submit(1, F, RoleCommand.VECTOR, {aircraft_id = 3, plot_id = 999})
	var v := _submit(1, F, RoleCommand.VECTOR, {aircraft_id = 3, plot_id = pid})
	var last: RadioReports.RadioReport = rr.reports.back()
	var ok: bool = a and got == [[B, 2]] and desk.desk(B).alarms.size() == 1 and not v_bad and v \
		and last.key == &"vector" and last.channel == 7
	return [ok, "Alarmstart %s %s, Vektor auf Plot %s (Funk %s auf Kanal %d)" % [a, got, v, last.key, last.channel]]


func test_bounty() -> Array:
	_setup()
	rs.request_take(1, B, C)
	var dep := _red(&"depot")
	var no := _submit(1, C, RoleCommand.POST_BOUNTY, {target_id = dep.id, bonus = 25})
	svc.observe(B, dep.position + Vector3(0, 800, 0), 800.0)
	var bad := _submit(1, C, RoleCommand.POST_BOUNTY, {target_id = dep.id, bonus = 30})
	var yes := _submit(1, C, RoleCommand.POST_BOUNTY, {target_id = dep.id, bonus = 50})
	var ok: bool = not no and not bad and yes and int(desk.desk(B).bounties.get(dep.id, 0)) == 50
	return [ok, "unbekannt %s, 30 %% %s, 50 %% %s" % [no, bad, yes]]


func test_briefing_three_options() -> Array:
	_setup()
	rs.request_take(1, B, C)
	svc.seed_start(null)
	var ref := _red(&"refinery")
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var opts := desk.make_briefing(B, SimClock.now_s())
	var titles := opts.map(func(o): return o.title)
	var all_ok := opts.size() == 3
	for o in opts:
		all_ok = all_ok and o.has("effect_pct") and o.has("risk") and o.has("aircraft") and RoleCommand.is_allowed(C, o.cmd.kind)
	var acc := _submit(1, C, RoleCommand.ACCEPT_BRIEFING, {option = 0})
	var d := desk.desk(B)
	var applied: bool = int((d.focus[0] as Dictionary).get("target_id", 0)) == ref.id or d.raids.size() == 1
	var ok: bool = all_ok and acc and applied and d.briefing.is_empty() and String(titles[0]).contains("Raffinerie")
	return [ok, "Vorschläge %s, angenommen %s, umgesetzt %s" % [titles, acc, applied]]


func test_pilot_takes_over_ai_aircraft() -> Array:
	_setup()
	var pool := eco.nation(B).aircraft
	var d1 := PilotAssignment.decide(B, 1)
	pool.ready = 0
	pool.in_use = {5: 0, 7: 0, 9: 2}
	var d2 := PilotAssignment.decide(B, 1, PackedInt64Array([7]))
	var applied := PilotAssignment.apply(B, 1, d2)
	var d3 := PilotAssignment.decide(B, 1)
	var holder7 := int(pool.in_use.get(7, -1))
	pool.in_use = {9: 2}
	rs.request_take(3, B, S)
	var d4 := PilotAssignment.decide(B, 1)
	var ok: bool = d1.action == PilotAssignment.NEW and d2.action == PilotAssignment.TAKE_OVER and int(d2.aircraft_id) == 7 \
		and applied and holder7 == 1 and d3.action == PilotAssignment.TAKE_OVER and int(d3.aircraft_id) == 5 \
		and d4.action == PilotAssignment.GROUND_ROLE and not (d4.roles as Array).has(S) and (d4.roles as Array).has(C)
	return [ok, "frei: %s, ohne: %s Nr. %d (am Boden), ohne KI-Maschine: %s %s" % [d1.action, d2.action, int(d2.aircraft_id), d4.action, d4.roles]]


func test_client_rejected() -> Array:
	_setup()
	rs.request_take(1, B, C)
	Authority.simulate_client = true
	var r := rs.submit(1, B, C, RoleCommand.make(RoleCommand.SET_FOCUS, {pos = Vector3.ZERO, slot = 0}))
	desk.begin_flight(1, RoleService.Policy.AGGRESSIVE)
	desk.tick(500)
	Authority.simulate_client = false
	var ok: bool = r == RoleService.Result.NOT_SERVER and not desk.is_flying(1) and not rs.is_away(1) \
		and desk.desk(B).command_points == RoleDesk.CP_START
	return [ok, "Client: %s, kein Flug, Punkte unverändert" % RoleService.result_text(r)]


func test_service_record_highlight() -> Array:
	_setup()
	rs.request_take(1, B, C)
	_submit(1, C, RoleCommand.SET_FOCUS, {pos = Vector3(10, 0, 10), slot = 1})
	clock.advance_steps(600 - clock.step_index)
	var rec := desk.desk(B).record
	var lines := rec.highlights.map(func(h): return h.text)
	var ok: bool = rec.get_stat(C, &"focus_set") == 1.0 and lines.any(func(t): return String(t).begins_with("Einsatzleiter: 1 Schwerpunkte"))
	return [ok, "Highlights %s" % [lines]]
