extends TestSuite
## Paket 0 (Vertragsschnitt M4, docs/m4_vertrag.md): Schnittstellen für Wirtschaft, Konvois,
## Kriegskraft, Aufklärung, Rollen, Planungstisch, Bomben, Kontingent und Funk sind vorhanden,
## halten ihre Signaturen und laufen mit Fake-Daten rund. Das M3-Verhalten bleibt unverändert.
## Suite "fast".

const SUITE := "fast"


# --- Helfer ----------------------------------------------------------------------

## Methode mit genau argc Parametern im Skript (eigene oder geerbte Methode)?
static func _has_sig(obj: Object, method: String, argc: int) -> bool:
	for m in obj.get_method_list():
		if m.name == method:
			return (m.args as Array).size() == argc
	return false


static func _missing_sigs(obj: Object, sigs: Dictionary) -> Array:
	var miss := []
	for m in sigs:
		if not _has_sig(obj, m, sigs[m]):
			miss.append("%s/%d" % [m, sigs[m]])
	return miss


func _def(id: StringName, hp: float, armor := StructureDef.Armor.HARD) -> StructureDef:
	var d := StructureDef.new()
	d.id = id
	d.hp = hp
	d.armor = armor
	d.footprint = Vector3(20, 8, 20)
	d.war_power_weight = 1.0
	return d


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


# --- 0a: Kern ----------------------------------------------------------------------

func test_match_rules_tempo() -> Array:
	var ok: bool = MatchRules.tempo == MatchRules.Tempo.NORMAL and MatchRules.time_limit_min == 75.0 \
		and MatchRules.protection_min == 10.0 and is_equal_approx(MatchRules.tempo_mul(), 1.0) \
		and is_equal_approx(MatchRules.tempo_mul(MatchRules.Tempo.SCHNELL), 1.5) \
		and is_equal_approx(MatchRules.tempo_mul(MatchRules.Tempo.LANG), 0.6) \
		and MatchRules.parse_tempo(" Schnell ") == MatchRules.Tempo.SCHNELL and MatchRules.parse_tempo("x") == -1
	var path := "user://test_m4_rules.cfg"
	var cf := ConfigFile.new()
	cf.set_value("m4", "tempo", "lang")
	cf.set_value("m4", "zeitlimit", 60)
	cf.set_value("m4", "seed", 7)
	cf.save(path)
	MatchRules.load_match_config(path, PackedStringArray())
	var from_cfg := [MatchRules.tempo, MatchRules.time_limit_min, MatchRules.match_seed]
	MatchRules.load_match_config(path, PackedStringArray(["--tempo=schnell", "--seed=42", "--zeitlimit=90"]))
	var from_args := [MatchRules.tempo, MatchRules.time_limit_min, MatchRules.match_seed]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	ok = ok and from_cfg == [MatchRules.Tempo.LANG, 60.0, 7] and from_args == [MatchRules.Tempo.SCHNELL, 90.0, 42]
	MatchRules.reset()
	ok = ok and MatchRules.tempo == MatchRules.Tempo.NORMAL and MatchRules.match_seed == 1
	return [ok, "Normal/×1,0, cfg %s, Kommandozeile %s" % [from_cfg, from_args]]


func test_sim_clock_order() -> Array:
	var clock: SimClock = _node(SimClock.new(), "SimClock")
	var calls := []
	clock.register(SimClock.Phase.BRAINS, Nations.RED, 2, func(s): calls.append("brain_r2_%d" % s))
	clock.register(SimClock.Phase.PRODUCTION, Nations.RED, 1, func(s): calls.append("prod_r1_%d" % s))
	clock.register(SimClock.Phase.PRODUCTION, Nations.BLUE, 5, func(s): calls.append("prod_b5_%d" % s))
	clock.register(SimClock.Phase.COMMANDS, Nations.RED, 0, func(s): calls.append("cmd_r0_%d" % s))
	clock.advance_ticks(59)
	var none := calls.is_empty()
	clock.advance_ticks(1)
	clock.advance_steps(1)
	var want := ["cmd_r0_1", "prod_b5_1", "prod_r1_1", "brain_r2_1", "cmd_r0_2", "prod_b5_2", "prod_r1_2", "brain_r2_2"]
	# simulierter Client taktet nicht
	Authority.simulate_client = true
	clock._physics_process(1.0 / 60.0)
	Authority.simulate_client = false
	var ok: bool = none and calls == want and clock.tick == 120 and clock.step_index == 2 \
		and is_equal_approx(SimClock.now_s(), 2.0) and SimClock.now_tick() == 120
	var arr := clock.to_array()
	var c2 := SimClock.new()
	c2.from_array(arr)
	ok = ok and c2.tick == 120 and c2.step_index == 2
	c2.free()
	return [ok, "Reihenfolge %s, Tick %d, Schritt %d" % [calls, clock.tick, clock.step_index]]


func test_sim_rng_streams() -> Array:
	var a := SimRng.make(&"convoy", Nations.BLUE)
	var b := SimRng.make(&"convoy", Nations.BLUE)
	var c := SimRng.make(&"convoy", Nations.RED)
	var sa := [a.randi(), a.randi(), a.randi()]
	var sb := [b.randi(), b.randi(), b.randi()]
	var sc := [c.randi(), c.randi(), c.randi()]
	MatchRules.match_seed = 2
	var d := SimRng.make(&"convoy", Nations.BLUE)
	var sd := [d.randi(), d.randi(), d.randi()]
	var u1 := SimRng.unit(&"fire", 5, 6, 7)
	MatchRules.match_seed = 1
	var u2 := SimRng.unit(&"fire", 5, 6, 7)
	var ok: bool = sa == sb and sa != sc and sa != sd and u1 >= 0.0 and u1 < 1.0 and u1 != u2 \
		and is_equal_approx(SimRng.unit(&"fire", 5, 6, 7), u2)
	return [ok, "gleich %s, andere Nation/Seed verschieden, unit %.3f/%.3f" % [sa == sb, u1, u2]]


func test_economy_events_bus() -> Array:
	var bus := EconomyEvents.bus()
	var names := ["damage_applied", "structure_damaged", "structure_state", "production_stalled",
		"stock_changed", "convoy_event", "crew_event", "research_done", "tier_reached",
		"aircraft_pool_changed", "raid_announced", "plot_report", "entity_discovered",
		"intel_updated", "war_power", "role_changed", "role_command", "request_posted",
		"request_answered", "request_expired", "radio_report", "match_ended"]
	var miss := names.filter(func(n): return not bus.has_signal(n))
	var empty_hash := bus.log_hash()
	var run := func() -> int:
		EconomyEvents.reset()
		var b := EconomyEvents.bus()
		b.log_enabled = true
		b.structure_state.emit(1000001, 0, 1)
		b.convoy_event.emit(1000002, &"departed")
		b.war_power.emit(Nations.RED, 81.234)
		b.match_ended.emit(Nations.BLUE, &"time_limit")
		b.damage_applied.emit(DamageEvent.make(1000001, DamageEvent.Kind.BLAST, 1600.0, &"bomb250", 3, 0))
		return b.log_hash()
	var h1: int = run.call()
	var n := EconomyEvents.bus().event_log.size()
	var h2: int = run.call()
	EconomyEvents.reset()
	var ok: bool = miss.is_empty() and empty_hash == 0 and h1 != 0 and h1 == h2 and n == 5 \
		and EconomyEvents.bus().log_hash() == 0
	return [ok, "%d Signale (fehlen %s), leer 0, Hash %d = %d, %d Einträge" % [names.size(), miss, h1, h2, n]]


func test_damage_event_roundtrip() -> Array:
	var e := DamageEvent.make(1000005, DamageEvent.Kind.BULLET, 10.0, &"7.92mm", 4, Nations.BLUE)
	e.part = &"tank_1"
	e.part_index = 2
	e.world_point = Vector3(1, 2, 3)
	e.flags = DamageEvent.FLAG_FIRE | DamageEvent.FLAG_DETACH
	e.applied = 1.0
	var a := e.to_array()
	var f := DamageEvent.from_array(a)
	var ok: bool = a.size() == 16 and f.target_id == 1000005 and f.kind == DamageEvent.Kind.BULLET \
		and f.part == &"tank_1" and f.part_index == 2 and f.world_point == Vector3(1, 2, 3) \
		and f.has_flag(DamageEvent.FLAG_DETACH) and f.has_flag(DamageEvent.FLAG_FIRE) \
		and not f.has_flag(DamageEvent.FLAG_KILL) and f.weapon == &"7.92mm" and f.attacker_nation == Nations.BLUE \
		and f.log_line() == e.log_line() and DamageEvent.TargetKind.has("AIRCRAFT")
	return [ok, "16 Felder, Rundlauf, Flags, Log-Zeile %s" % f.log_line()]


# --- 0b: Wirtschaft -----------------------------------------------------------------

func test_structure_states() -> Array:
	var states := []
	EconomyEvents.bus().structure_state.connect(func(_id, o, n): states.append([o, n]))
	var s := Structure.create(_def(&"refinery", 2400.0), Nations.RED, &"red_refinery", Vector3.ZERO)
	var mul := [s.output_mul()]
	var hit := func(amount: float) -> float:
		return s.take_damage(DamageEvent.make(s.id, DamageEvent.Kind.BLAST, amount, &"bomb250"))
	hit.call(1600.0)
	mul.append(s.output_mul())
	Authority.simulate_client = true
	var client := [hit.call(500.0), s.repair(100.0)]
	Authority.simulate_client = false
	var last := DamageEvent.make(s.id, DamageEvent.Kind.BLAST, 1600.0, &"bomb250")
	s.take_damage(last)
	mul.append(s.output_mul())
	var no_repair := s.repair(500.0)
	s.rebuild()
	mul.append(s.output_mul())
	s.take_damage(DamageEvent.make(s.id, DamageEvent.Kind.BLAST, 1000.0))
	s.set_makeshift()
	mul.append(s.output_mul())
	var mk_state := s.state
	s.take_damage(DamageEvent.make(s.id, DamageEvent.Kind.BULLET, 1.0))
	var arr := s.to_array()
	var s2 := Structure.new()
	s2.from_array(arr)
	var ok: bool = s.id > EntityIds.GROUND_BASE and mul == [1.0, 0.5, 0.0, 1.0, 0.6] \
		and mk_state == Structure.State.INTACT and s.state == Structure.State.DESTROYED \
		and client == [0.0, 0.0] and no_repair == 0.0 and last.has_flag(DamageEvent.FLAG_KILL) \
		and states == [[0, 1], [1, 2], [2, 0], [0, 1], [1, 0], [0, 2]] \
		and s2.id == s.id and s2.state == s.state and s2.hp == s.hp
	return [ok, "Leistung %s, Wechsel %s, Client %s" % [mul, states, client]]


func test_goods_conservation() -> Array:
	var depot := GoodsStore.new({Goods.AVGAS: 20000.0, Goods.TIMBER: 30.0, Goods.BOMB50: 40.0},
		{Goods.AVGAS: 4000.0, Goods.TIMBER: 10.0, Goods.BOMB50: 12.0})
	var tank := FuelDepot.new({Goods.AVGAS: 4000.0}, {Goods.AVGAS: 8000.0})
	var bunker := AmmoBunker.new({Goods.AMMO_792: 1000, Goods.BOMB50: 0})
	var before: float = depot.available(Goods.AVGAS) + Goods.available(tank, Goods.AVGAS)
	var got := Goods.take(depot, Goods.AVGAS, 600.0)
	var put := Goods.put(tank, Goods.AVGAS, got)
	if put < got:
		Goods.put(depot, Goods.AVGAS, got - put)
	var after: float = depot.available(Goods.AVGAS) + Goods.available(tank, Goods.AVGAS)
	var b := Goods.take(depot, Goods.BOMB50, 4.0)
	var bp := Goods.put(bunker, Goods.BOMB50, b)
	var over := depot.put(Goods.TIMBER, 100.0)
	Authority.simulate_client = true
	var client := [Goods.take(depot, Goods.AVGAS, 1.0), depot.put(Goods.TIMBER, 1.0)]
	Authority.simulate_client = false
	var burnt := depot.burn(0.5)
	var arr := depot.to_array()
	var d2 := GoodsStore.new()
	d2.from_array(arr)
	var ok: bool = is_equal_approx(before, after) and b == 4.0 and bp == 4.0 \
		and bunker.available(Goods.BOMB50) == 4 and is_equal_approx(over, 20.0) and client == [0.0, 0.0] \
		and is_equal_approx(float(burnt.get(Goods.AVGAS, 0.0)), 1700.0) \
		and is_equal_approx(d2.available(Goods.AVGAS), depot.available(Goods.AVGAS)) \
		and Goods.pallet_size(Goods.AVGAS) == 600.0 and Goods.TRUCK_PALLETS == 6 \
		and Goods.AVGAS == FuelSystem.GRADE_AVIATION and Goods.AMMO_792 == AmmoBunker.AMMO_792
	return [ok, "Treibstoff %.0f -> %.0f l, Bomben 4 -> Bunker %d, Überlauf %.0f t, Brand %s" % [
		before, after, bunker.available(Goods.BOMB50), over, burnt]]


func test_aircraft_pool() -> Array:
	var pools := []
	EconomyEvents.bus().aircraft_pool_changed.connect(func(n, r, t): pools.append([n, r, t]))
	var p := AircraftPool.new(Nations.BLUE, 2)
	var r := [p.claim(11, 1), p.claim(12, 0), p.claim(13, 0)]
	var take := [p.take_over_from_ai(12, 1), p.take_over_from_ai(11, 2)]
	p.lose(11)
	p.add_built(2)
	var acc := p.deliver(2)
	p.release(12)
	Authority.simulate_client = true
	var client := [p.claim(14, 0), p.deliver(1)]
	Authority.simulate_client = false
	var arr := p.to_array()
	var p2 := AircraftPool.new()
	p2.from_array(arr)
	var ok: bool = r == [true, true, false] and take == [true, false] and acc == 2 and p.ready == 3 \
		and p.lost == 1 and p.in_transit == 0 and p.operational() == 3 and client == [false, 0] \
		and p2.ready == 3 and p2.lost == 1 and not pools.is_empty() and AircraftPool.HANGAR_MAX == 10
	return [ok, "Claims %s, Übernahme %s, bereit %d, verloren %d" % [r, take, p.ready, p.lost]]


func test_war_power_formula() -> Array:
	var full := WarPower.combine({industry = 1.0, stocks = 1.0, aircraft = 1.0, research = 1.0})
	var half := WarPower.combine({industry = 0.5, stocks = 1.0, aircraft = 1.0, research = 1.0})
	var bonus := WarPower.combine({bonus = WarPower.TIER2_BONUS})
	var reg: GroundTargetRegistry = _node(GroundTargetRegistry.new(), "GroundTargets")
	var eco: Economy = _node(Economy.new(), "Economy")
	var s1 := eco.add_structure(_def(&"refinery", 2400.0), Nations.RED, &"r1", Vector3(0, 0, 0))
	eco.add_structure(_def(&"sawmill", 1200.0), Nations.RED, &"r2", Vector3(100, 0, 0))
	var before: float = WarPower.parts_of(eco.nation(Nations.RED)).industry
	s1.take_damage(DamageEvent.make(s1.id, DamageEvent.Kind.BLAST, 1600.0))
	var after: float = WarPower.parts_of(eco.nation(Nations.RED)).industry
	var ok: bool = is_equal_approx(full, 100.0) and is_equal_approx(half, 80.0) and is_equal_approx(bonus, 15.0) \
		and is_equal_approx(before, 1.0) and is_equal_approx(after, 0.75) and reg.count() == 2 \
		and eco.nation(Nations.RED).bottleneck(s1.id) == &"damaged"
	return [ok, "voll %.0f, Industrie halb %.0f, Tier II +%.0f, Industrie %.2f -> %.2f" % [full, half, bonus, before, after]]


func test_road_net_data() -> Array:
	var d := {nodes = PackedVector3Array([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 0, 1000)]),
		edges = [{a = 0, b = 1, kind = RoadNet.EdgeKind.ROAD, width = 5.0},
			{a = 1, b = 2, kind = RoadNet.EdgeKind.BRIDGE, width = 4.0, bridge_site = &"blue_creek_bridge"}]}
	var net := RoadNet.from_dict(d)
	var t0 := net.edge_time(0)
	var blocked := net.block_bridge(&"blue_creek_bridge")
	var t1 := net.edge_time(1)
	net.block_bridge(&"blue_creek_bridge", false)
	var t2 := net.edge_time(1)
	var r := Route.new()
	r.nodes = PackedInt32Array([0, 1, 2])
	r.edges = PackedInt32Array([0, 1])
	var r2 := Route.from_array(r.to_array(), net)
	var net2 := RoadNet.from_dict(net.to_dict())
	var ok: bool = net.neighbors(1).size() == 2 and is_equal_approx(t0, 120.0) and blocked == PackedInt32Array([1]) \
		and t1 == INF and is_equal_approx(t2, 240.0) and r2.edges == r.edges and is_equal_approx(r2.length_m, 2000.0) \
		and is_equal_approx(net.eta(r2), 360.0) and net2.edges.size() == 2 and net.nearest_node(Vector3(990, 0, 900)) == 2
	return [ok, "Kante Straße %.0f s, Brücke gesperrt %s, frei %.0f s, Route %.0f m / %.0f s" % [t0, t1, t2, r2.length_m, net.eta(r2)]]


func test_build_queue() -> Array:
	var bs: BuildService = _node(BuildService.new(), "BuildService")
	var o1 := BuildOrder.make(BuildOrder.Kind.REPAIR, Nations.BLUE, 1000001)
	var o2 := BuildOrder.make(BuildOrder.Kind.MAKESHIFT_BRIDGE, Nations.BLUE, 0, &"blue_ford", &"makeshift_bridge")
	var ids := [bs.queue(Nations.BLUE, o1), bs.queue(Nations.BLUE, o2)]
	var re := bs.reorder(Nations.BLUE, PackedInt64Array([o2.id, o1.id]))
	var first: BuildOrder = bs.queue_of(Nations.BLUE)[0]
	var bad := bs.reorder(Nations.BLUE, PackedInt64Array([o2.id]))
	Authority.simulate_client = true
	var client := [bs.queue(Nations.BLUE, BuildOrder.make(BuildOrder.Kind.REPAIR, Nations.BLUE)), bs.cancel(Nations.BLUE, o1.id)]
	Authority.simulate_client = false
	var cancel := bs.cancel(Nations.BLUE, o1.id)
	var ok: bool = ids == [o1.id, o2.id] and re and first == o2 and not bad and client == [0, false] and cancel \
		and bs.queue_of(Nations.BLUE).size() == 1 and BuildService.CREWS_PER_NATION == 2
	return [ok, "Aufträge %s, umsortiert %s, Client %s" % [ids, re, client]]


# --- 0b: Waffen gegen Bodenziele ----------------------------------------------------

func test_ground_target_projectile_hook() -> Array:
	var reg: GroundTargetRegistry = _node(GroundTargetRegistry.new(), "GroundTargets")
	var got := []
	var hard := reg.register_box(0, DamageEvent.TargetKind.STRUCTURE, Nations.RED, GroundTargetRegistry.Armor.HARD,
		Vector3(0, 0, -100), 0.3, Vector3(5, 3, 5), func(ev: DamageEvent): got.append(ev))
	var soft := reg.register_box(0, DamageEvent.TargetKind.TRUCK, Nations.RED, GroundTargetRegistry.Armor.SOFT,
		Vector3(30, 0, -100), 0.0, Vector3(1.2, 1.4, 3.0), func(ev: DamageEvent): got.append(ev))
	var shooter := Node3D.new()
	world.add_child(shooter)
	var mg: WeaponDef = load("res://weapons/data/mg_t1.tres")
	var ghits := []
	projectiles.ground_hit.connect(func(_s, id, _e, _p): ghits.append(id))
	projectiles.spawn(shooter, 0, 0, Vector3(0, 2, 0), Vector3(0, 0, -mg.muzzle_velocity), mg, 0)
	projectiles.spawn(shooter, 0, 1, Vector3(30, 2, 0), Vector3(0, 0, -mg.muzzle_velocity), mg, 0)
	await _step(20)
	var amounts := got.map(func(e): return snappedf(e.amount, 0.01))
	var kinds := got.map(func(e): return e.target_kind)
	var ok: bool = ghits.size() == 2 and ghits.has(hard.id) and ghits.has(soft.id) and got.size() == 2 \
		and amounts.has(snappedf(mg.damage * 0.1, 0.01)) and amounts.has(snappedf(mg.damage, 0.01)) \
		and kinds.has(DamageEvent.TargetKind.TRUCK) and projectiles.ground_hits == 2
	# Eigenbeschuss ohne FF: kein Schaden; Client: nichts angewendet
	var ff := DamageEvent.make(soft.id, DamageEvent.Kind.BULLET, 10.0, &"7.92mm", 1, Nations.RED)
	var ff_ok := not reg.apply_damage(ff) and ff.has_flag(DamageEvent.FLAG_FRIENDLY)
	Authority.simulate_client = true
	var cl := not reg.apply_damage(DamageEvent.make(soft.id, DamageEvent.Kind.BULLET, 10.0, &"7.92mm", 1, Nations.BLUE))
	Authority.simulate_client = false
	var q := reg.query_radius(Vector3(15, 0, -100), 20.0)
	reg.unregister(soft.id)
	ok = ok and ff_ok and cl and q.size() == 2 and reg.count() == 1 and got.size() == 2
	return [ok, "Treffer %s, Schaden %s (hart ×0,1), Eigenbeschuss/Client abgelehnt %s/%s" % [ghits, amounts, ff_ok, cl]]


## Ohne Bodenziele fliegt ein Geschoss wie in M3 (Boden statt Ziel).
func test_ground_targets_empty_neutral() -> Array:
	var reg: GroundTargetRegistry = _node(GroundTargetRegistry.new(), "GroundTargets")
	var shooter := Node3D.new()
	world.add_child(shooter)
	var mg: WeaponDef = load("res://weapons/data/mg_t1.tres")
	var kinds := []
	projectiles.impact.connect(func(_sl, _p, _v, k, _t, _z): kinds.append(k))
	projectiles.spawn(shooter, 0, 0, Vector3(0, 2, 0), Vector3(0, -50, -mg.muzzle_velocity), mg, 0)
	await _step(30)
	var ok: bool = reg.count() == 0 and kinds == [ProjectileSystem.Impact.GROUND] and projectiles.ground_hits == 0
	return [ok, "Einschläge %s" % [kinds]]


func test_bomb_blast_structure() -> Array:
	var reg: GroundTargetRegistry = _node(GroundTargetRegistry.new(), "GroundTargets")
	var eco: Economy = _node(Economy.new(), "Economy")
	var os: OrdnanceSystem = _node(OrdnanceSystem.new(), "Ordnance")
	EconomyEvents.bus().log_enabled = true
	var refinery := eco.add_structure(_def(&"refinery", 2400.0), Nations.RED, &"red_refinery", Vector3(0, 0, 0))
	var b250 := StoresState.ordnance(&"bomb250")
	var b50 := StoresState.ordnance(&"bomb50")
	var h1 := os.blast(Vector3(3, 0, 0), b250, 7, Nations.BLUE)
	var st1 := refinery.state
	var h2 := os.blast(Vector3(-2, 0, 1), b250, 7, Nations.BLUE)
	var far := os.blast(Vector3(200, 0, 0), b250, 7, Nations.BLUE)
	# Unterstand (plan_m4 §9): Wagen im Wall bekommt nur blast_mul der Sprengwirkung
	var walled := []
	var cart := reg.register_box(0, DamageEvent.TargetKind.VEHICLE, Nations.RED, GroundTargetRegistry.Armor.SOFT,
		Vector3(200, 0, 0), 0.0, Vector3(1, 1, 2), func(ev: DamageEvent): walled.append(ev.amount))
	cart.blast_mul = 0.2
	os.blast(Vector3(200, 0, 0), b50, 7, Nations.BLUE)
	reg.unregister(cart.id)
	var t250 := OrdnanceSystem.fall_time(b250, 1000.0)
	var t50 := OrdnanceSystem.fall_time(b50, 1000.0)
	var falloff := [b250.damage_at(5.0), b250.damage_at(25.0), b250.damage_at(40.0)]
	var dmg_log := Array(EconomyEvents.bus().event_log).filter(func(e: String): return e.contains(":dmg:")).size()
	var ok: bool = h1 == 1 and st1 == Structure.State.DAMAGED and h2 == 1 and refinery.state == Structure.State.DESTROYED \
		and far == 0 and t250 > 13.5 and t250 < 15.5 and t50 > 13.5 and t50 < 16.0 \
		and falloff == [1600.0, 800.0, 0.0] and dmg_log == 3 and reg.count() == 1 \
		and walled.size() == 1 and is_equal_approx(walled[0], 80.0) \
		and b50.mass_kg + b50.rack_mass_kg == 55.0 and b250.mass_kg + b250.rack_mass_kg == 270.0
	return [ok, "2 × 250 kg: %d/%d Treffer -> zerstört, Fallzeit 1.000 m %.1f/%.1f s, Abfall %s" % [h1, h2, t250, t50, falloff]]


func test_stores_mass_drag() -> Array:
	var a := _spawn(false, 1500.0, 100.0, 0.8)
	await _step(2)
	var m0 := a.mass
	var st := a.stores
	var names := st.hardpoint_names
	var c := st.hardpoint_index("hardpoint_center")
	var wl := st.hardpoint_index("hardpoint_wing_L")
	var b250 := StoresState.ordnance(&"bomb250")
	var b50 := StoresState.ordnance(&"bomb50")
	var too_heavy := st.mount(wl, b250)
	Authority.simulate_client = true
	var client := st.mount(c, b250)
	Authority.simulate_client = false
	var mounted := st.mount(c, b250)
	await _step(2)
	var m1 := a.mass
	var drag1 := a.flight.external_drag_area
	var nxt := st.next_release()
	var rel := st.release_next()
	await _step(2)
	var m2 := a.mass
	var drag2 := a.flight.external_drag_area
	st.mount(wl, b50)
	st.mount(st.hardpoint_index("hardpoint_wing_R"), b50)
	var pair := st.next_release()
	var arr := st.to_array()
	var s2 := StoresState.new()
	s2.setup(AircraftMarkers.load_for(a.data))
	s2.from_array(arr)
	var ok: bool = names.size() == 3 and not too_heavy and not client and mounted \
		and absf(m1 - m0 - 270.0) < 1.0 and is_equal_approx(drag1, 0.065) \
		and nxt == PackedInt32Array([c]) and rel.size() == 1 and rel[0].def == b250 \
		and absf(m2 - m0 - 20.0) < 1.0 and drag2 == 0.0 and pair.size() == 2 \
		and s2.count() == 2 and is_equal_approx(s2.stores_mass_kg(), st.stores_mass_kg())
	return [ok, "Aufhängungen %s, Masse +%.1f/+%.1f kg (±1 kg Treibstoffverbrauch), Widerstand %.3f/%.3f m², Paar %s" % [
		names, m1 - m0, m2 - m0, drag1, drag2, pair]]


## Ohne Außenlasten: Masse und Widerstand wie M3 (StoresState leer = 0).
func test_stores_empty_neutral() -> Array:
	var a := _spawn(false, 1500.0, 100.0, 0.8)
	await _step(5)
	var ok: bool = a.stores.is_empty() and a.stores.stores_mass_kg() == 0.0 and a.flight.external_drag_area == 0.0 \
		and a.mass <= a.data.mass
	return [ok, "leer, Masse %.1f <= %.1f kg" % [a.mass, a.data.mass]]


# --- 0a/0b: Aufklärung, Rollen, KI ---------------------------------------------------

func test_intel_discovery() -> Array:
	var clock: SimClock = _node(SimClock.new(), "SimClock")
	var reg: GroundTargetRegistry = _node(GroundTargetRegistry.new(), "GroundTargets")
	var eco: Economy = _node(Economy.new(), "Economy")
	var intel: IntelService = _node(IntelService.new(), "Intel")
	var red := eco.add_structure(_def(&"refinery", 2400.0), Nations.RED, &"red_refinery", Vector3(5000, 0, 0))
	var blue := eco.add_structure(_def(&"depot", 1800.0), Nations.BLUE, &"blue_depot", Vector3(-5000, 0, 0))
	var view := NationView.new(Nations.BLUE)
	var s := Sortie.new()
	s.kind = Sortie.Kind.STRIKE
	s.target_id = red.id
	var before := [view.enemy_known().size(), view.can_target(red.id), s.validate(view), intel.knows(Nations.BLUE, blue.id)]
	var too_high := intel.observe(Nations.BLUE, Vector3(4000, 2000, 0), 2000.0)
	var too_far := intel.observe(Nations.BLUE, Vector3(0, 1000, 0), 1000.0)
	clock.advance_steps(30)
	var found := intel.observe(Nations.BLUE, Vector3(3000, 1000, 0), 1000.0)
	var rec := intel.intel(Nations.BLUE).record(red.id)
	clock.advance_steps(60)
	var age := intel.intel(Nations.BLUE).age_s(red.id, SimClock.now_s())
	var after := [view.enemy_known().size(), view.can_target(red.id), s.validate(view)]
	var red_view := NationView.new(Nations.RED)
	var ok: bool = before == [0, false, false, true] and too_high.is_empty() and too_far.is_empty() \
		and found == PackedInt64Array([red.id]) and rec.state == Structure.State.INTACT and rec.type == &"refinery" \
		and is_equal_approx(rec.discovered_s, 30.0) and is_equal_approx(age, 60.0) and after == [1, true, true] \
		and red_view.enemy_known().is_empty() and not intel.intel(Nations.BLUE).knows(blue.id) and reg.count() == 2
	return [ok, "vorher %s, entdeckt %s, Alter %.0f s, nachher %s, Rot weiß nichts %s" % [before, found, age, after, red_view.enemy_known().is_empty()]]


func test_role_service_rights() -> Array:
	var rs: RoleService = _node(RoleService.new(), "Roles")
	var R := RoleService.Result
	var applied := []
	rs.register_handler(RoleCommand.SET_FOCUS, func(n, r, p, c): applied.append([n, r, p, c.kind]); return true)
	var res := []
	res.append(rs.request_take(1, Nations.BLUE, RoleService.Role.COMMAND))       # OK
	res.append(rs.request_take(2, Nations.BLUE, RoleService.Role.COMMAND))       # OCCUPIED
	res.append(rs.request_take(1, Nations.BLUE, RoleService.Role.RECON))         # NOT_ALLOWED (nur KI)
	var focus := RoleCommand.make(RoleCommand.SET_FOCUS, {target_id = 1000001, slot = 0})
	res.append(rs.submit(2, Nations.BLUE, RoleService.Role.COMMAND, focus))      # NOT_OCCUPANT
	res.append(rs.submit(0, Nations.BLUE, RoleService.Role.COMMAND, focus))      # OCCUPIED (Mensch am Tisch)
	res.append(rs.submit(1, Nations.BLUE, RoleService.Role.COMMAND,
		RoleCommand.make(RoleCommand.DISPATCH_CONVOY)))                         # NOT_ALLOWED
	res.append(rs.submit(1, Nations.BLUE, RoleService.Role.COMMAND, focus))      # OK
	Authority.simulate_client = true
	res.append(rs.submit(1, Nations.BLUE, RoleService.Role.COMMAND, focus))      # NOT_SERVER
	res.append(rs.request_take(1, Nations.RED, RoleService.Role.SUPPLY))         # NOT_SERVER
	Authority.simulate_client = false
	rs.set_away(1, true)
	res.append(rs.submit(0, Nations.BLUE, RoleService.Role.COMMAND, focus))      # OK (Mensch fliegt, Automatik)
	res.append(rs.submit(0, Nations.RED, RoleService.Role.COMMAND, focus))       # OK (unbesetzt)
	res.append(rs.submit(1, 7, RoleService.Role.COMMAND, focus))                 # BAD_NATION
	var pend := rs.pending()
	rs.drain()
	res.append(rs.release(1, Nations.BLUE, RoleService.Role.COMMAND))            # OK
	var want := [R.OK, R.OCCUPIED, R.NOT_ALLOWED, R.NOT_OCCUPANT, R.OCCUPIED, R.NOT_ALLOWED, R.OK,
		R.NOT_SERVER, R.NOT_SERVER, R.OK, R.OK, R.BAD_NATION, R.OK]
	var ok: bool = res == want and pend == 3 and applied.size() == 3 and applied[0] == [Nations.BLUE, 0, 1, RoleCommand.SET_FOCUS] \
		and rs.action_log.size() == 3 and rs.occupant(Nations.BLUE, RoleService.Role.COMMAND) == 0 \
		and RoleCommand.from_radio_code(RoleCommand.radio_code(RoleCommand.VECTOR)) == RoleCommand.VECTOR \
		and RoleService.ROLE_KEYS[RoleService.Role.SUPPLY] == &"supply" and RoleService.ROLE_KEYS[RoleService.Role.WORKSHOP] == &"workshop"
	return [ok, "Ergebnisse %s (soll %s), ausgeführt %d" % [res.map(func(x): return RoleService.result_text(x)), want, applied.size()]]


func test_request_bus_expiry() -> Array:
	var clock: SimClock = _node(SimClock.new(), "SimClock")
	var bus: RequestBus = _node(RequestBus.new(), "Requests")
	var ev := []
	EconomyEvents.bus().request_expired.connect(func(id): ev.append(["exp", id]))
	EconomyEvents.bus().request_answered.connect(func(id, c): ev.append(["ans", id, c]))
	var a := bus.post(Nations.BLUE, RoleService.Role.SUPPLY, RoleService.Role.PILOT, &"escort", {convoy_id = 5}, 5.0, 40, &"decline")
	var b := bus.post(Nations.BLUE, RoleService.Role.FIELD, RoleService.Role.PILOT, &"alarm_start", {}, 60.0)
	var open_pilot := bus.open_for(Nations.BLUE, RoleService.Role.PILOT).size()
	bus.answer(b, &"accept", 1)
	clock.advance_steps(6)
	bus.tick()
	Authority.simulate_client = true
	var client := bus.post(Nations.BLUE, 0, 1, &"x", {}, 1.0)
	Authority.simulate_client = false
	var ok: bool = a > 0 and b > 0 and open_pilot == 2 and client == 0 \
		and ev == [["ans", b, &"accept"], ["exp", a], ["ans", a, &"decline"]] and bus.open_for(Nations.BLUE, RoleService.Role.PILOT).is_empty()
	return [ok, "Ereignisse %s" % [ev]]


func test_nation_ai_same_classes() -> Array:
	var rs: RoleService = _node(RoleService.new(), "Roles")
	var blue := NationAI.create(Nations.BLUE)
	var red := NationAI.create(Nations.RED)
	var classes := func(n: NationAI) -> Array:
		var out := []
		var keys := n.brains.keys()
		keys.sort()
		for k in keys:
			out.append((n.brains[k] as RoleBrain).get_script().get_global_name())
		return out
	var cb: Array = classes.call(blue)
	var cr: Array = classes.call(red)
	var windows := blue.brains.values().all(func(b: RoleBrain) -> bool:
		return b.next_decision_s >= 60.0 and b.next_decision_s <= 120.0 and b.view.nation_id == Nations.BLUE)
	rs.request_take(1, Nations.BLUE, RoleService.Role.SUPPLY)
	var drives := [NationAI.ai_drives(Nations.BLUE, RoleService.Role.SUPPLY), NationAI.ai_drives(Nations.BLUE, RoleService.Role.COMMAND)]
	var n := blue.tick(200) + red.tick(200)
	var ok: bool = cb == cr and cb.size() == 5 and cb.has(&"CommandBrain") and cb.has(&"ReconBrain") and windows \
		and drives == [false, true] and n == 0 and blue.brains[RoleService.Role.COMMAND].next_decision_s > 200.0
	return [ok, "Blau %s = Rot, Reaktion 60–120 s, KI führt %s" % [cb, drives]]


func test_map_access_rules() -> Array:
	var C := InputBindings.Context
	var A := MapAccess.Access
	var acc := [MapAccess.access_for(C.FLIGHT, false), MapAccess.access_for(C.FLIGHT, true),
		MapAccess.access_for(C.CREW, false), MapAccess.access_for(C.DRIVE, false), MapAccess.access_for(C.CREW, true)]
	var wp := [MapAccess.can_see_war_power(A.VIEW), MapAccess.can_see_war_power(A.PLAN)]
	var stocks := [MapAccess.can_see_stocks(A.PLAN, RoleService.Role.SUPPLY), MapAccess.can_see_stocks(A.PLAN, RoleService.Role.COMMAND),
		MapAccess.can_see_stocks(A.VIEW, RoleService.Role.SUPPLY)]
	var map := StrategyMap.new()
	map.setup(NationView.new(Nations.BLUE), A.VIEW)
	var refused := map.request(RoleService.Role.COMMAND, RoleCommand.make(RoleCommand.SET_FOCUS))
	map.free()
	var view := NationView.new(Nations.BLUE)
	var ok: bool = acc == [A.NONE, A.NONE, A.VIEW, A.VIEW, A.PLAN] and wp == [false, true] and stocks == [true, false, false] \
		and refused == RoleService.Result.NOT_ALLOWED and view.war_power(A.VIEW) == -1.0
	return [ok, "Zugang Flug/Boden/Tisch %s, Kriegskraft %s, Lager %s" % [acc, wp, stocks]]


func test_planning_table_interactable() -> Array:
	var t := PlanningTable.new()
	world.add_child(t)
	var opened := []
	t.opened.connect(func(p, _c): opened.append(p))
	var acts := t.point.actions.map(func(a): return a.id)
	t.point.performed.emit(PlanningTable.ACTION_ID, null)
	var was_open := t.is_open()
	t.close()
	var ok: bool = acts == [PlanningTable.ACTION_ID] and Interactable.all().has(t.point) and opened == [1] and was_open and not t.is_open()
	return [ok, "Aktionen %s, geöffnet von %s" % [acts, opened]]


func test_radio_channels_and_reports() -> Array:
	var rc := RadioChannel.role_channels()
	var nums := rc.map(func(c): return c.number)
	var roles := rc.map(func(c): return c.role)
	var codes_ok := rc.all(func(c): return c.commands.all(func(cmd): return cmd.command >= RoleCommand.RADIO_BASE \
		and RoleCommand.from_radio_code(cmd.command) == cmd.id))
	var default_n := RadioChannel.default_channels().size()
	var words := []
	for f in [-0.3, -0.08, 0.0, 0.08, 0.3]:
		words.append(RadioReports.coarse_change(f))
	for f in [0.0, 0.2, 0.5, 0.9]:
		words.append(RadioReports.coarse_stock(f))
	var digit := RegEx.create_from_string("[0-9]")
	var no_digits := words.all(func(w): return digit.search(w) == null)
	var rr: RadioReports = _node(RadioReports.new(), "Radio")
	var id := rr.post(Nations.BLUE, 8, &"war_power_change", {frac = -0.2}, 1)
	var txt := RadioReports.text(rr.get_report(id))
	var ok: bool = nums == [5, 6, 7, 8] and roles == [&"workshop", &"supply", &"field", &"command"] and codes_ok \
		and default_n == 4 and no_digits and txt == "Feind-Kriegskraft deutlich gesunken" and digit.search(txt) == null
	return [ok, "Kanäle %s, Standard weiter %d, Meldung „%s“" % [nums, default_n, txt]]


## Alle Stub-Klassen sind da und haben die Vertrags-Signaturen (docs/m4_vertrag.md §3).
func test_stub_signatures() -> Array:
	var nodes := [Economy.new(), ConvoyService.new(), BuildService.new(), MatchDirector.new(),
		IntelService.new(), RoleService.new(), RequestBus.new(), OrdnanceSystem.new(),
		GroundTargetRegistry.new(), SimClock.new(), RadioReports.new()]
	var sigs := [
		[nodes[0], {nation = 1, structure = 1, add_structure = 5, setup = 2, tick = 1, to_array = 0}],
		[nodes[1], {dispatch = 5, convoys = 1, get_convoy = 1, eta = 1, halt = 2, resume = 1, on_bridge_state = 2, tick = 1, to_array = 0}],
		[nodes[2], {queue = 2, reorder = 2, cancel = 2, crews = 1, queue_of = 1, tick = 1}],
		[nodes[3], {is_protected = 2, notify_attack = 1, time_left_s = 1, tick = 1, end_match = 2}],
		[nodes[4], {intel = 1, knows = 2, observe = 5, seed_start = 1, tick = 1, to_array = 0}],
		[nodes[5], {occupant = 2, request_take = 3, release = 3, automation = 2, set_automation = 4, handover = 2,
			submit = 4, drain = 1, register_handler = 2, set_away = 2, ai_drives = 2}],
		[nodes[6], {post = 8, answer = 3, open_for = 2, tick = 1}],
		[nodes[7], {release = 5, release_from = 4, blast = 4, active_count = 0}],
		[nodes[8], {register = 1, register_box = 9, unregister = 1, move = 3, query_radius = 3,
			intersect_segment = 2, apply_damage = 1, get_target = 1, count = 0}],
		[nodes[9], {register = 4, unregister = 3, advance_ticks = 1, advance_steps = 1, sim_time = 0}],
		[nodes[10], {post = 5, get_report = 1}],
		[NationEconomy.new(), {stock = 1, bottleneck = 1, tick = 1, structure = 1, set_store = 2, store = 1, to_array = 0}],
		[Research.new(), {choose = 1, can_choose = 1, cost_of = 2, add_points = 1, is_done = 1}],
		[RoadNet.new(), {route = 4, eta = 2, block_bridge = 2, edge_time = 2, nearest_node = 1, neighbors = 1}],
		[Route.new(), {point_at = 2, to_array = 0}],
		[Convoy.new(), {alive_trucks = 0, cargo_amount = 1, to_array = 0}],
		[AircraftPool.new(), {claim = 2, release = 1, take_over_from_ai = 2, lose = 1, add_built = 1, deliver = 1, operational = 0}],
		[StoresState.new(), {mount = 3, unmount = 1, release_next = 0, next_release = 0, stores_mass_kg = 0,
			stores_drag_area = 0, on_trigger = 2, to_array = 0, from_array = 1}],
		[Intel.new(), {knows = 1, record = 1, report = 10, known_ids = 2, age_s = 2, add_plot = 1}],
		[NationView.new(), {own = 0, intel = 0, enemy_known = 1, can_target = 1, plots = 0, stock_for = 2, war_power = 1}],
		[RoleBrain.new(), {setup = 2, tick = 1, think = 1, reason_for = 1}],
		[SquadronPlanner.new(), {setup = 1, add = 1, active = 0, tick = 1}],
		[Sortie.new(), {validate = 1, to_array = 0}],
	]
	var miss := []
	for s in sigs:
		var m := _missing_sigs(s[0], s[1])
		if not m.is_empty():
			miss.append("%s: %s" % [(s[0] as Object).get_script().get_global_name(), m])
	for n in nodes:
		n.free()
	var extra := [true]
	for cls in [&"StructureDef", &"OrdnanceDef", &"ResearchNodeDef", &"TimberStore", &"BuildOrder",
			&"IntelRecord", &"Plot", &"CommandBrain", &"SupplyBrain", &"FieldBrain", &"WorkshopBrain",
			&"ReconBrain", &"NationAI", &"PlanningTable", &"StrategyMap", &"MapAccess", &"ServiceRecord",
			&"WarPower", &"Goods", &"GoodsStore", &"EntityIds", &"SimRng"]:
		var found := _global_class_exists(cls)
		if not found:
			miss.append("Klasse fehlt: %s" % cls)
	return [miss.is_empty() and extra[0], "fehlend: %s" % [miss]]


static func _global_class_exists(cls: StringName) -> bool:
	for c in ProjectSettings.get_global_class_list():
		if c["class"] == cls:
			return true
	return false
