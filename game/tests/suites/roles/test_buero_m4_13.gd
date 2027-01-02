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
	w.open_object()          # M4.13 Büro 3D: vom Tisch (Ebene 1) die Mappe aufschlagen (Ebene 2)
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


# --- Schema: Aufteilung, Bedienketten, Vergleich --------------------------------------------------------------

## Kopfleiste, Reiter, Akte, Detail, Mappe und Tastenleiste überlappen nicht und liegen im Bild – bei 720p, 768p,
## 1080p und 1440p (Entwurfsmaße nach ui_scale); im offenen Pult liegen alle Stellen der Akte innerhalb der Akte.
func test_layout_no_overlap() -> Array:
	var bad := []
	for sz: Vector2 in [Vector2(1280, 720), Vector2(1366, 768), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(1280, 1024)]:
		var sc := maxf(1.0, sz.y / WorkplacePanel.DESIGN_H)
		var w := sz.x / sc
		var h := sz.y / sc
		var L := WorkplacePanel.layout(w, h)
		var keys := L.keys()
		for i in keys.size():
			var a: Rect2 = L[keys[i]]
			if a.position.x < 0 or a.position.y < 0 or a.end.x > w + 0.5 or a.end.y > h + 0.5 or a.size.x < 100 or a.size.y < 30:
				bad.append("%s %s außerhalb/zu klein bei %s" % [keys[i], a, sz])
			for j in range(i + 1, keys.size()):
				var b: Rect2 = L[keys[j]]
				if a.intersects(b):
					bad.append("%s ∩ %s bei %s" % [keys[i], keys[j], sz])
	# Stellen im offenen Pult (1280×720) liegen in der Akte
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var outside := []
	for place in Workplaces.DESKS:
		var role: int = Workplaces.ROLE_OF[place]
		if role != RoleService.Role.PILOT:
			rs.request_take(1, B, role)
		var w2 := await _open(place)
		var p: WorkplacePanel = w2.panel
		var pages := maxi((p.akte.sheet.get("pages", []) as Array).size(), 1)
		for pg in pages:
			p.select_page(pg)
			await _step(3)
			var ar := Rect2(Vector2.ZERO, p.akte.size).grow(4.0)
			for s in p.akte.spots:
				if not ar.encloses(s.rect as Rect2):
					outside.append("%s/%d %s" % [place, pg, s.id])
		w2.close()
		w2.queue_free()
		if role != RoleService.Role.PILOT:
			rs.release(1, B, role)
		await _step(1)
	get_tree().root.size = old
	var ok: bool = bad.is_empty() and outside.is_empty()
	return [ok, "Überlappungen %s, Stellen außerhalb %s" % [bad, outside.slice(0, 6)]]


## Controller kommt an jedem Pult auf jedem Blatt an jede Stelle und jeden Vordruck (Kreuz ↓ rundum), die Reiter
## wechseln mit RB, die Erklärzeile ist nie leer, und B schließt das Pult wieder.
func test_controller_reaches_everything_and_out() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var lines := []
	var ok := true
	for place in Workplaces.DESKS:
		var role: int = Workplaces.ROLE_OF[place]
		if role != RoleService.Role.PILOT:
			rs.request_take(1, B, role)
		var w := await _open(place)
		var p: WorkplacePanel = w.panel
		var pages := maxi((p.akte.sheet.get("pages", []) as Array).size(), 1)
		var place_ok := true
		var visited_total := 0
		for pg in pages:
			await _step(2)
			var ids := p.buttons().map(func(b): return b.get_instance_id())
			var seen := {}
			var empty_hint := 0
			for k in ids.size() + 1:
				await _pad(JOY_BUTTON_DPAD_DOWN)
				var fo := p.get_viewport().gui_get_focus_owner()      # M4.13 Büro 3D: Fokus im Papier-SubViewport
				if fo != null:
					seen[fo.get_instance_id()] = true
				if p.keybar.hint == "":
					empty_hint += 1
			var reach_all := ids.all(func(i): return seen.has(i) or not is_instance_valid(instance_from_id(i)))
			visited_total += seen.size()
			place_ok = place_ok and reach_all and empty_hint == 0 and p.akte.page == pg
			if pages > 1:
				await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		var back_to_first := p.akte.page == 0
		await _pad(JOY_BUTTON_B)            # M4.13 Büro 3D: B klappt die Mappe zu (Ebene 1) …
		await _step(1)
		var on_desk := w.desk_level() == 1 or w.desk_view == null
		await _pad(JOY_BUTTON_B)            # … und B auf dem Tisch steht auf
		await _step(1)
		var closed := not w.is_open() and on_desk
		place_ok = place_ok and back_to_first and closed
		ok = ok and place_ok
		lines.append("%s: %d Blätter, %d Felder besucht, rundum %s, zu %s" % [place, pages, visited_total, back_to_first, closed])
		w.queue_free()
		if role != RoleService.Role.PILOT:
			rs.release(1, B, role)
		await _step(1)
	get_tree().root.size = old
	return [ok, "; ".join(lines)]


## Forschung am Pult: Ordner per Enter öffnen, Karte markieren zeigt Detail (besser/schlechter), V heftet an, die zweite
## Karte zeigt den Vergleich, X löst; Enter auf einer verfügbaren Karte stellt die Forschung zur Abstimmung (Council).
func test_research_desk_compare_and_propose() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	rs.request_take(1, B, W)
	var w := await _open(Workplaces.WORKSHOP)
	var p: WorkplacePanel = w.panel
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _step(2)
	var on_research := p.akte.page == 1 and p.tabs.current == 1
	var opened := p.activate_spot("ordner:bewaffnung")
	await _step(3)
	var a := p.akte.spot_by_id("entwurf:weapon_127")
	if a != null:
		a.grab_focus()
	await _step(2)
	var det: Dictionary = p.detail.detail
	var det_ok: bool = StringName(det.get("kind", &"")) == &"research" and String(det.card.id) == "weapon_127" and not (det.card.worse as Array).is_empty()
	await _key(KEY_V)
	var pinned := String(p.ui.get("compare", "")) == "weapon_127"
	await _step(2)
	var b := p.akte.spot_by_id("entwurf:weapon_20")
	if b != null:
		b.grab_focus()
	await _step(2)
	var cmp: Dictionary = p.detail.detail.get("compare", {})
	var cmp_ok := String(cmp.get("id", "")) == "weapon_127" and p.keybar.compare
	await _pad(JOY_BUTTON_X)
	var switched := String(p.ui.get("compare", "")) == "weapon_20"
	await _pad(JOY_BUTTON_X)
	var cleared := String(p.ui.get("compare", "")) == ""
	p.activate_spot("ordner:zelle_motor")
	await _step(3)
	var h0 := council.history.size()
	var prop := p.activate_spot("entwurf:high_octane")
	clock.advance_steps(2)
	var decided: bool = council.history.size() == h0 + 1 and (council.history[-1] as Council.Session).topic == Council.Topic.RESEARCH
	w.close()
	w.queue_free()
	get_tree().root.size = old
	var ok: bool = on_research and opened and det_ok and pinned and cmp_ok and switched and cleared and prop and decided
	return [ok, "Blatt %s, Ordner %s, Detail %s, angeheftet %s, Vergleich %s, X wechselt %s / löst %s, Vorschlag %s → entschieden %s" % [
		on_research, opened, det_ok, pinned, cmp_ok, switched, cleared, prop, decided]]


## Kopfleiste: je Pult 3–5 Kennzahlen, Trendpfeil folgt dem Verlauf (Flugbenzin fällt → ▼), Forschungstafel und
## Lagetisch zeigen die Ordner bzw. besser/schlechter; nur Anzeige (kein Befehl, kein Zustand im Server).
func test_kpis_trend_board_and_table() -> Array:
	_setup()
	var view := NationView.new(B)
	var counts := []
	for place in Workplaces.DESKS:
		var sheet := OperationsFile.data(place, view, 0.0, {holder = false})
		counts.append(BueroKpis.for_place(place, sheet, view, {}).size())
	var counts_ok := counts.all(func(n): return n >= 3 and n <= 5)
	var tr := BueroKpis.Trend.new()
	var ne := eco.nation(B)
	var fs := ne.first_of(&"fuel_store")
	var k0 := BueroKpis.for_place(Workplaces.SUPPLY, {}, view, {})
	tr.sample(k0, 0.0)
	Goods.take(ne.store(fs.id), Goods.AVGAS, Goods.available(ne.store(fs.id), Goods.AVGAS) * 0.5)
	var k1 := BueroKpis.for_place(Workplaces.SUPPLY, {}, view, {})
	var trend := tr.of(String(k1[0].key), float(k1[0].num))
	var log0 := rs.action_log.size()
	var rl := ResearchBoard.lines(B)
	var board_ok := Array(rl).any(func(t): return String(t).contains("(Bewaffnung)"))
	rs.request_take(1, B, RoleService.Role.COMMAND)
	var m := StrategyMap.new()
	m.lagetisch = true
	m.setup(view, MapAccess.Access.PLAN, 1)
	m.tab = RoleService.Role.COMMAND
	var acts := RoleTabs.actions(m).filter(func(a): return String(a.label).begins_with("Forschung: Überschweres MG"))
	m.free()
	var table_ok: bool = not acts.is_empty() and String(acts[0].label).contains("besser: Schaden je Treffer +200 %") \
		and String(acts[0].label).contains("schlechter:") and String(acts[0].get("hint", "")).contains("Kadenz")
	var ok: bool = counts_ok and trend == -1 and board_ok and table_ok and rs.action_log.size() == log0
	return [ok, "Kennzahlen je Pult %s, Trend Flugbenzin %d, Tafel %s (%s), Lagetisch %s" % [counts, trend, board_ok, rl[0] if not rl.is_empty() else "", acts.map(func(a): return a.label)]]


# --- v2: Lageplan, Laufzettel-Blatt, Betriebe -------------------------------------------------------------------

## Lageplan der Flugleitung: Baukarte in der Hand → freie Plätze sind Ziele (auch auf der Kartenfläche), Ablegen = Neubau
## (QUEUE_BUILD als Peer 1); +/⇧→ zoomen/verschieben nur die Oberfläche; Umschalter auf das Industriegebiet zeigt das
## Depot; Bauliste mit „streichen“ je Zeile; keine Bauliste-Knöpfe mehr in der Mappe.
func test_field_map_build_zoom_switch() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	eco.add_structure(Economy.load_def(&"hangar"), B, &"t_hangar", Vector3(4000, 0, 300))
	eco.sites.append({id = &"t_slot_7", type = &"build_slot", nation = B, pos = Vector3(3900, 0, -40), yaw = 0.0})
	rs.request_take(1, B, RoleService.Role.FIELD)
	var w := await _open(Workplaces.FIELD)
	var p: WorkplacePanel = w.panel
	await _step(3)
	var map_ok: bool = p.has_map() and p.akte._map_view != null and p.akte._map_view.visible and p.akte._map_view.size.x > 300.0
	var picked := p.activate_spot("baukarte:decoy")
	await _step(2)
	var glow: bool = not p.akte._map_view.carry.is_empty()
	var put := p.activate_spot("platz:t_slot_7")
	clock.advance_steps(1)
	var q: Array = bs.queue_of(B)
	var built: bool = picked and put and q.any(func(o): return o.site_id == &"t_slot_7" and o.def_id == &"decoy")
	var log0 := rs.action_log.size()
	await _key(KEY_PLUS)
	await _key(KEY_RIGHT, true)
	var zoomed: bool = float(p.ui.get("zoom", 1.0)) > 1.0 and float(p.ui.get("pan_x", 0.0)) != 0.0 and rs.action_log.size() == log0
	var sw := p.activate_spot("karte:industrie")
	await _step(3)
	var plan: Dictionary = (p.akte.sheet.sections as Array).filter(func(s): return s.kind == &"plan")[0]
	var ind_ok: bool = sw and String(plan.map) == "industrie" and (plan.items as Array).any(func(it): return String(it.def) == "depot") \
		and float(p.ui.get("zoom", 0.0)) == 1.0
	p.select_page(2)
	await _step(3)
	var bl: Dictionary = (p.akte.sheet.sections as Array).filter(func(s): return s.kind == &"buildlist")[0]
	var oid := int(bl.orders[0].id) if not (bl.orders as Array).is_empty() else 0
	var cancel := p.activate_spot("bau_weg:%d" % oid)
	clock.advance_steps(1)
	var gone: bool = cancel and not bs.queue_of(B).any(func(o): return o.id == oid)
	var mappe_clean: bool = not p.buttons().any(func(b): return b.text.begins_with("Bauliste:"))
	w.close()
	w.queue_free()
	get_tree().root.size = old
	var ok: bool = map_ok and glow and built and zoomed and ind_ok and gone and mappe_clean
	return [ok, "Karte %s, Baukarte %s/Leuchten %s → Neubau %s, Zoom/Verschieben %s (%s), Industrie %s, Streichen %s, Mappe ohne Bauliste %s" % [
		map_ok, picked, glow, built, zoomed, p.ui, ind_ok, gone, mappe_clean]]


## Laufzettel als eigenes Blatt (Reiter „Laufzettel“): Vordruck per Enter schickt den Zettel; die Mappe hat keine
## Laufzettel-Vordrucke mehr. Schreibstube: Sonderschicht als Stempel je Werk auf dem Blatt „Betriebe“, nicht in der Mappe.
func test_mail_page_and_factories() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	rs.request_take(1, B, W)
	var w := await _open(Workplaces.WORKSHOP)
	var p: WorkplacePanel = w.panel
	var pages: Array = p.akte.sheet.pages
	var tab_ok := String(pages[pages.size() - 1]).begins_with("Laufzettel")
	p.select_page(pages.size() - 1)
	await _step(3)
	var req0 := bus.open_for(B, RoleService.Role.SUPPLY).size()
	var sent := p.activate_spot("zettel:0")
	clock.advance_steps(1)
	var arrived: bool = sent and bus.open_for(B, RoleService.Role.SUPPLY).size() == req0 + 1
	var no_slips: bool = not p.buttons().any(func(b): return b.text.begins_with("Laufzettel an"))
	w.close()
	w.queue_free()
	rs.release(1, B, W)
	rs.request_take(1, B, S)
	var w2 := await _open(Workplaces.SUPPLY)
	var p2: WorkplacePanel = w2.panel
	p2.select_page(3)
	await _step(3)
	var fs: Dictionary = (p2.akte.sheet.sections as Array).filter(func(s): return s.kind == &"factories")[0]
	var ref_row: Array = (fs.rows as Array).filter(func(r): return String(r.name) == "Raffinerie")
	var shift := not ref_row.is_empty() and p2.activate_spot("schicht:%d" % int(ref_row[0].id))
	clock.advance_steps(1)
	var logged := false
	for e in rs.action_log:
		logged = logged or (e.kind == RoleCommand.EXTRA_SHIFT and int(e.peer) == 1 and bool(e.ok))
	var no_shift_buttons: bool = not p2.buttons().any(func(b): return b.text.contains("Sonderschicht"))
	w2.close()
	w2.queue_free()
	get_tree().root.size = old
	var ok: bool = tab_ok and arrived and no_slips and shift and logged and no_shift_buttons
	return [ok, "Reiter %s (%s), Zettel %s → angekommen %s, Mappe ohne Vordrucke %s, Sonderschicht %s geloggt %s, Mappe ohne Schicht %s" % [
		tab_ok, pages, sent, arrived, no_slips, shift, logged, no_shift_buttons]]
