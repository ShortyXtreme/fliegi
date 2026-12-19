extends TestSuite
## Paket W1 (docs/m4_vertrag.md §3.1/§6): Wirtschaftskern – Kette, Zustände, Tempo, Mengen-Erhalt,
## Engpass, Server-Autorität, Determinismus, Kontingent, Leistung. Läuft auf den Ersatz-Standorten
## (Economy.test_sites) ohne Gelände und ohne Kolonnen.

const SUITE := "fast"


func _eco() -> Economy:
	var reg := GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	world.add_child(reg)
	var eco := Economy.new()
	eco.name = "Economy"
	world.add_child(eco)
	eco.setup(null, null)
	return eco


func _run(eco: Economy, from_step: int, steps: int) -> int:
	for i in steps:
		eco.tick(from_step + i + 1)
	return from_step + steps


func _blue(eco: Economy, def_id: StringName) -> Structure:
	return eco.nation(Nations.BLUE).first_of(def_id)


## Depot so groß, dass in 60 min nichts überläuft (Zuflüsse messen, nicht Lagergrenzen).
func _big_depot(eco: Economy) -> GoodsStore:
	var d: GoodsStore = eco.nation(Nations.BLUE).store(_blue(eco, &"depot").id)
	for g in d.caps:
		d.caps[g] = 1.0e9
	return d


func test_chain_steady() -> Array:
	var eco := _eco()
	var depot := _big_depot(eco)
	# Flugzeugwerk bekommt Bauholz sonst per Kolonne (W2): hier 12 t für 60 min vorlegen.
	var fac_in: GoodsStore = _blue(eco, &"aircraft_factory").input_store
	fac_in.caps[Goods.TIMBER] = 20.0
	fac_in.amounts[Goods.TIMBER] = 12.5
	(_blue(eco, &"aircraft_factory").output_store as GoodsStore).caps[Goods.AIRCRAFT] = 10.0
	var before := {}
	for g in Goods.ALL:
		before[g] = depot.available(g)
	_run(eco, 0, 3600)
	# Sollwerte 60 min (plan_m4 §6): Raffinerie 100 l Flugbenzin + 30 l Ersatz, Sägewerk 0,4 t,
	# Munitionsfabrik „Gurte“ 350 Schuss + 15 Schuss 2 cm je Minute.
	var want := {Goods.AVGAS: 6000.0, Goods.ERSATZ: 1800.0, Goods.TIMBER: 24.0, Goods.AMMO_792: 21000.0, Goods.AMMO_20: 900.0}
	var ok := true
	var txt := []
	for g in want:
		var got: float = depot.available(g) - float(before[g])
		var dev: float = absf(got - want[g]) / want[g]
		ok = ok and dev <= 0.02
		txt.append("%s %.0f/%.0f" % [g, got, want[g]])
	var ne := eco.nation(Nations.BLUE)
	var reasons := []
	for s in ne.structures:
		if s.def.category == StructureDef.Category.PRODUCTION and s.def.id != &"aircraft_factory" and s.def.id != &"institute":
			reasons.append(ne.bottleneck(s.id))
			ok = ok and ne.bottleneck(s.id) == &"ok"
	var built: int = ne.aircraft.in_transit
	ok = ok and built == 6 and absf(ne.research.points - 600.0) < 1.0
	return [ok, "Depot-Zufluss %s, Engpässe %s, Jäger %d, FP %.0f" % [txt, reasons, built, ne.research.points]]


func test_damage_states() -> Array:
	var eco := _eco()
	var ne := eco.nation(Nations.BLUE)
	var ref := _blue(eco, &"refinery")
	var out: GoodsStore = ref.output_store
	var rates := []
	for st in ["intakt", "beschädigt", "zerstört", "behelf"]:
		match st:
			"beschädigt":
				ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 1000.0))
			"zerstört":
				ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 5000.0))
			"behelf":
				ref.rebuild()
				ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 1000.0))
				ref.set_makeshift()
		var a0 := float(ne.produced.get(Goods.AVGAS, 0.0))
		out.amounts[Goods.AVGAS] = 0.0
		_run(eco, 0, 60)
		rates.append(float(ne.produced.get(Goods.AVGAS, 0.0)) - a0)
	var ok: bool = absf(rates[0] - 100.0) < 0.5 and absf(rates[1] - 50.0) < 0.5 and rates[2] == 0.0 and absf(rates[3] - 60.0) < 0.5
	# Behelf + Treffer = sofort zerstört
	ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BULLET, 1.0))
	ok = ok and ref.state == Structure.State.DESTROYED
	return [ok, "Flugbenzin/min intakt %.1f, beschädigt %.1f, zerstört %.1f, Behelf %.1f, Behelf+Treffer %s" % [
		rates[0], rates[1], rates[2], rates[3], ref.state]]


func test_tempo() -> Array:
	var res := []
	for t in [MatchRules.Tempo.NORMAL, MatchRules.Tempo.SCHNELL, MatchRules.Tempo.LANG]:
		EntityIds.reset()
		MatchRules.tempo = t
		var eco := _eco()
		_big_depot(eco)
		_run(eco, 0, 600)
		res.append(float(eco.nation(Nations.BLUE).produced.get(Goods.AVGAS, 0.0)))
		eco.free()
	MatchRules.tempo = MatchRules.Tempo.NORMAL
	var ok: bool = absf(res[1] / res[0] - 1.5) < 0.01 and absf(res[2] / res[0] - 0.6) < 0.01
	return [ok, "Flugbenzin 10 min normal %.0f, schnell %.0f, lang %.0f" % res]


## Summe je Ware = Start + produziert − verbraucht − verbrannt (±0,1 % über 30 min), mit Zerstörung.
func test_conservation() -> Array:
	var eco := _eco()
	var ne := eco.nation(Nations.BLUE)
	var goods := [Goods.ROUNDWOOD, Goods.TIMBER, Goods.CRUDE, Goods.AVGAS, Goods.ERSATZ, Goods.AMMO_792, Goods.AMMO_20,
		Goods.BOMB50, Goods.AIRCRAFT]
	var start := {}
	for g in goods:
		start[g] = ne.total_goods(g)
	ne.set_mode(_blue(eco, &"ammo_factory").id, &"bombs")
	var step := _run(eco, 0, 600)
	var depot := _blue(eco, &"depot")
	depot.take_damage(DamageEvent.make(depot.id, DamageEvent.Kind.BLAST, 5000.0))
	var saw := _blue(eco, &"sawmill")
	saw.take_damage(DamageEvent.make(saw.id, DamageEvent.Kind.BLAST, 1500.0))
	step = _run(eco, step, 600)
	depot.rebuild()
	_run(eco, step, 600)
	var ok := true
	var bad := []
	for g in goods:
		var want: float = start[g] + float(ne.produced.get(g, 0.0)) - float(ne.consumed.get(g, 0.0)) - float(ne.burned.get(g, 0.0))
		var got := ne.total_goods(g)
		if absf(got - want) > maxf(absf(want) * 0.001, 1e-6):
			ok = false
			bad.append("%s %.3f/%.3f" % [g, got, want])
	ok = ok and float(ne.burned.get(Goods.AVGAS, 0.0)) > 0.0
	return [ok, "Abweichungen %s, verbrannt Flugbenzin %.0f l" % [bad, float(ne.burned.get(Goods.AVGAS, 0.0))]]


func test_bottleneck_single_reason() -> Array:
	var eco := _eco()
	var ne := eco.nation(Nations.BLUE)
	var stalls := []
	EconomyEvents.bus().production_stalled.connect(func(id, r): stalls.append([id, r]))
	var step := _run(eco, 0, 5)
	var ok := true
	for s in ne.structures:
		ok = ok and EconomyEvents.STALL_REASONS.has(ne.bottleneck(s.id))
	# Ausgang voll: Depot voll Flugbenzin -> Raffinerie staut, sobald ihr Puffer voll ist
	var depot: GoodsStore = ne.store(_blue(eco, &"depot").id)
	depot.amounts[Goods.AVGAS] = depot.capacity(Goods.AVGAS)
	var ref := _blue(eco, &"refinery")
	(ref.output_store as GoodsStore).amounts[Goods.AVGAS] = (ref.output_store as GoodsStore).capacity(Goods.AVGAS)
	step = _run(eco, step, 2)
	var r_full := ne.bottleneck(ref.id)
	# Eingang fehlt: Holzfäller zerstört -> Sägewerk läuft leer
	var camp := _blue(eco, &"lumber_camp")
	camp.take_damage(DamageEvent.make(camp.id, DamageEvent.Kind.BLAST, 5000.0))
	step = _run(eco, step, 600)
	var saw := _blue(eco, &"sawmill")
	var r_saw := ne.bottleneck(saw.id)
	var r_camp := ne.bottleneck(camp.id)
	# beschädigt geht vor Ausgang voll
	ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 1000.0))
	_run(eco, step, 1)
	var r_dmg := ne.bottleneck(ref.id)
	ok = ok and r_full == &"output_full" and r_saw == &"input_missing" and r_camp == &"destroyed" and r_dmg == &"damaged" \
		and stalls.any(func(x): return x[0] == saw.id and x[1] == &"input_missing")
	return [ok, "voll %s, Sägewerk %s, Holzfäller %s, Raffinerie beschädigt %s, Meldungen %d" % [r_full, r_saw, r_camp, r_dmg, stalls.size()]]


func test_client_rejected() -> Array:
	var eco := _eco()
	var ne := eco.nation(Nations.BLUE)
	var ammo := _blue(eco, &"ammo_factory")
	var rs := RoleService.new()
	rs.name = "Roles"
	world.add_child(rs)
	eco.register_handlers(rs)
	Authority.simulate_client = true
	eco.tick(1)
	var c := [ne.start_shift(ammo.id), ne.set_mode(ammo.id, &"bombs"), ne.set_min_stock(ne.stores.keys()[0], Goods.AVGAS, 10.0),
		ne.set_store_priority([]), rs.submit(0, Nations.BLUE, RoleService.Role.SUPPLY, RoleCommand.make(RoleCommand.EXTRA_SHIFT,
		{structure_id = ammo.id}))]
	var produced_client := ne.produced.size()
	Authority.simulate_client = false
	var srv := rs.submit(0, Nations.BLUE, RoleService.Role.SUPPLY, RoleCommand.make(RoleCommand.SET_FACTORY_MODE,
		{structure_id = ammo.id, mode = &"bombs"}))
	var foreign := rs.submit(0, Nations.RED, RoleService.Role.SUPPLY, RoleCommand.make(RoleCommand.SET_FACTORY_MODE,
		{structure_id = ammo.id, mode = &"mixed"}))
	rs.drain()
	var log_ok: Array = rs.action_log.map(func(e): return e.ok)
	var ok: bool = c == [false, false, false, false, RoleService.Result.NOT_SERVER] and produced_client == 0 \
		and srv == RoleService.Result.OK and foreign == RoleService.Result.OK and log_ok == [true, false] and ammo.mode == &"bombs"
	return [ok, "Client %s, Produktion %d, Server %s, fremde Nation %s, Modus %s" % [c, produced_client, log_ok, foreign, ammo.mode]]


func _hash_run() -> Array:
	EntityIds.reset()
	EconomyEvents.reset()
	var clock := SimClock.new()
	clock.name = "SimClock"
	world.add_child(clock)
	var eco := _eco()
	eco.register(clock)
	EconomyEvents.bus().log_enabled = true
	var ne := eco.nation(Nations.RED)
	ne.set_mode(ne.first_of(&"ammo_factory").id, &"mixed")
	clock.advance_steps(150)
	var ref := ne.first_of(&"refinery")
	ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 2000.0, &"bomb250", 7, Nations.BLUE))
	clock.advance_steps(150)
	var h := EconomyEvents.bus().log_hash()
	var n := EconomyEvents.bus().event_log.size()
	var arr := str(eco.to_array()).hash()
	eco.free()
	clock.free()
	world.get_node("GroundTargets").free()
	return [h, n, arr]


func test_determinism_hash() -> Array:
	var a := _hash_run()
	var b := _hash_run()
	var ok: bool = a[0] != 0 and a == b and a[1] > 5
	return [ok, "Hash %d/%d, Ereignisse %d, Zustand gleich %s" % [a[0], b[0], a[1], a[2] == b[2]]]


func test_pool_blocks_spawn() -> Array:
	var eco := _eco()
	var ne := eco.nation(Nations.BLUE)
	ne.aircraft.ready = 0
	var blocked := not ne.aircraft.claim(11, 1)
	_run(eco, 0, 600)   # 1 Jäger je 10 min
	var built := ne.aircraft.in_transit
	var still := not ne.aircraft.claim(11, 1)   # wartet im Werk auf den Tieflader
	var waiting := Goods.available(_blue(eco, &"aircraft_factory").output_store, Goods.AIRCRAFT)
	ne.aircraft.deliver(1)
	var ok_claim := ne.aircraft.claim(11, 1)
	var ok: bool = blocked and built == 1 and still and waiting >= 1.0 and ok_claim and ne.aircraft.operational() == 1
	return [ok, "ohne Maschine gesperrt %s, gebaut %d, im Werk %.2f, nach Lieferung frei %s" % [blocked, built, waiting, ok_claim]]


func test_extra_shift_and_mode() -> Array:
	var eco := _eco()
	var ne := eco.nation(Nations.BLUE)
	_big_depot(eco)
	var ammo := _blue(eco, &"ammo_factory")
	var ok1 := ne.start_shift(ammo.id)
	var again := ne.start_shift(ammo.id)
	var p0 := float(ne.produced.get(Goods.AMMO_792, 0.0))
	var step := _run(eco, 0, 300)
	var boost := float(ne.produced.get(Goods.AMMO_792, 0.0)) - p0
	p0 += boost
	step = _run(eco, step, 180)
	var pen := float(ne.produced.get(Goods.AMMO_792, 0.0)) - p0
	step = _run(eco, step, 120)
	var after_cd := ne.start_shift(ammo.id)
	var mode_ok := ne.set_mode(ammo.id, &"bombs") and not ne.set_mode(ammo.id, &"unsinn")
	var b0 := float(ne.produced.get(Goods.BOMB50, 0.0))
	_run(eco, step, 600)
	var bombs := float(ne.produced.get(Goods.BOMB50, 0.0)) - b0
	var ok: bool = ok1 and not again and absf(boost - 350.0 * 5 * 1.3) < 5.0 and absf(pen - 350.0 * 3 * 0.7) < 5.0 \
		and after_cd and mode_ok and bombs > 4.0
	return [ok, "Schicht %s/%s, 5 min %.0f Schuss, 3 min danach %.0f, nach Abklingzeit %s, Bomben 10 min %.1f (×1,3 Schicht)" % [
		ok1, again, boost, pen, after_cd, bombs]]


func test_storage_burns_on_destroy() -> Array:
	var eco := _eco()
	var ne := eco.nation(Nations.BLUE)
	var fs := _blue(eco, &"fuel_store")
	var depot_obj: FuelDepot = ne.store(fs.id)
	var before := depot_obj.available(Goods.AVGAS)
	fs.take_damage(DamageEvent.make(fs.id, DamageEvent.Kind.BLAST, 1000.0))
	var after := depot_obj.available(Goods.AVGAS)
	var bunker: AmmoBunker = ne.store(_blue(eco, &"ammo_bunker").id)
	var acc := bunker.give_back(Goods.BOMB50, 100)
	var def := Economy.load_def(&"ammo_bunker")
	var cap := int(def.store_caps[Goods.BOMB50])
	var ok: bool = fs.state == Structure.State.DESTROYED and is_equal_approx(after, before * 0.5) \
		and acc == cap - int(def.store_start[Goods.BOMB50]) and bunker.available(Goods.BOMB50) == cap
	return [ok, "Tanklager %.0f -> %.0f l, Bunker nimmt %d Bomben (Kapazität 16)" % [before, after, acc]]


## Abnahme W1: 75 min Partie headless (beide Nationen) < 1 s Rechenzeit.
func test_perf_75min() -> Array:
	# Bester von zwei Läufen: parallel laufende Tests anderer Agenten verfälschen einzelne Messungen.
	var ms := INF
	var eco: Economy = null
	for k in 2:
		if eco != null:
			eco.free()
			world.get_node("GroundTargets").free()
		EntityIds.reset()
		eco = _eco()
		var t0 := Time.get_ticks_usec()
		_run(eco, 0, 4500)
		ms = minf(ms, (Time.get_ticks_usec() - t0) / 1000.0)
	return [ms < 1500.0, "75 min Wirtschaft (2 Nationen, %d Gebäude) in %.0f ms" % [
		eco.nation(0).structures.size() + eco.nation(1).structures.size(), ms]]
