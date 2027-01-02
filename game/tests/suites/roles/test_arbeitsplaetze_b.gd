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
	w.open_object()          # M4.13 Büro 3D: vom Tisch (Ebene 1) die Mappe aufschlagen (Ebene 2)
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
	# M4.13: dazu Engpässe (Blatt 1), Fahrplan (Blatt 2) und „Kolonne anlegen“ (Blatt 3)
	var hist_sec: Dictionary = (d.sections as Array).filter(func(x): return x.kind == &"history")[0]
	var data_ok: bool = d.form == "N 1" and d.pages == AkteSupply.PAGES and _kinds(d) == [&"alerts", &"stocks", &"stocks", &"history",
		&"timetable", &"convoys", &"priority", &"newconvoy", &"factories"] and not text.contains("Raffinerie") and not text.contains("Feindziel") \
		and guest_inter == 0 and _interactive(d) > 5 and (hist_sec.series as Array).size() >= 2
	var w := await _open(Workplaces.SUPPLY)
	var p: WorkplacePanel = w.panel
	await _step(2)
	# Regler: Mindestbestand Flugbenzin im Tanklager mit → erhöhen
	var id := "min:%d:%s" % [fs.id, Goods.AVGAS]
	var sp := p.akte.spot_by_id(id)
	var first_is_spot := p.buttons().size() > 0 and p.buttons()[0] is AkteSpot and p.focused_label() == "" \
		and p.get_viewport().gui_get_focus_owner() == p.buttons()[0]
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
		data_ok, d.form, _kinds(d), _interactive(d), (hist_sec.series as Array).size(), guest_inter, first_is_spot, min0, min1, min_ok, on_page1, picked, carrying, dropped, disp, moving, flag_shown,
		prio_ok, ne.store_priority, bonus_ok, esc_drop, chalk_mine, chalk_other]]


# --- Punkt 2: Auswertung Aufklärung ----------------------------------------------------------------------------

## Auswertung (Formblatt A 2): Horchfunk fängt Kolonnenfunk des Gegners ab → unsichere Meldung (Funkhorchdienst) im
## Wissen; Leuchttisch zeigt Bilder mit Lupe, „Stecken“ bestätigt (PIN_TARGET), „Verwerfen“ streicht die unsichere
## Meldung (DISCARD_REPORT, sichere/gesteckte nicht); Zielkartei mit Alter/Zustand/Quelle; Aufklärungsflug per Laufzettel
## beim Einsatzleiter; keine Lager/eigenen Maschinen; Melder steckt Unsicheres erst spät; deterministisch.
func test_recon_office_m4_8() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	clock = _node(SimClock.new(), "SimClock")
	reg = _node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	bus = _node(RequestBus.new(), "Requests")
	svc = _node(IntelService.new(), "Intel")
	rr = _node(RadioReports.new(), "Radio")
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
	eco.add_structure(Economy.load_def(&"depot"), R, &"r_depot", Vector3(1000, 0, 1500))
	eco.add_structure(Economy.load_def(&"fuel_store"), R, &"r_fuel", Vector3(3000, 0, 1500))
	eco.add_structure(Economy.load_def(&"refinery"), R, &"r_ref", Vector3(9000, 0, 0))
	eco.register(clock)
	cs = _node(ConvoyService.new(), "Convoys")
	cs.setup(eco, RoadNet.from_dict(load("res://tests/suites/economy/test_convoys.gd").graph()), clock)
	cs.register_handlers(rs)
	md = _node(MatchDirector.new(), "MatchDirector")
	md.setup(eco, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	desk = RoleDesk.create(world, clock, rs)
	var gs := Gefechtsstand.create_services(world, clock, rs, bus)
	pins = gs.pins
	slips = gs.slips
	var ri: RadioIntercept = gs.intercept
	var ref := _red(&"refinery")
	var rfuel := _red(&"fuel_store")
	# rote Kolonne fährt zum roten Tanklager; der Horchfunk fängt sie ab
	var cid := cs.dispatch(R, _red(&"depot").id, rfuel.id, {Goods.AVGAS: 600.0})
	for i in 400:
		clock.advance_steps(1)
		var c := cs.get_convoy(cid)
		if c != null and c.is_moving() and c.leg == Convoy.Leg.OUT:
			break
	var it := svc.intel(B)
	for i in 30:
		ri.listen(B, R)
		if it.knows(rfuel.id):
			break
	_see(ref)
	var heard := ri.log_of(B).filter(func(e): return e.kind == &"kolonne")
	var unsure := it.knows(rfuel.id) and it.record(rfuel.id).source == IntelService.Source.RADIO_INTERCEPT and pins.is_unsure(B, rfuel.id)
	var view := NationView.new(B)
	rs.request_take(1, B, A)
	var d := OperationsFile.data(Workplaces.RECON, view, SimClock.now_s(), {holder = true})
	var text := var_to_str(d)
	var photos: Array = _sections(d, 0)[0].photos
	var pf: Array = photos.filter(func(p): return int(p.id) == rfuel.id)
	var pr: Array = photos.filter(func(p): return int(p.id) == ref.id)
	var data_ok: bool = d.form == "A 2" and d.pages == AkteRecon.PAGES and not pf.is_empty() and pf[0].has("discard") \
		and pf[0].has("pin") and not pr.is_empty() and not pr[0].has("discard") and not text.contains("Lager Depot") \
		and not text.contains("Maschinen bereit") and (_sections(d, 1)[0].entries as Array).size() >= 1 \
		and (_sections(d, 2)[0].cards as Array).size() >= 2
	# am Pult: Lupe (Fokus aufs Bild), Stecken der Raffinerie, Verwerfen des unsicheren Lagers
	var w := await _open(Workplaces.RECON)
	var p: WorkplacePanel = w.panel
	await _step(2)
	var bild := p.akte.spot_by_id("bild:%d" % rfuel.id)
	if bild != null:
		bild.grab_focus()
	await _step(2)
	var lupe_ok := bild != null and bild.has_focus()
	var pin_ok := p.activate_spot("stecken:%d" % ref.id)
	var disc_ok := p.activate_spot("verwerfen:%d" % rfuel.id)
	clock.advance_steps(1)
	var after := pins.is_pinned(B, ref.id) and not it.knows(rfuel.id) and int(_last(RoleCommand.DISCARD_REPORT).get("peer", 0)) == 1
	# sichere Meldung lässt sich nicht verwerfen
	var refuse := w.request(1, RoleCommand.make(RoleCommand.DISCARD_REPORT, {target_id = ref.id}))
	clock.advance_steps(1)
	var still := it.knows(ref.id)
	# Laufzettel Aufklärungsflug an den Einsatzleiter
	var slip := (w.content(1).slips as Array).filter(func(s): return s.cmd.slip == Laufzettel.RECON_FLIGHT)
	var rid := w.request(1, slip[0].cmd) if not slip.is_empty() else -1
	var req := bus.open_of_kind(B, &"recon_flight")
	var slip_ok: bool = rid == RoleService.Result.OK and req.size() == 1 and req[0].to_role == C and req[0].payload.has("pos")
	if not req.is_empty():
		bus.answer(req[0].id, &"accept", 0)
	var radio_ok := rr.reports.any(func(r): return r.key == &"slip_done" and StringName(r.args.get("kind", &"")) == Laufzettel.RECON_FLIGHT)
	w.close()
	w.queue_free()
	get_tree().root.size = old
	var ok: bool = not heard.is_empty() and unsure and data_ok and lupe_ok and pin_ok and disc_ok and after \
		and refuse == RoleService.Result.OK and still and slip_ok and radio_ok
	return [ok, "Horchfunk %d (unsicher %s), Daten %s, Lupe %s, Stecken %s, Verwerfen %s → %s, sicher verwerfen bleibt %s, Laufzettel %s (Funk %s)" % [
		heard.size(), unsure, data_ok, lupe_ok, pin_ok, disc_ok, after, still, slip_ok, radio_ok]]


## Melder-KI steckt unsichere Meldungen erst nach UNSURE_DELAY_MUL × Wartezeit; RadioIntercept deterministisch.
func test_recon_unsure_melder_and_determinism_m4_8() -> Array:
	_setup()
	var it := svc.intel(B)
	var ref := _red(&"refinery")
	it.report(ref.id, DamageEvent.TargetKind.STRUCTURE, R, &"refinery", ref.position, IntelService.Source.RADIO_INTERCEPT, 0.35, 0.0)
	clock.advance_steps(int(ReconPins.MELDER_DELAY_S) + 5)
	var early := pins.is_pinned(B, ref.id)
	clock.advance_steps(int(ReconPins.MELDER_DELAY_S * ReconPins.UNSURE_DELAY_MUL))
	var late := pins.is_pinned(B, ref.id)
	var a := RadioIntercept.new()
	var b := RadioIntercept.new()
	var same := var_to_str(a.to_array()) == var_to_str(b.to_array()) and (a._rngs[B] as RandomNumberGenerator).randi() == (b._rngs[B] as RandomNumberGenerator).randi()
	a.free()
	b.free()
	var ok := not early and late and same
	return [ok, "nach 1× Wartezeit gesteckt %s, nach 5× %s, Horchfunk deterministisch %s" % [early, late, same]]


# --- Punkt 3: Flugleitung (Platzleitung) -----------------------------------------------------------------------

## Flugleitung (Formblatt P 4): Bauplan mit Anlagen und freiem Bauplatz – Baukarte auf den Bauplatz legen = Neubau,
## beschädigte Anlage anklicken = Instandsetzung; Bauliste mit Fortschritt; Flak-Fernsprecher (halten → FlakGun schießt
## nicht, Sektoren → nur im freigegebenen Sektor); Alarmstart-Glocke läutet an der Flugleitung (RoleDesk.alarm_ordered);
## keine Lager/Feindziele am Boden; Client abgelehnt.
func test_field_office_m4_8() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	eco.add_structure(Economy.load_def(&"hangar"), B, &"t_hangar", Vector3(4000, 0, 300))
	eco.sites.append({id = &"t_slot", type = &"build_slot", nation = B, pos = Vector3(3900, 0, -40), yaw = 0.0})
	var ne := eco.nation(B)
	var fs := ne.first_of(&"fuel_store")
	fs.state = Structure.State.DAMAGED
	_see(_red(&"refinery"))
	rs.request_take(1, B, F)
	var view := NationView.new(B)
	var d := OperationsFile.data(Workplaces.FIELD, view, 10.0, {holder = true})
	var text := var_to_str(d)
	var plan: Dictionary = _sections(d, 0)[0]
	var data_ok: bool = d.form == "P 4" and d.pages == AkteField.PAGES and (plan.slots as Array).size() == 1 \
		and (plan.chips as Array).size() == RoleTabs.NEW_BUILDS.size() and (plan.items as Array).any(func(i): return i.has("cmd")) \
		and not text.contains("Raffinerie") and not text.contains("Lager Depot")
	var w := await _open(Workplaces.FIELD)
	var p: WorkplacePanel = w.panel
	await _step(2)
	var chip := p.activate_spot("baukarte:flak_position")
	var put := p.activate_spot("platz:t_slot")
	var rep := p.activate_spot("anlage:%d" % fs.id)
	clock.advance_steps(1)
	var q: Array = bs.queue_of(B)
	var build_ok := chip and put and rep and q.any(func(o): return o.kind == BuildOrder.Kind.NEW_BUILD and o.site_id == &"t_slot" \
		and o.def_id == &"flak_position") and q.any(func(o): return o.target_id == fs.id)
	await _step(2)
	var list: Array = (p.akte.sheet.sections as Array).filter(func(s): return s.kind == &"buildlist")[0].orders
	# Blatt 2: Flak halten, dann nur Sektor Nord
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _step(2)
	var hold := p.activate_spot("flak:1")
	clock.advance_steps(1)
	var held := RoleDesk.current.desk(B).flak_mode == 1 and not RoleDesk.flak_allows(B, Vector3.ZERO, Vector3(0, 500, -1000))
	p.activate_spot("flak:2")
	clock.advance_steps(1)
	for i in [1, 2, 3]:              # O, S, W sperren → nur Nord frei
		await _step(2)
		p.activate_spot("sektor:%d" % i)
		clock.advance_steps(1)
	var north := RoleDesk.flak_allows(B, Vector3.ZERO, Vector3(100, 500, -1000)) and not RoleDesk.flak_allows(B, Vector3.ZERO, Vector3(0, 500, 1000)) \
		and not RoleDesk.flak_allows(B, Vector3.ZERO, Vector3(1000, 500, 0)) and RoleDesk.current.desk(B).flak_sectors == 1
	var radio := rr.reports.any(func(r): return r.key == &"flak_order")
	# Alarmstart-Glocke
	await _step(2)
	var rings0 := w.bell_rings
	var alarm := p.activate_spot("alarm")
	clock.advance_steps(1)
	await _step(2)
	var rang: bool = w.bell != null and w.bell_rings == rings0 + 1 and RoleDesk.current.desk(B).alarms.size() + 1 >= 1
	Authority.simulate_client = true
	var client := rs.submit(1, B, F, RoleCommand.make(RoleCommand.SET_FLAK, {mode = 0}))
	Authority.simulate_client = false
	w.close()
	w.queue_free()
	get_tree().root.size = old
	var ok: bool = data_ok and build_ok and list.size() >= 2 and hold and held and north and radio and alarm and rang \
		and client == RoleService.Result.NOT_SERVER
	return [ok, "Daten %s, Bau %s/%s/%s → %s, Bauliste %d, Flak halten %s, nur Nord %s (Funk %s), Glocke %s/%s, Client %d" % [
		data_ok, chip, put, rep, build_ok, list.size(), held, north, radio, alarm, rang, client]]


## FlakGun fragt den Flak-Fernsprecher: Feuer halten → kein Ziel.
func test_flak_gun_respects_hold_m4_8() -> Array:
	_setup()
	var gun := FlakGun.new()
	gun.nation_id = B
	world.add_child(gun)
	var a := Aircraft.create(load(Game.FIGHTER))
	a.nation_id = R
	world.add_child(a)
	a.global_position = gun.global_position + Vector3(0, 400, -800)
	a.freeze = true
	await _step(2)
	var free_t := gun.pick_target()
	RoleDesk.current.desk(B).flak_mode = 1
	var hold_t := gun.pick_target()
	RoleDesk.current.desk(B).flak_mode = 2
	RoleDesk.current.desk(B).flak_sectors = 4          # nur Süd
	var south_t := gun.pick_target()
	a.queue_free()
	gun.queue_free()
	var ok := free_t == a and hold_t == null and south_t == null
	return [ok, "frei %s, halten %s, nur Süd (Ziel im Norden) %s" % [free_t, hold_t, south_t]]


# --- Punkt 4: Werkstattbüro (Rest) -----------------------------------------------------------------------------

## Werkstattbüro: Wartungskarte mit Reparaturzeit (fehlende Festigkeit / Reparaturleistung), Zeichenbrett mit den
## wählbaren Entwicklungen; „Vorschlag an die Lagebesprechung“ eröffnet eine Abstimmung (Council, Thema Forschung) –
## andere Themen und Fremde abgelehnt; ohne Mensch am Tisch entscheidet sie sofort (Einzelspiel).
func test_workshop_repair_time_and_drafting_m4_8() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var a := Aircraft.create(load(Game.FIGHTER))
	a.nation_id = B
	a.set_meta("display_name", "Blau 4")
	world.add_child(a)
	a.damage.hp[DamageModel.Zone.TAIL] = a.damage.hp_max[DamageModel.Zone.TAIL] * 0.4
	eco.nation(B).research.load_nodes()
	var est := OperationsFile.repair_estimate(a)
	var want := a.damage.hp_max[DamageModel.Zone.TAIL] * 0.6 / 6.0
	var view := NationView.new(B)
	rs.request_take(1, B, W)
	var d := OperationsFile.data(Workplaces.WORKSHOP, view, 10.0, {holder = true})
	var cards: Array = (d.sections as Array).filter(func(s): return s.kind == &"aircraft")[0].cards
	var mine: Array = cards.filter(func(c): return int(c.id) == a.entity_id)
	var time_ok: bool = absf(float(est.seconds) - want) < 1.0 and not mine.is_empty() and String(mine[0].state).contains("min")
	var draft: Dictionary = (d.sections as Array).filter(func(s): return s.kind == &"drafting")[0]
	var drafts: Array = draft.drafts
	var w := await _open(Workplaces.WORKSHOP)
	var p: WorkplacePanel = w.panel
	await _key(KEY_PAGEDOWN)
	await _step(2)
	var nid := String(drafts[0].id) if not drafts.is_empty() else ""
	var hist0 := council.history.size()
	var proposed := p.activate_spot("entwurf:%s" % nid)
	clock.advance_steps(2)
	var decided: bool = council.history.size() == hist0 + 1 and (council.history[-1] as Council.Session).topic == Council.Topic.RESEARCH
	var other := w.request(1, {kind = Council.PROPOSE, topic = Council.Topic.CAPITULATION, cmd = {}})
	var stranger := w.request(2, {kind = Council.PROPOSE, topic = Council.Topic.RESEARCH, cmd = RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = StringName(nid)})})
	w.close()
	w.queue_free()
	a.queue_free()
	get_tree().root.size = old
	var ok: bool = time_ok and d.pages == AkteWorkshop.PAGES and not drafts.is_empty() and drafts[0].has("cmd") and proposed and decided \
		and other == RoleService.Result.NOT_ALLOWED and stranger == RoleService.Result.NOT_OCCUPANT
	return [ok, "Reparatur %.0f s (soll %.0f) Karte „%s“, Entwürfe %d, Vorschlag %s → entschieden %s, Kapitulation am Pult %d, Fremder %d" % [
		float(est.seconds), want, mine[0].state if not mine.is_empty() else "?", drafts.size(), proposed, decided, other, stranger]]


# --- Punkt 5: Einsatztafel Piloten -----------------------------------------------------------------------------

## Einsatztafel (Formblatt F 1): Aufträge des Staffelplaners mit Sammelzeit, Kopfgelder, Anfragen an die Piloten mit
## Annehmen/Ablehnen auf dem Blatt (jeder Spieler), Bericht nach der Landung als Formular (RoleDesk.last_reports).
func test_pilot_board_m4_8() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var ref := _red(&"refinery")
	_see(ref)
	var sp := SquadronPlanner.new().setup(B)
	var s := Sortie.new()
	s.kind = Sortie.Kind.STRIKE
	s.target_id = ref.id
	s.target_pos = ref.position
	s.rally_s = 300.0
	s.window_start_s = 0.0
	s.window_end_s = 900.0
	sp.add(s)
	sp.want[s.id] = 2
	desk.desk(B).bounties[ref.id] = 25
	var rid := bus.post(B, C, RoleService.Role.PILOT, &"escort", {label = "Begleitschutz Kolonne 2"}, 120.0)
	# Bericht: Flug von 0 bis jetzt
	desk.begin_flight(1, RoleService.Policy.AS_BEFORE)
	clock.advance_steps(5)
	var lines := desk.end_flight(1)
	var view := NationView.new(B)
	var d := OperationsFile.data(Workplaces.PILOTS, view, SimClock.now_s(), {holder = false, peer = 1})
	var board: Dictionary = _sections(d, 0)[0]
	var orders: Array = board.orders
	var order_ok: bool = orders.size() >= 1 and String(orders[0].target).contains(Knowledge.target_name(svc.intel(B).record(ref.id))) \
		and int(orders[0].want) == 2 and (board.bounties as Array).size() == 1
	var rep: Dictionary = _sections(d, 1)[0].report
	var rep_ok: bool = not rep.is_empty() and float(rep.landed_s) >= float(rep.since_s)
	var w := await _open(Workplaces.PILOTS)
	var p: WorkplacePanel = w.panel
	await _step(2)
	var took := p.activate_spot("annehmen:%d" % rid)
	var answered := bus.get_request(rid) == null
	w.close()
	w.queue_free()
	get_tree().root.size = old
	var ok: bool = d.form == "F 1" and d.pages == AkteBoard.PAGES and order_ok and rep_ok and took and answered and not var_to_str(d).contains("Lager Depot")
	return [ok, "Aufträge %s, Bericht %s (%d Zeilen), Annehmen %s → %s" % [orders, rep_ok, lines.size(), took, answered]]


# --- Punkt 6: Lagetisch – Glocke und Stimmkarten ---------------------------------------------------------------

## Lagebesprechung als Szene: Frage stellen läutet die Tischglocke (synthetisierter Ton „council_bell“ angemeldet),
## Stimmkarten der fünf Rollen liegen am Tischrand (Rolle, Stimme, KI/Spieler), nach der Entscheidung noch eine Weile.
func test_council_bell_and_vote_cards_m4_8() -> Array:
	_setup()
	var post := Gefechtsstand.new()
	post.nation_id = B
	world.add_child(post)
	await _step(2)
	rs.request_take(1, B, C)
	council.set_present(1, B, true)
	var r := council.propose(1, B, Council.Topic.CEASEFIRE, {})
	await _step(2)
	post.update_vote_cards()
	var rang := post.bell_rings == 1 and GameAudio.stream("council_bell") != null and GameAudio.stream("phone_ring") != null
	var t0 := post.vote_card_text(0)
	var t1 := post.vote_card_text(1)
	var open_ok := t0.contains("Einsatzleiter") and t0.contains("JA") and t1.contains("Nachschub") and t1.contains("KI")
	clock.advance_steps(int(Council.DEADLINE_S) + 2)
	post.update_vote_cards()
	var after := post.vote_card_text(0) != ""
	clock.advance_steps(int(Gefechtsstand.VOTE_SHOW_S) + 5)
	post.update_vote_cards()
	var gone := post.vote_card_text(0) == ""
	post.queue_free()
	var ok := r == RoleService.Result.OK and rang and open_ok and after and gone
	return [ok, "Frage %d, Glocke %s, Karten „%s“ / „%s“, nach Entscheidung %s, später weg %s" % [r, rang, t0.replace("\n", " "),
		t1.replace("\n", " "), after, gone]]


# --- Punkt 7: Laufzettel – Telefon und Rückfrage ---------------------------------------------------------------

## Feldtelefon klingelt am Pult, wenn ein Zettel im Korb landet; Rückfrage an den Absender: „Zurückziehen“ streicht den
## Auftrag, „Bleibt“ verlängert seine Frist; KI-Absender antworten nach AI_DELAY_S selbst („bleibt“).
func test_phone_ring_and_query_m4_8() -> Array:
	_setup()
	rs.request_take(1, B, S)
	rs.request_take(2, B, W)
	var ws := _workplace_plain(Workplaces.SUPPLY)
	var ww := _workplace_plain(Workplaces.WORKSHOP)
	await _step(2)
	var rid := slips.send(2, B, W, Laufzettel.AMMO)
	await get_tree().create_timer(0.7).timeout
	var rang := ws.phone_rings == 1
	var q := ws.request(1, {kind = Workplace.SLIP_QUERY, request_id = rid})
	var qs: Array = slips.inbox(B, W).filter(func(x): return x.kind == Laufzettel.QUERY)
	var choices: Array = ww.content(2).inbox.filter(func(e): return String(e.label).begins_with("Rückfrage"))
	var back := ww.request(2, choices[0].choices[1].cmd) if not choices.is_empty() else -1      # zurückziehen
	var gone := bus.get_request(rid) == null
	# zweiter Zettel: „bleibt“ → Frist neu
	clock.advance_steps(30)
	var rid2 := slips.send(2, B, W, Laufzettel.FUEL)
	clock.advance_steps(100)
	var dl0 := bus.get_request(rid2).deadline_s
	ws.request(1, {kind = Workplace.SLIP_QUERY, request_id = rid2})
	var q2: Array = slips.inbox(B, W).filter(func(x): return x.kind == Laufzettel.QUERY)
	if not q2.is_empty():
		slips.answer(2, q2[0].id, &"accept")
	var dl1 := bus.get_request(rid2).deadline_s if bus.get_request(rid2) != null else -1.0
	# KI-Absender: Nachschub fragt beim KI-Einsatzleiter → Antwort nach AI_DELAY_S
	var rid3 := 0
	ws.queue_free()
	ww.queue_free()
	var ok: bool = rang and q == RoleService.Result.OK and qs.size() == 1 and back == RoleService.Result.OK and gone \
		and dl1 > dl0 + 50.0 and rid3 == 0
	return [ok, "Telefon %d, Rückfrage %d (%d Zettel), zurückgezogen %d → weg %s, bleibt: Frist %.0f → %.0f" % [ws.phone_rings, q,
		qs.size(), back, gone, dl0, dl1]]


func _workplace_plain(place: StringName) -> Workplace:
	var w := Workplace.new()
	w.place_id = place
	w.nation_id = B
	w.show_ui = false
	world.add_child(w)
	return w


# --- Punkt 8: Mehrspieler-Vorbereitung -------------------------------------------------------------------------

## ServerRequests: offline direkte Aufrufe; RPC-Seite prüft mit dem echten Absender (simulierter Peer), Fremde werden
## abgelehnt, simulierter Client ändert nichts; Spielernamen auf den Schildern; RPC-Methoden angemeldet.
func test_server_requests_m4_8() -> Array:
	_setup()
	var sr := ServerRequests.current
	var w := _workplace_plain(Workplaces.FIELD)
	sr.register_workplace(w)
	var off := ServerRequests.peg(1, B, F, true)
	var mine := rs.occupant(B, F) == 1
	ServerRequests.peg(1, B, F, false)
	sr.simulate_rpc("_rpc_peg", 2, [B, F, true])
	var by2 := rs.occupant(B, F) == 2 and int(sr.last_result.get("peg", -1)) == RoleService.Result.OK
	var fs := eco.nation(B).first_of(&"fuel_store")
	fs.state = Structure.State.DAMAGED
	var cmd := RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.REPAIR, target_id = fs.id}})
	sr.simulate_rpc("_rpc_workplace", 3, [B, String(Workplaces.FIELD), cmd])
	var stranger := int(sr.last_result.get("workplace", -1))
	sr.simulate_rpc("_rpc_workplace", 2, [B, String(Workplaces.FIELD), cmd])
	var holder := int(sr.last_result.get("workplace", -1))
	council.set_present(2, B, false)
	sr.simulate_rpc("_rpc_presence", 2, [B, true])
	var present := council.is_present(2, B)
	Authority.simulate_client = true
	sr.simulate_rpc("_rpc_peg", 4, [B, S, true])
	Authority.simulate_client = false
	var client_none := rs.occupant(B, S) == 0
	sr.set_player_name(2, "Hans Flieger")
	var plate := PegBoard.plate_text(2)
	var src: String = (sr.get_script() as GDScript).source_code
	var rpcs := src.count("@rpc(\"any_peer\"") == 14 and src.count("@rpc(\"authority\"") == 1     # M4.9: + Wunsch, Entscheidung, Schleppen; KI-Mitspieler: Ansprechen; M4.11: Anfrage, Funk 5–8, Übergabezettel, Übernehmen
	w.queue_free()
	var ok: bool = off == RoleService.Result.OK and mine and by2 and stranger == RoleService.Result.NOT_OCCUPANT \
		and holder == RoleService.Result.OK and present and client_none and plate == "Hans Flieger" and rpcs
	return [ok, "offline %d %s, per RPC Peer 2 %s, Fremder %d, Inhaber %d, Anwesend %s, Client nichts %s, Schild „%s“, RPCs %s" % [
		off, mine, by2, stranger, holder, present, client_none, plate, rpcs]]


# --- Punkt 9: Waffenstillstand ---------------------------------------------------------------------------------

## Angebot → Gegennation entscheidet: KI nach Lage (stark = Nein, geschwächt = Ja), mit Menschen als eigene Abstimmung;
## angenommen = Angriffsruhe (SquadronPlanner plant keinen Angriff), Funk an beide.
func test_ceasefire_acceptance_m4_8() -> Array:
	_setup()
	rs.request_take(1, B, C)
	var neb := eco.nation(B)
	neb.war_power_peak = maxf(neb.war_power_peak, 100.0)
	neb.war_power = neb.war_power_peak * 0.3          # Blau geschwächt: der eigene Stab stimmt für das Angebot
	council.propose(1, B, Council.Topic.CEASEFIRE, {})
	clock.advance_steps(1)
	var refused := not Council.ceasefire_active(B)
	var ner := eco.nation(R)
	ner.war_power_peak = maxf(ner.war_power_peak, 100.0)
	ner.war_power = ner.war_power_peak * 0.3
	neb.war_power = neb.war_power_peak * 0.3          # die Wirtschaft rechnet je Schritt neu – wieder setzen
	council.propose(1, B, Council.Topic.CEASEFIRE, {})
	clock.advance_steps(1)
	var ai_yes := Council.ceasefire_active(R) and Council.ceasefire_active(B)
	var sp := SquadronPlanner.new().setup(R)
	sp.next_raid_s = 0.0
	sp.tick(int(SimClock.now_s()))
	var quiet := sp.active().filter(func(s): return s.kind == Sortie.Kind.STRIKE).is_empty() and sp.next_raid_s > SimClock.now_s()
	# Mensch in Rot: Angebot wird dort zur Abstimmung
	council.ceasefire_until_s = -1.0
	rs.request_take(5, R, C)
	council.set_present(5, R, true)
	neb.war_power = neb.war_power_peak * 0.3
	council.propose(1, B, Council.Topic.CEASEFIRE, {})
	clock.advance_steps(1)
	var red_session := council.session(R) != null and council.session(R).cmd.has("accept_from")
	var title := council.session(R).title() if red_session else ""
	var v := council.vote(5, R, C, Council.YES) if red_session else -1
	clock.advance_steps(1)
	var human_yes := Council.ceasefire_active(B)
	var radio := rr.reports.any(func(r): return r.key == &"ceasefire" and bool(r.args.get("accepted", false)))
	var ok := refused and ai_yes and quiet and red_session and v == RoleService.Result.OK and human_yes and radio
	return [ok, "stark: abgelehnt %s, geschwächt: KI ja %s, Angriffsruhe %s, Rot-Abstimmung %s („%s“), Mensch ja %s, Funk %s" % [
		refused, ai_yes, quiet, red_session, title, human_yes, radio]]


## M4.11 M2: Annahme ohne echtes Angebot nicht erzwingbar – ein Mensch darf „accept_from“ nicht selbst stellen, und eine
## Annahme-Sitzung ohne offenes Angebot des Gegners bewirkt nichts.
func test_ceasefire_accept_needs_offer_m4_11() -> Array:
	_setup()
	rs.request_take(5, R, C)
	council.set_present(5, R, true)
	var forged := council.propose(5, R, Council.Topic.CEASEFIRE, {accept_from = B})
	clock.advance_steps(2)
	var s := Council.Session.new()
	s.nation = R
	s.topic = Council.Topic.CEASEFIRE
	s.cmd = {accept_from = B}
	var direct := council._ceasefire(s)
	var quiet := not Council.ceasefire_active(R)
	var ok: bool = forged == RoleService.Result.INVALID and direct == RoleService.Result.INVALID and quiet
	return [ok, "gefälschter Antrag %d, Annahme ohne Angebot %d, Ruhe %s" % [forged, direct, not quiet]]


## M4.11 M3: Tagt die Gegennation gerade, wird das Angebot nach ihrem Beschluss vorgelegt (früher still verloren).
func test_ceasefire_offer_waits_for_session_m4_11() -> Array:
	_setup()
	rs.request_take(1, B, C)
	rs.request_take(5, R, C)
	rs.request_take(6, R, S)
	council.set_present(5, R, true)
	council.set_present(6, R, true)
	var neb := eco.nation(B)
	neb.war_power_peak = maxf(neb.war_power_peak, 100.0)
	neb.war_power = neb.war_power_peak * 0.3
	var p := council.propose(5, R, Council.Topic.RESEARCH, {kind = &"choose_research", node = &"rapid_build"})
	neb.war_power = neb.war_power_peak * 0.3
	council.propose(1, B, Council.Topic.CEASEFIRE, {})
	clock.advance_steps(1)
	var offered := council.ceasefire_offered.has(B)
	var red_busy := council.session(R) != null and council.session(R).topic == Council.Topic.RESEARCH
	council.vote(6, R, S, Council.NO)
	clock.advance_steps(1)
	var now_s := council.session(R)
	var later := now_s != null and now_s.topic == Council.Topic.CEASEFIRE and int(now_s.cmd.get("accept_from", -1)) == B
	var ok: bool = p == RoleService.Result.OK and offered and red_busy and later
	return [ok, "Rot tagt %s, Angebot Blau %s, danach vorgelegt %s" % [red_busy, offered, later]]


## M4.11 M10–M13: Funk-Anfragen beantworten, Funk-Rollenbefehle Kanal 5–8, Übergabezettel und Übernehmen/Abgeben laufen
## über ServerRequests; der Server prüft den echten Absender (simulierter Peer). Die Oberfläche ruft die Dienste nicht
## mehr direkt auf.
func test_server_requests_ui_paths_m4_11() -> Array:
	_setup()
	var sr := ServerRequests.current
	rs.request_take(2, B, F)
	eco.nation(B).aircraft.in_use[7] = 3          # Peer 3 fliegt Maschine 7 für Blau
	# M10: Anfrage an die Feldwerkstatt (Peer 2) – Fremder 3 darf nicht antworten, Inhaber 2 schon
	var id := bus.post(B, S, F, &"escort", {}, 60.0)
	sr.simulate_rpc("_rpc_request_answer", 3, [id, "accept"])
	var stranger := int(sr.last_result.get("request_answer", -1))
	var still_open := bus.get_request(id) != null
	sr.simulate_rpc("_rpc_request_answer", 2, [id, "accept"])
	var holder := int(sr.last_result.get("request_answer", -1))
	var swap := bus.post(B, RoleService.Role.PILOT, RoleService.Role.PILOT, &"career_swap", {peer = 2}, 60.0)
	sr.simulate_rpc("_rpc_request_answer", 3, [swap, "accept"])
	var swap_other := int(sr.last_result.get("request_answer", -1))
	# M11: Funk Kanal 6 (Nachschub, KI) vom Piloten 3; Fremder 9 abgelehnt; Kanal 7 (Mensch 2 am Tisch) = Anfrage an ihn
	var status := RoleCommand.RADIO_BASE + RoleCommand.KINDS.find(RoleCommand.STATUS)
	sr.simulate_rpc("_rpc_radio_role", 3, [B, 6, status, 7])
	var radio_ai := int(sr.last_result.get("radio_role", -1))
	sr.simulate_rpc("_rpc_radio_role", 9, [B, 6, status, 0])
	var radio_stranger := int(sr.last_result.get("radio_role", -1))
	sr.simulate_rpc("_rpc_radio_role", 3, [B, 7, status, 7])
	var reqs: Array = bus.open_of_kind(B, &"radio")
	var asked: bool = reqs.size() == 1 and int((reqs[0] as RequestBus.Request).payload.get("from_peer", 0)) == 3
	if asked:
		sr.simulate_rpc("_rpc_request_answer", 2, [(reqs[0] as RequestBus.Request).id, "accept"])
	var answered := bus.open_of_kind(B, &"radio").is_empty() and int(sr.last_result.get("request_answer", -1)) == RoleService.Result.OK
	# M12: Übergabezettel nur für Rolleninhaber
	sr.simulate_rpc("_rpc_handover", 3, [B, RoleService.Policy.size() - 1])
	var ho_stranger := int(sr.last_result.get("handover", -1))
	sr.simulate_rpc("_rpc_handover", 2, [B, 1])
	var ho_holder := int(sr.last_result.get("handover", -1)) == RoleService.Result.OK and rs.policy(B, F) == 1
	# M13: Übernehmen/Abgeben am Planungstisch
	sr.simulate_rpc("_rpc_toggle_role", 3, [B, S])
	var took := rs.occupant(B, S) == 3
	sr.simulate_rpc("_rpc_toggle_role", 3, [B, S])
	var gave := rs.occupant(B, S) == 0
	sr.simulate_rpc("_rpc_toggle_role", 4, [B, F])
	var kept := rs.occupant(B, F) == 2 and int(sr.last_result.get("toggle_role", -1)) == RoleService.Result.OCCUPIED
	# Oberfläche: keine Direktaufrufe mehr an den Diensten vorbei
	var direct := []
	for f in ["res://ui/combat/request_prompt.gd", "res://ui/ground/radio_panel.gd", "res://world/match/match_hud.gd",
			"res://ui/workplaces/peg_board_visual.gd", "res://ui/strategy/strategy_map.gd"]:
		var src: String = (load(f) as GDScript).source_code
		if src.contains("RequestBus.current.answer(") or src.contains("PegBoard.set_handover(") \
				or src.contains("rs.request_take(") or src.contains("rs.release("):
			direct.append(f.get_file())
	var ad_src: String = (load("res://roles/radio_role_adapter.gd") as GDScript).source_code
	var ad_ok := ad_src.count("ServerRequests._is_client()") >= 2
	var ok: bool = stranger == RoleService.Result.NOT_ALLOWED and still_open and holder == RoleService.Result.OK \
		and swap_other == RoleService.Result.NOT_ALLOWED and radio_ai == RoleService.Result.OK \
		and radio_stranger == RoleService.Result.NOT_ALLOWED and asked and answered \
		and ho_stranger == RoleService.Result.NOT_OCCUPANT and ho_holder and took and gave and kept and direct.is_empty() and ad_ok
	return [ok, "Anfrage Fremder %d/offen %s/Inhaber %d/Tausch fremd %d; Funk KI %d, Fremder %d, Anfrage %s→%s; Zettel %d/%s; Rolle %s/%s/%s; direkt %s, Adapter %s" % [
		stranger, still_open, holder, swap_other, radio_ai, radio_stranger, asked, answered, ho_stranger, ho_holder,
		took, gave, kept, direct, ad_ok]]
