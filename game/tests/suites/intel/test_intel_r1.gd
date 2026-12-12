extends TestSuite
## Paket R1 (docs/m4_vertrag.md §3.8): Aufklärung – Entdeckung beim Überflug, Posten -> Plots (20–40 s,
## Anzahl unscharf), Alterung, Startwissen nur grobe Richtung (PO 05.12.), Wald-Halt, Kolonnenspur,
## grobe Feind-Kriegskraft, KI plant nur Bekanntes.

const SUITE := "fast"

var clock: SimClock
var reg: GroundTargetRegistry
var eco: Economy
var svc: IntelService
## Beobachter für IntelService.observer_provider (Tests setzen sie direkt).
var obs: Array = []


func _setup(sites := true) -> void:
	obs = []
	clock = SimClock.new()
	clock.name = "SimClock"
	world.add_child(clock)
	reg = GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	world.add_child(reg)
	eco = Economy.new()
	eco.name = "Economy"
	world.add_child(eco)
	if sites:
		eco.setup(null, null)
	svc = IntelService.new()
	svc.name = "Intel"
	world.add_child(svc)
	svc.observer_provider = func() -> Array: return obs
	svc.setup(eco, clock)


func _plane(id: int, nation: int, pos: Vector3, vel := Vector3(0, 0, -80), recon := false) -> Dictionary:
	return {id = id, nation = nation, pos = pos, vel = vel, agl = pos.y, recon = recon}


func _post(nation: int, pos: Vector3, k := 1) -> void:
	eco.sites.append({id = StringName("%d_post_%d" % [nation, k]), type = &"post_slot", nation = nation, pos = pos,
		yaw = 0.0, radius = 10.0, road_node = -1, group = &"front", known_at_start = []})


func test_flyover_discovers_only_in_range() -> Array:
	_setup()
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	var p := ref.position
	obs = [_plane(1, Nations.BLUE, p + Vector3(0, 2000, 3500))]     # zu hoch
	clock.advance_steps(3)
	var a := svc.intel(Nations.BLUE).knows(ref.id)
	obs = [_plane(1, Nations.BLUE, p + Vector3(0, 1200, 5000))]     # 5 km: zu weit (große Anlage sieht man weiter)
	clock.advance_steps(3)
	var b := svc.intel(Nations.BLUE).knows(ref.id)
	obs = [_plane(1, Nations.BLUE, p + Vector3(0, 1200, 2500))]
	clock.advance_steps(1)
	var r := svc.intel(Nations.BLUE).record(ref.id)
	var red_knows := svc.intel(Nations.RED).known_ids().size()
	var ok: bool = not a and not b and r != null and r.state == Structure.State.INTACT and r.type == &"refinery" \
		and r.source == IntelService.Source.PILOT_SIGHT and r.stock == IntelRecord.Stock.UNKNOWN and red_knows == 0
	return [ok, "2.000 m hoch %s, 5 km %s, 2,5 km entdeckt %s (Quelle %d), Rot kennt %d" % [a, b, r != null,
		r.source if r != null else -1, red_knows]]


func test_intel_ages() -> Array:
	_setup()
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	obs = [_plane(1, Nations.BLUE, ref.position + Vector3(0, 800, 1000))]
	clock.advance_steps(1)
	obs = []
	clock.advance_steps(600)
	var i := svc.intel(Nations.BLUE)
	var r := i.record(ref.id)
	var age := r.state_age_s(SimClock.now_s())
	# Wahrheit ändert sich – das Intel weiß es nicht (veraltet), bis wieder jemand hinsieht
	ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, ref.hp_max() * 0.5))
	var stale := r.state == Structure.State.INTACT
	obs = [_plane(1, Nations.BLUE, ref.position + Vector3(0, 800, 1000))]
	clock.advance_steps(1)
	var fresh := r.state == Structure.State.DAMAGED and r.state_age_s(SimClock.now_s()) < 1.5
	obs = []
	clock.advance_steps(3600)
	var still := i.knows(ref.id)
	var ok: bool = is_equal_approx(age, 600.0) and stale and fresh and still
	return [ok, "Alter nach 10 min %.0f s, veraltet %s, aufgefrischt %s, nach 1 h noch bekannt %s" % [age, stale, fresh, still]]


func test_post_reports_20_40s() -> Array:
	_setup()
	_post(Nations.BLUE, Vector3(0, 50, 0))
	var delays := []
	var far_plots := 0
	for k in 4:
		var t0 := SimClock.now_s()
		var got := -1.0
		var ev := []
		var cb := func(n, id): ev.append([n, id])
		EconomyEvents.bus().plot_report.connect(cb)
		obs = [_plane(100 + k, Nations.RED, Vector3(7000, 1500, 0))]
		for s in 60:
			clock.advance_steps(1)
			if not ev.is_empty() and got < 0.0:
				got = SimClock.now_s() - t0
		EconomyEvents.bus().plot_report.disconnect(cb)
		delays.append(got)
		obs = []
		clock.advance_steps(400)    # Plots verfallen
	obs = [_plane(200, Nations.RED, Vector3(9000, 1500, 0))]
	clock.advance_steps(60)
	far_plots = svc.intel(Nations.BLUE).plots.size()
	var ok := far_plots == 0
	for d in delays:
		ok = ok and d >= 20.0 and d <= 45.0     # Erfassung im 5-s-Raster + 20–40 s Meldeweg
	return [ok, "Meldung nach %s s, 9 km entfernt: %d Plots" % [delays, far_plots]]


func test_plot_fuzzy_count() -> Array:
	_setup()
	_post(Nations.BLUE, Vector3(0, 50, 0))
	var inside := 0
	var exact := 0
	var runs := 0
	for n in [1, 2, 3, 4, 6]:
		for rep in 3:
			obs = []
			for k in n:
				obs.append(_plane(10 + k, Nations.RED, Vector3(5000 + k * 150, 2200, rep * 100.0), Vector3(80, 0, 0)))
			clock.advance_steps(50)
			var ps := svc.intel(Nations.BLUE).plots
			var p: Plot = ps[ps.size() - 1] if not ps.is_empty() else null
			runs += 1
			if p != null and p.count_min <= n and p.count_max >= n:
				inside += 1
			if p != null and p.count_min == n and p.count_max == n:
				exact += 1
			obs = []
			clock.advance_steps(300)
	# Band und Kurs
	obs = [_plane(50, Nations.RED, Vector3(4000, 500, 0), Vector3(0, 0, 90))]
	clock.advance_steps(50)
	var p2: Plot = svc.intel(Nations.BLUE).plots.back()
	var ok: bool = inside == runs and exact == 0 and p2.alt_band == Plot.AltBand.LOW \
		and absf(p2.heading_deg - 180.0) < 1.0 and p2.source == IntelService.Source.POST and p2.owner_nation == Nations.RED
	return [ok, "%d/%d Spannen enthalten die wahre Zahl, %d exakt (soll 0), Band %d, Kurs %.0f°, „%s“" % [inside, runs,
		exact, p2.alt_band, p2.heading_deg, p2.count_text()]]


func test_circling_rally_seen() -> Array:
	_setup()
	_post(Nations.BLUE, Vector3(0, 50, 0))
	var c := Vector3(6000, 1500, 0)
	for s in 80:
		var a := s * 0.1
		var pos := c + Vector3(cos(a), 0, sin(a)) * 800.0
		var vel := Vector3(-sin(a), 0, cos(a)) * 80.0
		obs = [_plane(7, Nations.RED, pos, vel), _plane(8, Nations.RED, pos + Vector3(150, 0, 0), vel)]
		clock.advance_steps(1)
	var ps := svc.intel(Nations.BLUE).plots
	var circ := not ps.is_empty() and (ps.back() as Plot).circling
	# geradeaus: kein Kreisen
	obs = []
	clock.advance_steps(400)
	for s in 80:
		obs = [_plane(9, Nations.RED, Vector3(7000 - s * 80, 1500, 3000), Vector3(-80, 0, 0))]
		clock.advance_steps(1)
	var straight := svc.intel(Nations.BLUE).plots
	var st := not straight.is_empty() and not (straight.back() as Plot).circling
	return [circ and st, "kreisender Verband erkannt %s, geradeaus nicht %s" % [circ, st]]


func test_pilot_sees_enemy_aircraft_plot() -> Array:
	_setup()
	obs = [_plane(1, Nations.BLUE, Vector3(0, 1500, 0)), _plane(2, Nations.RED, Vector3(4000, 1600, 0)),
		_plane(3, Nations.RED, Vector3(4300, 1600, 100))]
	clock.advance_steps(1)
	var ps := svc.intel(Nations.BLUE).plots
	var red_ps := svc.intel(Nations.RED).plots
	var ok: bool = ps.size() == 1 and ps[0].count_min == 2 and ps[0].count_max == 2 \
		and ps[0].source == IntelService.Source.PILOT_SIGHT and red_ps.size() == 1 and red_ps[0].count_max == 1
	return [ok, "Blau sieht %d Plot(s) (%s), Rot %d" % [ps.size(), ps[0].count_text() if not ps.is_empty() else "-", red_ps.size()]]


func test_forest_halt_hides() -> Array:
	_setup(false)
	var tid := EntityIds.next()
	reg.register_box(tid, DamageEvent.TargetKind.TRUCK, Nations.RED, StructureDef.Armor.SOFT, Vector3.ZERO, 0.0,
		Vector3(1.2, 1.4, 3.6), func(_ev): pass, null)
	reg.get_target(tid).visibility = Convoy.FOREST_VISIBILITY
	var a := svc.observe(Nations.BLUE, Vector3(1500, 600, 0), 600.0)
	var b := svc.observe(Nations.BLUE, Vector3(850, 600, 0), 600.0)
	reg.get_target(tid).visibility = 1.0
	var tid2 := EntityIds.next()
	reg.register_box(tid2, DamageEvent.TargetKind.TRUCK, Nations.RED, StructureDef.Armor.SOFT, Vector3(0, 0, 5000), 0.0,
		Vector3(1.2, 1.4, 3.6), func(_ev): pass, null)
	var c := svc.observe(Nations.BLUE, Vector3(2500, 600, 5000), 600.0)
	var ok: bool = a.is_empty() and b == PackedInt64Array([tid]) and c == PackedInt64Array([tid2]) \
		and svc.intel(Nations.BLUE).record(tid).type == &"truck"
	return [ok, "Wald-Halt: 1,5 km unsichtbar %s, 850 m gesehen %s; im Freien 2,5 km gesehen %s" % [a.is_empty(), b, c]]


func test_truck_records_expire() -> Array:
	_setup(false)
	var tid := EntityIds.next()
	reg.register_box(tid, DamageEvent.TargetKind.TRUCK, Nations.RED, StructureDef.Armor.SOFT, Vector3.ZERO, 0.0,
		Vector3(1.2, 1.4, 3.6), func(_ev): pass, null)
	svc.observe(Nations.BLUE, Vector3(500, 500, 0), 500.0)
	clock.advance_steps(600)
	var mid := svc.intel(Nations.BLUE).knows(tid)
	clock.advance_steps(400)
	var late := svc.intel(Nations.BLUE).knows(tid)
	return [mid and not late, "Lkw nach 10 min bekannt %s, nach 16 min vergessen %s" % [mid, not late]]


func test_recon_flight_reports_stock() -> Array:
	_setup()
	var fs := eco.nation(Nations.RED).first_of(&"fuel_store")
	obs = [_plane(1, Nations.BLUE, fs.position + Vector3(0, 1400, 2000))]
	clock.advance_steps(1)
	var pilot := svc.intel(Nations.BLUE).record(fs.id).stock
	obs = [_plane(1, Nations.BLUE, fs.position + Vector3(0, 1400, 2000), Vector3(0, 0, -80), true)]
	clock.advance_steps(1)
	var r := svc.intel(Nations.BLUE).record(fs.id)
	var ok: bool = pilot == IntelRecord.Stock.UNKNOWN and r.stock >= IntelRecord.Stock.LOW \
		and r.source == IntelService.Source.RECON_FLIGHT and is_equal_approx(r.quality, 1.0)
	return [ok, "Pilot 1.400 m: Füllstand %d (unbekannt), Aufklärer: %d, Quelle %d" % [pilot, r.stock, r.source]]


func test_start_hint_rough_direction() -> Array:
	_setup()
	svc.seed_start(null)
	var ok := true
	var info := []
	for n in [Nations.BLUE, Nations.RED]:
		var hs := svc.hints(n)
		var enemy := Nations.RED if n == Nations.BLUE else Nations.BLUE
		ok = ok and hs.size() == 1 and int(hs[0].target_nation) == enemy and svc.intel(n).known_ids().is_empty()
		if hs.is_empty():
			continue
		var c: Vector3 = hs[0].center
		var r := float(hs[0].radius)
		var cen := Vector3.ZERO
		var all_in := true
		var sites := eco.sites.filter(func(s): return int(s.nation) == enemy)
		for s in sites:
			cen += s.pos
			all_in = all_in and Vector2(s.pos.x - c.x, s.pos.z - c.z).length() <= r
		cen /= sites.size()
		var off := Vector2(cen.x - c.x, cen.z - c.z).length()
		ok = ok and all_in and off > 0.1 * r
		info.append("%s: Radius %.0f km, Mitte %.1f km daneben, alle drin %s" % [Nations.display_name(n), r / 1000.0, off / 1000.0, all_in])
	return [ok, "; ".join(info)]


func test_start_known_at_start_only_location() -> Array:
	_setup(false)
	var sites := Economy.test_sites()
	for s in sites:
		if s.id == &"red_hangar":
			s.known_at_start = [Nations.BLUE]
	var td := TerrainData.new()
	td.sites.assign(sites)
	eco.setup(td, null)
	svc.seed_start(td)
	var h := eco.structure_at(&"red_hangar")
	var r := svc.intel(Nations.BLUE).record(h.id)
	var ok: bool = r != null and r.state == -1 and r.source == IntelService.Source.START \
		and svc.intel(Nations.BLUE).known_ids().size() == 1 and svc.intel(Nations.RED).known_ids().is_empty()
	return [ok, "Blau kennt %d Standort(e) (Zustand %d), Rot %d" % [svc.intel(Nations.BLUE).known_ids().size(),
		r.state if r != null else -9, svc.intel(Nations.RED).known_ids().size()]]


func test_hit_refreshes_attacker_intel() -> Array:
	_setup()
	var dep := eco.nation(Nations.RED).first_of(&"depot")
	var ev := DamageEvent.make(dep.id, DamageEvent.Kind.BLAST, dep.hp_max() * 0.4)
	ev.attacker_nation = Nations.BLUE
	reg.apply_damage(ev)
	var r := svc.intel(Nations.BLUE).record(dep.id)
	var ok: bool = r != null and r.state == Structure.State.DAMAGED and r.type == &"depot"
	return [ok, "Angreifer kennt das getroffene Ziel: %s (Zustand %d)" % [r != null, r.state if r != null else -9]]


func test_convoy_trace_reveals_store() -> Array:
	_setup(false)
	var suite := load("res://tests/suites/economy/test_convoys.gd")
	var B := Nations.BLUE
	var dep := eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	var fuel := eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
	eco.add_structure(Economy.load_def(&"creek_bridge"), B, &"t_bridge", Vector3(2015, 0, 0))
	var cs := ConvoyService.new()
	cs.name = "Convoys"
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_dict(suite.graph()), clock)
	var id := cs.dispatch(B, dep.id, fuel.id, {Goods.AVGAS: 1200.0})
	clock.advance_steps(240)
	var c := cs.get_convoy(id)
	var tp: Vector3 = reg.get_target(c.trucks[0].id).position
	obs = [_plane(5, Nations.RED, tp + Vector3(0, 900, 800))]
	clock.advance_steps(1)
	var i := svc.intel(Nations.RED)
	var ok: bool = c.state == Convoy.State.DRIVING and i.knows(c.trucks[0].id) and i.knows(fuel.id) \
		and i.record(fuel.id).source == IntelService.Source.CONVOY_TRACE and i.record(fuel.id).state == -1
	return [ok, "Kolonne %d gesehen -> Ziellager bekannt %s (Quelle %d)" % [id, i.knows(fuel.id),
		i.record(fuel.id).source if i.knows(fuel.id) else -1]]


func test_enemy_war_power_estimate() -> Array:
	_setup()
	var view := NationView.new(Nations.BLUE)
	var e0 := Knowledge.enemy_estimate(view, Nations.RED, 0.0)
	for s in eco.nation(Nations.RED).structures:
		if s.def.war_power_weight > 0.0:
			svc.observe(Nations.BLUE, s.position + Vector3(0, 500, 0), 500.0)
	var e1 := Knowledge.enemy_estimate(view, Nations.RED, SimClock.now_s())
	for id in [&"refinery", &"depot", &"ammo_factory", &"aircraft_factory", &"oil_field"]:
		var s := eco.nation(Nations.RED).first_of(id)
		s.take_damage(DamageEvent.make(s.id, DamageEvent.Kind.BLAST, s.hp_max() * 2.0))
		svc.observe(Nations.BLUE, s.position + Vector3(0, 500, 0), 500.0)
	var e2 := Knowledge.enemy_estimate(view, Nations.RED, SimClock.now_s())
	var ok: bool = e0.label == &"unknown" and e1.label == &"strong" and e1.known >= 8 and e2.label == &"weak" \
		and e2.text == "schwach"
	return [ok, "ohne Wissen %s, alles intakt %s (%d bekannt), nach Zerstörung %s (%.0f %%)" % [e0.text, e1.text,
		e1.known, e2.text, e2.frac * 100.0]]


func test_search_points_shrink_with_coverage() -> Array:
	_setup()
	svc.seed_start(null)
	var view := NationView.new(Nations.BLUE)
	var h: Dictionary = svc.hints(Nations.BLUE)[0]
	var n0 := svc.unexplored_points(Nations.BLUE, h, Vector3.ZERO, 0.0, INF, 1000).size()
	var p := Knowledge.next_search_point(view, Vector3.ZERO, 0.0)
	obs = [_plane(1, Nations.BLUE, p + Vector3(0, 1000, 0))]
	clock.advance_steps(1)
	var n1 := svc.unexplored_points(Nations.BLUE, h, Vector3.ZERO, SimClock.now_s(), INF, 1000).size()
	var p2 := Knowledge.next_search_point(view, Vector3.ZERO, SimClock.now_s())
	var ok: bool = n0 > 5 and n1 < n0 and p2 != p and p != Vector3.INF \
		and svc.cover_age(Nations.BLUE, p, SimClock.now_s()) < 2.0
	return [ok, "offene Suchpunkte %d -> %d nach einem Überflug" % [n0, n1]]


func test_client_rejected() -> Array:
	_setup()
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	Authority.simulate_client = true
	var a := svc.observe(Nations.BLUE, ref.position + Vector3(0, 500, 0), 500.0)
	obs = [_plane(1, Nations.BLUE, ref.position + Vector3(0, 500, 0))]
	svc.tick(5)
	svc.seed_start(null)
	Authority.simulate_client = false
	var ok: bool = a.is_empty() and svc.intel(Nations.BLUE).known_ids().is_empty() and svc.hints(Nations.BLUE).is_empty()
	return [ok, "Client: nichts gemeldet %s" % ok]


func test_ai_targets_only_known() -> Array:
	_setup()
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	var sp := SquadronPlanner.new().setup(Nations.BLUE)
	var s := Sortie.new()
	s.kind = Sortie.Kind.STRIKE
	s.target_id = ref.id
	var before := sp.add(s)
	svc.observe(Nations.BLUE, ref.position + Vector3(0, 800, 0), 800.0)
	var s2 := Sortie.new()
	s2.kind = Sortie.Kind.STRIKE
	s2.target_id = ref.id
	var after := sp.add(s2)
	return [before == 0 and after > 0, "unbekannt abgelehnt (%d), nach Entdeckung angenommen (%d)" % [before, after]]
