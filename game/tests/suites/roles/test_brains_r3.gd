extends TestSuite
## Paket R3 (docs/m4_vertrag.md §3.10): Rollen-KIs und Staffelplaner ohne Flugausführung – gleiche Klassen
## für beide Nationen, Reaktionsfenster, Nachschub-KI fährt nach Bedarf, Platzleitung repariert und baut
## Flak nach Treffer, Einsatzleiter forscht/setzt Schwerpunkte, Angriffe alle 8–12 min mit Sammeln
## ≥ 2 min, Ziele nur aus dem Wissen, ganze Partie (Kartendaten) läuft.

const SUITE := "fast"
const TEST_SUITES := {"test_ai_nation_full_match": "slow", "test_raid_interval_10_seeds": "slow", "test_balance_supply_ai": "slow"}

var sim: RoleSim
var host: Node


func after_each() -> void:
	if sim != null:
		sim.free_nodes()
		sim = null


func _sim(seed := 1, flights := true) -> RoleSim:
	MatchRules.match_seed = seed
	sim = RoleSim.new()
	host = Node.new()
	world.add_child(host)
	sim.build(host, load("res://world/terrain/data/terrain_main.res"))
	sim.simulate_flights = flights
	return sim


func test_reaction_time_window() -> Array:
	_sim()
	var b: RoleBrain = sim.ais[Nations.RED].brains[RoleService.Role.SUPPLY]
	var gaps := []
	var last := b.next_decision_s
	for i in 300:
		sim.clock.advance_steps(1)
		if b.next_decision_s != last:
			gaps.append(b.next_decision_s - float(sim.clock.step_index))
			last = b.next_decision_s
	var ok := gaps.size() >= 2
	for g in gaps:
		ok = ok and g >= 60.0 and g <= 120.0
	return [ok, "Abstände der Entscheidungen %s s" % [gaps]]


func test_supply_brain_dispatches_on_need() -> Array:
	_sim(1, false)
	var ne := sim.eco.nation(Nations.BLUE)
	var fs := ne.first_of(&"fuel_store")
	Goods.take(ne.store(fs.id), Goods.AVGAS, 3800.0)     # Tanklager fast leer
	var departed := []
	EconomyEvents.bus().convoy_event.connect(func(id, k):
		if k == &"departed":
			var c := sim.cs.get_convoy(id)
			if c.nation_id == Nations.BLUE:
				departed.append([sim.clock.step_index, c.to_store]))
	sim.clock.advance_steps(300)
	var to_fuel := departed.filter(func(d): return d[1] == fs.id).size()
	var by_ai := sim.rs.action_log.filter(func(e): return e.kind == RoleCommand.DISPATCH_CONVOY and e.peer == 0 and e.ok).size()
	# Mensch übernimmt: KI fährt nicht mehr
	sim.rs.request_take(1, Nations.BLUE, RoleService.Role.SUPPLY)
	var n0 := sim.rs.action_log.filter(func(e): return e.kind == RoleCommand.DISPATCH_CONVOY and e.nation == Nations.BLUE).size()
	Goods.take(ne.store(ne.first_of(&"ammo_bunker").id), Goods.AMMO_792, 20000.0)
	sim.clock.advance_steps(400)
	var n1 := sim.rs.action_log.filter(func(e): return e.kind == RoleCommand.DISPATCH_CONVOY and e.nation == Nations.BLUE).size()
	var ok: bool = to_fuel >= 1 and by_ai >= 1 and n1 == n0
	return [ok, "Abfahrten zum Tanklager %d (KI-Befehle %d), nach Übernahme durch Mensch KI-Befehle +%d" % [to_fuel, by_ai, n1 - n0]]


func test_field_brain_repairs_by_weight() -> Array:
	_sim(1, false)
	var ne := sim.eco.nation(Nations.RED)
	var ref := ne.first_of(&"refinery")
	var saw := ne.first_of(&"sawmill")
	for s in [saw, ref]:
		s.take_damage(DamageEvent.make(s.id, DamageEvent.Kind.BLAST, s.hp_max() * 0.5))
	sim.clock.advance_steps(130)
	var q: Array = sim.bs.queue_of(Nations.RED)
	var ids := q.map(func(o): return o.target_id)
	var ok: bool = ids.size() >= 2 and ids.find(ref.id) < ids.find(saw.id) and ids.find(saw.id) >= 0
	return [ok, "Bauliste Rot: %s (Raffinerie vor Sägewerk)" % [ids]]


func test_reaction_after_hit() -> Array:
	_sim(1, false)
	var ne := sim.eco.nation(Nations.RED)
	var ref := ne.first_of(&"refinery")
	var ev := DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 1600.0)
	ev.attacker_nation = Nations.BLUE
	sim.reg.apply_damage(ev)
	sim.clock.advance_steps(1)
	var sp := sim.planners[Nations.RED]
	var patrol := sp.active().filter(func(s): return s.kind == Sortie.Kind.PATROL).size()
	sim.clock.advance_steps(250)
	var flak := false
	for o in sim.bs.queue_of(Nations.RED):
		flak = flak or (o.kind == BuildOrder.Kind.NEW_BUILD and o.def_id == &"flak_position")
	var ok: bool = patrol == 1 and flak
	return [ok, "Patrouille %d, Flak-Neubau in der Bauliste %s" % [patrol, flak]]


func test_command_brain_research_and_recon_focus() -> Array:
	_sim(1, false)
	sim.clock.advance_steps(200)
	var ne := sim.eco.nation(Nations.RED)
	var d: RoleDesk.NationDesk = sim.desk.desk(Nations.RED)
	var f1: Dictionary = d.focus[1]
	var ok: bool = ne.research.current == &"high_octane" and not f1.is_empty() and int(f1.target_id) == 0 \
		and sim.intel.intel(Nations.RED).known_ids().is_empty()
	return [ok, "Forschung %s, Schwerpunkt 2 auf Suchgebiet %s, Rot kennt %d Ziele" % [ne.research.current,
		f1.get("pos", "-"), sim.intel.intel(Nations.RED).known_ids().size()]]


func test_raids_need_knowledge_and_rally() -> Array:
	_sim(3, false)
	var ann := []
	EconomyEvents.bus().raid_announced.connect(func(n, hint, eta): ann.append([n, hint, eta]))
	sim.clock.advance_steps(int(SquadronPlanner.protection_end_s()) + 200)
	var before := sim.planners[Nations.RED].raid_times.size()
	var recon := sim.planners[Nations.RED].sorties.filter(func(s): return s.kind == Sortie.Kind.RECON_FLIGHT).size()
	# Rot entdeckt die blaue Raffinerie -> nächster Angriff geht dorthin
	var ref := sim.eco.nation(Nations.BLUE).first_of(&"refinery")
	sim.intel.observe(Nations.RED, ref.position + Vector3(0, 800, 0), 800.0)
	sim.clock.advance_steps(13 * 60)
	var sp := sim.planners[Nations.RED]
	var strikes := sp.sorties.filter(func(s): return s.kind == Sortie.Kind.STRIKE)
	var ok: bool = before == 0 and recon >= 1 and not strikes.is_empty() and strikes[0].target_id == ref.id \
		and strikes[0].rally_s >= 120.0 and strikes[0].loadout == StoresState.Loadout.JABO_HEAVY
	var red_ann := ann.filter(func(a): return a[0] == Nations.RED)
	ok = ok and not red_ann.is_empty() and float(red_ann[0][2]) >= 120.0 and red_ann[0][1] == &"refinery"
	return [ok, "ohne Wissen %d Angriffe / %d Aufklärer, danach Angriff auf Raffinerie, Sammeln %.0f s, Meldungen %s" % [before,
		recon, strikes[0].rally_s if not strikes.is_empty() else -1.0, red_ann]]


func test_same_classes_and_no_bonus() -> Array:
	_sim()
	var names := func(ai: NationAI) -> Array:
		return ai.brains.keys().map(func(k): return (ai.brains[k] as RoleBrain).get_script().get_global_name())
	var same: bool = names.call(sim.ais[0]) == names.call(sim.ais[1])
	var b := sim.eco.nation(Nations.BLUE)
	var r := sim.eco.nation(Nations.RED)
	var eq: bool = b.aircraft.ready == r.aircraft.ready and b.structures.size() == r.structures.size() \
		and absf(b.stock(Goods.AVGAS) - r.stock(Goods.AVGAS)) < 1.0 and sim.planners[0].get_script() == sim.planners[1].get_script()
	return [same and eq, "gleiche Klassen %s, gleiche Startdaten %s" % [same, eq]]


func test_workshop_orders_loadout_for_sortie() -> Array:
	_sim(1, false)
	sim.rs.request_take(5, Nations.RED, RoleService.Role.WORKSHOP)
	sim.rs.release(5, Nations.RED, RoleService.Role.WORKSHOP)
	var sp := sim.planners[Nations.RED]
	var ref := sim.eco.nation(Nations.BLUE).first_of(&"refinery")
	sim.intel.observe(Nations.RED, ref.position + Vector3(0, 800, 0), 800.0)
	var s := Sortie.new()
	s.kind = Sortie.Kind.STRIKE
	s.target_id = ref.id
	s.loadout = StoresState.Loadout.JABO_HEAVY
	s.window_start_s = 10000.0
	s.aircraft_ids = PackedInt32Array([21, 22])
	sp.add(s)
	var kinds := []
	sim.rs.command_queued.connect(func(_q, n, role, _p, cmd):
		if n == Nations.RED and role == RoleService.Role.WORKSHOP:
			kinds.append([cmd.kind, cmd.get("aircraft_id", 0), cmd.get("loadout", -1)]))
	sim.clock.advance_steps(250)
	var ok: bool = kinds.size() == 2 and kinds[0] == [RoleCommand.SET_LOADOUT, 21, StoresState.Loadout.JABO_HEAVY]
	return [ok, "Werkstatt-KI: %s" % [kinds]]


func test_ai_nation_full_match() -> Array:
	MatchRules.tempo = MatchRules.Tempo.SCHNELL
	_sim(1, true)
	var res := sim.run(75.0)
	var ok := true
	var info := []
	for n in Nations.COUNT:
		var r: Dictionary = res[n]
		ok = ok and int(r.raids) >= 5 and int(r.tier) >= 2 and int(r.known_enemy) >= 4 and int(r.build_orders) >= 1
		info.append("%s: %d Angriffe (alle %.1f min), Stufe %d, kennt %d, Bauaufträge %d, KK %.0f" % [Nations.display_name(n),
			r.raids, r.raid_interval_min, r.tier, r.known_enemy, r.build_orders, r.war_power])
	ok = ok and int(res.strikes) >= 5
	return [ok, "; ".join(info) + "; Treffer %d, Aufklärer %d, Ende %s" % [res.strikes, res.recon, res.match]]


func test_raid_interval_10_seeds() -> Array:
	var means := []
	for seed in range(1, 11):
		_sim(seed, true)
		var res := sim.run(75.0)
		means.append(float(res[Nations.RED].raid_interval_min))
		sim.free_nodes()
		sim = null
	var avg := 0.0
	for m in means:
		avg += m
	avg /= means.size()
	return [avg >= 8.0 and avg <= 12.0, "mittlerer Abstand Rot %.1f min (Seeds %s)" % [avg, means.map(func(x): return snappedf(x, 0.1))]]


## Balance-Prüfwerte plan_m4 §6 mit der Nachschub-KI (ohne Flüge, ungestört): keine Fehlmengen am Platz,
## Bunker-Munition und Flak-Lager im Band, kein Platz-Lager über 90 % (Prüfwert d). Bekannte Abweichungen
## (Depot, Flugbenzin-Tiefpunkt, Bomben) stehen in docs/m4_vertrag.md §10 R3.
func test_balance_supply_ai() -> Array:
	_sim(1, false)
	var res := sim.run(75.0)
	var ok := sim.shortfall.is_empty()
	var info := []
	for n in Nations.COUNT:
		var rng: Dictionary = sim.fill_range.get(n, {})
		for k in ["ammo_bunker.7.92mm", "flak_store.20mm"]:
			var r: Array = rng.get(k, [0.0, 1.0])
			ok = ok and r[0] >= 0.25 and r[1] <= 0.9
		for k in rng:
			if String(k).begins_with("depot."):
				continue
			ok = ok and float(rng[k][1]) <= 0.9
		info.append("%s außerhalb: %s" % [Nations.display_name(n), res[n].outside])
	return [ok, "Fehlmengen %s; %s" % [sim.shortfall, "; ".join(info)]]
