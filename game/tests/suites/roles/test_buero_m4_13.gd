extends TestSuite
## M4.13 „Büro übersichtlicher“ (PO 01.01.2027, docs/recherche_buero_ui.md): einheitliches Pult-Schema (Kopfleiste mit
## Kennzahlen, Reiter links, Detail rechts, Tastenleiste unten), Forschungsordner mit Karteikarten und besser/schlechter,
## Vergleich, Fahrplan und Kolonne anlegen in drei Schritten, Engpass-Warnungen; Bedienketten je Pult (Controller kommt
## überall hin und wieder heraus), keine Überlappungen, nur Anzeige (Regeln/Balance unverändert).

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

const B := Nations.BLUE
const R := Nations.RED
const S := RoleService.Role.SUPPLY
const W := RoleService.Role.WORKSHOP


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
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
	eco.add_structure(Economy.load_def(&"ammo_bunker"), B, &"t_ammo", Vector3(3000, 0, 1500))
	eco.add_structure(Economy.load_def(&"creek_bridge"), B, &"t_bridge", Vector3(2015, 0, 0))
	eco.add_structure(Economy.load_def(&"institute"), B, &"t_inst", Vector3(-3000, 0, 0))
	eco.add_structure(Economy.load_def(&"refinery"), B, &"t_ref", Vector3(-2000, 0, 800))
	eco.add_structure(Economy.load_def(&"refinery"), R, &"r_ref", Vector3(9000, 0, 0))
	eco.register(clock)
	cs = _node(ConvoyService.new(), "Convoys")
	cs.setup(eco, RoadNet.from_dict(load("res://tests/suites/economy/test_convoys.gd").graph()), clock)
	bs = _node(BuildService.new(), "Build")
	bs.setup(eco, cs, clock)
	cs.register_handlers(rs)
	bs.register_handlers(rs)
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
	for n in Nations.COUNT:
		eco.nation(n).research.load_nodes()


func _key(code: int, shift := false) -> void:
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.shift_pressed = shift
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


# --- Forschung: Ordner und Karteikarten -------------------------------------------------------------------------

## Jeder Knoten liegt in einem Ordner; Karten tragen Zustand, Kosten, Dauer beim Institutstempo und besser/schlechter
## mit echten Zahlen (12,7 mm: mehr Schaden, weniger Kadenz und Schuss; Kolonnenführung: +1 Lkw; Tier II: gesperrt mit
## Grund); Vergleich 12,7 mm ↔ 2 cm.
func test_research_catalog_cards() -> Array:
	_setup()
	var ne := eco.nation(B)
	var cards := ResearchCatalog.cards(ne)
	var by := {}
	for c in cards:
		by[c.id] = c
	var folders_ok := cards.size() == Research.NODE_IDS.size() and cards.all(func(c): return ResearchCatalog.FOLDERS.any(func(f): return f[0] == c.folder))
	var g: Dictionary = by.get("weapon_127", {})
	var better := " | ".join(g.get("better", []))
	var worse := " | ".join(g.get("worse", []))
	var gun_ok := better.contains("Schaden je Treffer 10 → 30") and worse.contains("Kadenz 1.150 → 800") and worse.contains("Schuss je Waffe 500 → 250") \
		and String(g.state) == "open" and int(g.minutes) == 9
	var cv: Dictionary = by.get("convoy_command", {})
	var convoy_ok := " ".join(cv.get("better", [])).contains("Lkw je Kolonne 2 → 3")
	var t2: Dictionary = by.get("tier2", {})
	var tier_ok := String(t2.state) == "locked" and String(t2.lock_reason).contains("3") and " ".join(t2.get("worse", [])).contains("Funk")
	var w20: Dictionary = by.get("weapon_20", {})
	var lock20 := String(w20.state) == "locked" and String(w20.lock_reason).contains("12,7")
	var ref: Dictionary = by.get("high_octane", {})
	var ref_ok := " ".join(ref.get("better", [])).contains("Flugbenzin 100 → 125")
	var cmp := ResearchCatalog.compare(g, w20)
	var dmg: Array = cmp.filter(func(e): return e.label == "Schaden je Treffer")
	var cmp_ok: bool = not dmg.is_empty() and dmg[0].better == "b" and cmp.any(func(e): return e.label == "Kadenz" and e.better == "a")
	# läuft / erforscht
	ne.research.choose(&"weapon_127")
	ne.research.add_points_raw(45.0)
	var run := ResearchCatalog.card(ne, &"weapon_127")
	ne.research.add_points_raw(100.0)
	var done := ResearchCatalog.card(ne, &"weapon_127")
	var w20b := ResearchCatalog.card(ne, &"weapon_20")
	var state_ok := String(run.state) == "running" and absf(float(run.progress) - 0.5) < 0.01 and String(done.state) == "done" \
		and String(w20b.state) == "open" and " ".join(w20b.better).contains("Schaden je Treffer 30 → 60")
	var ok: bool = folders_ok and gun_ok and convoy_ok and tier_ok and lock20 and ref_ok and cmp_ok and state_ok
	return [ok, "Ordner %s, 12,7: ▲ %s ▼ %s (%s, %d min), Kolonne %s, Tier II %s „%s“, 2 cm %s, Raffinerie %s, Vergleich %s, Zustände %s/%s/%s" % [
		folders_ok, better, worse, g.get("state", "?"), int(g.get("minutes", -9)), convoy_ok, tier_ok, t2.get("lock_reason", ""), lock20,
		ref.get("better", []), cmp_ok, run.state, done.state, w20b.state]]


func _last(kind: StringName) -> Dictionary:
	for i in range(rs.action_log.size() - 1, -1, -1):
		if rs.action_log[i].kind == kind:
			return rs.action_log[i]
	return {}


func _open(place: StringName) -> Workplace:
	var w := Workplace.new()
	w.place_id = place
	w.nation_id = B
	world.add_child(w)
	await _step(2)
	w.open_for(1)
	await _step(3)
	return w


# --- Nachschub: Engpässe, Fahrplan, Kolonne anlegen -----------------------------------------------------------

## Engpass aus dem gemessenen Verbrauch („in ≈ N min leer“) und als Kennzahl; Kolonne in drei Schritten (Vorlage
## Flugbenzin → Ziel Tanklager → Ladung 75 % per ← → Abfahrt) = DISPATCH_CONVOY als Peer des Inhabers, nur Flugbenzin,
## höchstens 75 % des Bedarfs; danach steht die Kolonne im Fahrplan (Start → Ziel, Ladung, Lkw, Ankunft, Risiko).
func test_supply_alerts_timetable_new_convoy() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var ne := eco.nation(B)
	var fs := ne.first_of(&"fuel_store")
	var st := ne.store(fs.id)
	var view := NationView.new(B)
	var hist := StockHistory.new()
	var per := Goods.available(st, Goods.AVGAS) / 24.0
	for k in 10:
		hist.sample(view, 30.0 * k, true)
		Goods.take(st, Goods.AVGAS, per)
	hist.sample(view, 300.0, true)
	var reach := hist.reach_min(&"fuel_store", Goods.AVGAS)
	var al := AkteSupply.alerts(view, hist)
	var alert_ok: bool = reach > 5.0 and reach < 9.0 and not (al.items as Array).is_empty() and String(al.items[0].text).contains("Flugbenzin im Tanklager in ≈") \
		and int(al.items[0].level) == 2
	var kp := BueroKpis.for_place(Workplaces.SUPPLY, {}, view, {history = hist})
	var kpi_ok: bool = kp.size() == 5 and int(kp[0].warn) == 2 and String(kp[0].value).contains("min")
	rs.request_take(1, B, S)
	var w := await _open(Workplaces.SUPPLY)
	var p: WorkplacePanel = w.panel
	p.select_page(2)
	await _step(3)
	var need0 := NationEconomy.capacity_of(st, Goods.AVGAS) - Goods.available(st, Goods.AVGAS)
	var t1 := p.activate_spot("vorlage:benzin")
	await _step(2)
	var t2 := p.activate_spot("ziel:%d" % fs.id)
	await _step(3)
	var sl := p.akte.spot_by_id("ladung")
	if sl != null:
		sl.grab_focus()
	await _key(KEY_LEFT)
	await _step(2)
	var amount_ok: bool = is_equal_approx(float(p.ui.get("amount", 0.0)), 75.0)
	var dispatched := p.activate_spot("abfahrt")
	clock.advance_steps(1)
	var d := _last(RoleCommand.DISPATCH_CONVOY)
	var disp_ok: bool = t1 and t2 and dispatched and bool(d.get("ok", false)) and int(d.get("peer", 0)) == 1
	var moving := cs.convoys(B).filter(func(c): return c.to_store == fs.id and c.state != Convoy.State.IDLE)
	var only_fuel: bool = not moving.is_empty() and moving[0].order.keys() == [Goods.AVGAS] and float(moving[0].order[Goods.AVGAS]) <= need0 * 0.75 + 1.0
	p.select_page(1)
	await _step(3)
	var tt: Dictionary = (p.akte.sheet.sections as Array).filter(func(x): return x.kind == &"timetable")[0]
	var row: Array = (tt.rows as Array).filter(func(r): return String(r.to) == fs.def.display_name)
	var row_ok: bool = not row.is_empty() and String(row[0].cargo).contains("Flugbenzin") and String(row[0].risk) in ["gering", "mittel", "hoch"] \
		and p.akte.spot_by_id("linie:%d" % int(row[0].id)) != null
	w.close()
	w.queue_free()
	get_tree().root.size = old
	var ok: bool = alert_ok and kpi_ok and amount_ok and disp_ok and only_fuel and row_ok
	return [ok, "Reichweite %.1f min, Warnung %s (%s), Kennzahl %s „%s“, Vorlage/Ziel %s/%s, Ladung %s, Abfahrt %s %s, nur Benzin %s (%s), Fahrplan %s %s" % [
		reach, alert_ok, al.items, kpi_ok, kp[0].value if not kp.is_empty() else "?", t1, t2, p.ui.get("amount", -1), dispatched, d, only_fuel,
		moving[0].order if not moving.is_empty() else {}, row_ok, row]]
