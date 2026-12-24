extends TestSuite
## M4.8 „Arbeitsplätze Teil B“ (docs/arbeitsplaetze_konzept.md, Teil B): Betriebsakte je Platz mit bedienbaren
## Formblättern (Maus, Pfeiltasten, Controller), nur Daten der eigenen Rolle, alle Befehle über RoleService.submit.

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
var md: MatchDirector
var council: Council
var pins: ReconPins
var slips: Laufzettel

const B := Nations.BLUE
const R := Nations.RED
const C := RoleService.Role.COMMAND
const S := RoleService.Role.SUPPLY
const F := RoleService.Role.FIELD
const W := RoleService.Role.WORKSHOP
const A := RoleService.Role.RECON


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup(with_build := true) -> void:
	clock = _node(SimClock.new(), "SimClock")
	reg = _node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	bus = _node(RequestBus.new(), "Requests")
	svc = _node(IntelService.new(), "Intel")
	rr = _node(RadioReports.new(), "Radio")
	if with_build:
		eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
		eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
		eco.add_structure(Economy.load_def(&"ammo_bunker"), B, &"t_ammo", Vector3(3000, 0, 1500))
		eco.add_structure(Economy.load_def(&"creek_bridge"), B, &"t_bridge", Vector3(2015, 0, 0))
		eco.add_structure(Economy.load_def(&"refinery"), R, &"r_ref", Vector3(9000, 0, 0))
		eco.register(clock)
		cs = _node(ConvoyService.new(), "Convoys")
		cs.setup(eco, RoadNet.from_dict(load("res://tests/suites/economy/test_convoys.gd").graph()), clock)
		bs = _node(BuildService.new(), "Build")
		bs.setup(eco, cs, clock)
		cs.register_handlers(rs)
		bs.register_handlers(rs)
	else:
		eco.setup(null, clock)
	md = _node(MatchDirector.new(), "MatchDirector")
	md.setup(eco, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	desk = RoleDesk.create(world, clock, rs)
	var gs := Gefechtsstand.create_services(world, clock, rs, bus)
	council = gs.council
	pins = gs.pins
	slips = gs.slips


func _red(def_id: StringName) -> Structure:
	return eco.nation(R).first_of(def_id)


func _see(s: Structure) -> void:
	svc.observe(B, s.position + Vector3(0, 800, 0), 800.0)


func _last(kind: StringName) -> Dictionary:
	for i in range(rs.action_log.size() - 1, -1, -1):
		if rs.action_log[i].kind == kind:
			return rs.action_log[i]
	return {}


func _key(code: int) -> void:
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


func _pad(button: int) -> void:
	for p in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


func _open(place: StringName) -> Workplace:
	var w := Workplace.new()
	w.place_id = place
	w.nation_id = B
	world.add_child(w)
	await _step(2)
	w.open_for(1)
	await _step(3)
	return w


func _sections(d: Dictionary, page := -1) -> Array:
	return (d.sections as Array).filter(func(s): return page < 0 or int(s.get("page", 0)) == page)


func _kinds(d: Dictionary) -> Array:
	return (d.sections as Array).map(func(s): return s.kind)


## Alle Stellen der Akte (Item-Daten) eines Datensatzes – bedienbare Felder ohne Bild prüfen.
static func _interactive(d) -> int:
	var n := 0
	if d is Dictionary:
		for k in d:
			if String(k) in ["slider", "carry", "on_drop", "cmd"] and not (d[k] is Dictionary and (d[k] as Dictionary).is_empty()):
				n += 1
			n += _interactive(d[k])
	elif d is Array:
		for x in d:
			n += _interactive(x)
	return n


# --- Punkt 1: Schreibstube Nachschub ---------------------------------------------------------------------------

## Schreibstube (Formblatt N 1): zwei Blätter (Lager, Fahrtenbrett); Mindestmarke als Regler (←/→ am Pult), Fahrplan
## ziehen (Fähnchen aus dem Kasten auf eine Strecke = Kolonne fährt), Steckreihenfolge (Karte umstecken =
## SET_STORE_PRIORITY, die Nachschub-KI fährt danach vorrangig), Kreidezahlen in der Halle nur für den Nachschub lesbar;
## keine Feindlage; ohne Rolle nichts bedienbar; alles als Peer des Inhabers über RoleService.
func test_supply_office_m4_8() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	_see(_red(&"refinery"))
	var view := NationView.new(B)
	var ne := eco.nation(B)
	var fs := ne.first_of(&"fuel_store")
	var ab := ne.first_of(&"ammo_bunker")
	# Tanklager fast leer: Fahrplan lohnt sich
	Goods.take(ne.store(fs.id), Goods.AVGAS, Goods.available(ne.store(fs.id), Goods.AVGAS) * 0.9)
	var hist := StockHistory.new()
	hist.sample(view, 0.0, true)
	hist.sample(view, 30.0)
	var guest := OperationsFile.data(Workplaces.SUPPLY, view, 60.0, {holder = false, history = hist})
	var guest_inter := _interactive(guest)
	rs.request_take(1, B, S)
	var d := OperationsFile.data(Workplaces.SUPPLY, view, 60.0, {holder = true, history = hist})
	var text := var_to_str(d)
	var data_ok: bool = d.form == "N 1" and d.pages == AkteSupply.PAGES and _kinds(d) == [&"stocks", &"stocks", &"history",
		&"convoys", &"priority", &"lines"] and not text.contains("Raffinerie") and not text.contains("Feindziel") \
		and guest_inter == 0 and _interactive(d) > 5 and (_sections(d, 0)[2].series as Array).size() >= 2
	var w := await _open(Workplaces.SUPPLY)
	var p: WorkplacePanel = w.panel
	await _step(2)
	# Regler: Mindestbestand Flugbenzin im Tanklager mit → erhöhen
	var id := "min:%d:%s" % [fs.id, Goods.AVGAS]
	var sp := p.akte.spot_by_id(id)
	var first_is_spot := p.buttons().size() > 0 and p.buttons()[0] is AkteSpot and p.focused_label() == "" \
		and get_viewport().gui_get_focus_owner() == p.buttons()[0]
	var min0 := ne.min_stock_of(fs.id, Goods.AVGAS)
	if sp != null:
		sp.grab_focus()
	await _key(KEY_RIGHT)
	clock.advance_steps(1)
	var min1 := ne.min_stock_of(fs.id, Goods.AVGAS)
	var min_ok := sp != null and min1 > min0 and int(_last(RoleCommand.SET_MIN_STOCK).get("peer", 0)) == 1
	# Blatt umschlagen (Bild↓), Fahrplan ziehen: Kasten → Strecke Tanklager (Tastatur: aufnehmen, ablegen)
	await _key(KEY_PAGEDOWN)
	await _step(2)
	var on_page1: bool = p.akte.page == 1 and p.akte.spot_by_id("kasten") != null
	var picked := p.activate_spot("kasten")
	await _step(2)
	var carrying: bool = not p.akte.carry.is_empty()
	var dropped := p.activate_spot("strecke:%d" % fs.id)
	clock.advance_steps(1)
	var disp := _last(RoleCommand.DISPATCH_CONVOY)
	var moving := cs.convoys(B).filter(func(c): return c.to_store == fs.id and c.state != Convoy.State.IDLE).size() == 1
	await _step(3)
	var flag_shown: bool = (p.akte.sheet.sections as Array).filter(func(s): return s.kind == &"convoys")[0].rows.any(
		func(r): return int(r.store_id) == fs.id and not (r.flags as Array).is_empty())
	# Steckreihenfolge: Bunker vor Tanklager (Bunker aufnehmen, auf die Karte des Tanklagers legen)
	var pick2 := p.activate_spot("prio:%d" % ab.id)
	var drop2 := p.activate_spot("prio:%d" % fs.id)
	clock.advance_steps(1)
	var prio_ok := pick2 and drop2 and ne.store_priority.size() >= 2 and ne.store_priority[0] == ab.id
	var bonus_ok := SupplyBrain._rank_bonus(ne, ab.id, &"ammo_bunker") < SupplyBrain._rank_bonus(ne, fs.id, &"fuel_store")
	# Esc legt zuerst zurück, was in der Hand ist, dann schließt es
	p.activate_spot("kasten")
	await _key(KEY_ESCAPE)
	var esc_drop: bool = p.akte.carry.is_empty() and w.is_open()
	# Kreidezahlen in der Halle
	w.update_hall_props()
	var chalk_mine := w.chalk != null and w.chalk.text.contains("Benzin") and w.chalk.text.count("~") == 0
	rs.release(1, B, S)
	w.close()
	w.update_hall_props()
	var chalk_other := w.chalk != null and w.chalk.text.contains("~") and w.chalk.modulate.a < 0.6
	w.queue_free()
	get_tree().root.size = old
	var ok: bool = data_ok and first_is_spot and min_ok and on_page1 and picked and carrying and dropped and bool(disp.get("ok", false)) \
		and int(disp.get("peer", 0)) == 1 and moving and flag_shown and prio_ok and bonus_ok and esc_drop and chalk_mine and chalk_other
	return [ok, "Daten %s [%s %s %s %s] (Gast %d Stellen), erste Stelle markiert %s, Mindest %d → %d %s, Blatt 2 %s, Kasten %s/%s → Strecke %s %s fährt %s Fähnchen %s, Rang %s %s (%s), Esc %s, Kreide %s/%s" % [
		data_ok, d.form, _kinds(d), _interactive(d), (_sections(d, 0)[2].series as Array).size(), guest_inter, first_is_spot, min0, min1, min_ok, on_page1, picked, carrying, dropped, disp, moving, flag_shown,
		prio_ok, ne.store_priority, bonus_ok, esc_drop, chalk_mine, chalk_other]]
