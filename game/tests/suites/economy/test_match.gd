extends TestSuite
## Paket W4 (docs/m4_vertrag.md §3.6/§3.7/§6): Forschung, Tier-II-Bonus, Kriegskraft, Partie
## (Schutzphase, Kapitulation, Zeitlimit) und Balance-Lauf (tools/economy_sim.gd, plan_m4 §6).

const SUITE := "fast"

var eco: Economy
var md: MatchDirector
var clock: SimClock


func _setup(with_clock := true) -> void:
	var reg := GroundTargetRegistry.new()
	world.add_child(reg)
	eco = Economy.new()
	world.add_child(eco)
	clock = SimClock.new()
	world.add_child(clock)
	eco.setup(null, clock if with_clock else null)
	md = MatchDirector.new()
	world.add_child(md)
	md.setup(eco, clock if with_clock else null)


func test_research_36min() -> Array:
	_setup()
	var ne := eco.nation(Nations.RED)
	var order: Array[StringName] = [&"high_octane", &"belt_production", &"convoy_command", &"tier2"]
	var reached := -1
	for s in 45 * 60:
		if ne.research.current == &"":
			for id in order:
				if ne.research.can_choose(id):
					ne.research.choose(id)
					break
		clock.advance_steps(1)
		if ne.research.tier >= 2 and reached < 0:
			reached = clock.step_index
	var m := reached / 60.0
	var ok: bool = m >= 33.0 and m <= 40.0 and ne.research.nodes.size() == 10 and ne.research.is_done(&"tier2") \
		and is_equal_approx(ne.research.mul(&"refinery", &"output.aviation"), 1.25)
	return [ok, "Übergang Tier II nach %.1f min (Soll 33–40), Knoten %s" % [m, ne.research.done]]


func test_tech_flow_discount() -> Array:
	_setup(false)
	var blue := eco.nation(Nations.BLUE).research
	var red := eco.nation(Nations.RED).research
	var c0 := red.current_cost(&"high_octane")
	blue.choose(&"high_octane")
	blue.add_points(60.0)
	var c1 := red.current_cost(&"high_octane")
	red.choose(&"high_octane")
	red.add_points(41.0)
	var ok: bool = c0 == 60.0 and is_equal_approx(c1, 42.0) and blue.is_done(&"high_octane") and not red.is_done(&"high_octane")
	red.add_points(1.0)
	ok = ok and red.is_done(&"high_octane") and is_equal_approx(red.spent, 42.0)
	# Wechsel mitten im Knoten gibt Fortschritt als Punkte zurück
	red.choose(&"belt_production")
	red.add_points(30.0)
	red.choose(&"convoy_command")
	ok = ok and is_equal_approx(red.progress, 30.0) and is_equal_approx(red.spent, 72.0)
	return [ok, "Kosten Rot %.0f -> %.0f FP (Blau hat den Knoten), Wechsel behält %.0f FP" % [c0, c1, red.progress]]


func test_tier2_bonus_and_radio() -> Array:
	_setup(false)
	var rr := RadioReports.new()
	world.add_child(rr)
	var ev := []
	EconomyEvents.bus().tier_reached.connect(func(n, t): ev.append([n, t]))
	var r := eco.nation(Nations.BLUE).research
	var before := WarPower.value_of(eco.nation(Nations.BLUE))
	for id in [&"high_octane", &"belt_production", &"flak_director"]:
		r.choose(id)
		r.add_points(60.0)
	var blocked := not r.can_choose(&"weapon_20")
	r.choose(&"tier2")
	r.add_points(180.0)
	var after := WarPower.value_of(eco.nation(Nations.BLUE))
	var recv := rr.reports.filter(func(x): return x.key == &"tier_reached").map(func(x): return x.nation)
	var ok: bool = r.tier == 2 and ev == [[Nations.BLUE, 2]] and absf(after - before - 15.0 - 10.0) < 0.5 \
		and recv == [Nations.BLUE, Nations.RED] and blocked
	return [ok, "Stufe %d, Kriegskraft %.1f -> %.1f (Bonus 15 + Forschung 10), Funk an %s" % [r.tier, before, after, recv]]


func test_weapon_unlock_hook() -> Array:
	_setup(false)
	var r := eco.nation(Nations.BLUE).research
	var none := r.unlocked_weapons().is_empty()
	r.choose(&"weapon_127")
	r.add_points(90.0)
	var w1 := r.unlocked_weapons().duplicate()
	r.choose(&"weapon_20")
	r.add_points(120.0)
	var w2 := r.unlocked_weapons()
	return [none and w1 == [&"12.7mm"] and w2 == [&"12.7mm", &"20mm"], "freigeschaltet %s -> %s" % [w1, w2]]


func test_war_power_drops_on_hit() -> Array:
	_setup()
	clock.advance_steps(5)
	var ne := eco.nation(Nations.RED)
	var k0 := ne.war_power
	var ref := ne.first_of(&"refinery")
	ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 2000.0))
	var k_now := WarPower.value_of(ne)
	clock.advance_steps(1)
	var k1 := ne.war_power
	var depot := ne.first_of(&"depot")
	depot.take_damage(DamageEvent.make(depot.id, DamageEvent.Kind.BLAST, 5000.0))
	clock.advance_steps(1)
	var k2 := ne.war_power
	var ok: bool = k_now < k0 - 1.0 and absf(k1 - k_now) < 0.5 and k2 < k1 - 2.0 and ne.war_power_peak >= k0
	return [ok, "Kriegskraft %.1f -> sofort %.1f (Raffinerie beschädigt) -> %.1f (Depot zerstört), Höchst %.1f" % [k0, k_now, k2, ne.war_power_peak]]


func test_capitulation_10min() -> Array:
	_setup()
	clock.advance_steps(60)
	var ne := eco.nation(Nations.RED)
	var peak := ne.war_power_peak
	for s in ne.structures:
		s.take_damage(DamageEvent.make(s.id, DamageEvent.Kind.BLAST, 99999.0))
	ne.aircraft.ready = 0
	clock.advance_steps(9 * 60)
	var still := md.phase != MatchDirector.Phase.ENDED
	clock.advance_steps(65)
	var ok: bool = still and md.phase == MatchDirector.Phase.ENDED and md.winner == Nations.BLUE and md.end_reason == &"capitulation" \
		and ne.war_power < 0.25 * peak
	return [ok, "Rot %.1f von Höchst %.1f, nach 9 min noch Partie %s, Ende %s Sieger %d" % [ne.war_power, peak, still, md.end_reason, md.winner]]


func test_time_limit_winner() -> Array:
	MatchRules.time_limit_min = 3.0
	_setup()
	var ended := []
	EconomyEvents.bus().match_ended.connect(func(w, r): ended.append([w, r]))
	var b := eco.nation(Nations.BLUE).first_of(&"oil_field")
	b.take_damage(DamageEvent.make(b.id, DamageEvent.Kind.BLAST, 99999.0))
	clock.advance_steps(179)
	var before := md.phase != MatchDirector.Phase.ENDED
	clock.advance_steps(1)
	var left := md.time_left_s(clock.sim_time())
	var ok: bool = before and ended == [[Nations.RED, &"time_limit"]] and left == 0.0
	return [ok, "Ende %s nach %d s, Kriegskraft Blau %.1f / Rot %.1f" % [ended, clock.step_index,
		eco.nation(0).war_power, eco.nation(1).war_power]]


func test_protection_phase() -> Array:
	_setup()
	var reg := GroundTargetRegistry.current
	var p0 := [md.is_protected(Nations.RED, Nations.BLUE), md.is_protected(Nations.BLUE, Nations.RED)]
	# Blau greift Rot an (Bodentreffer) -> Blau verliert seinen eigenen Schutz, Rot behält ihn
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	reg.apply_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BULLET, 10.0, &"7.92mm", 3, Nations.BLUE))
	var p1 := [md.is_protected(Nations.RED, Nations.BLUE), md.is_protected(Nations.BLUE, Nations.RED)]
	clock.advance_steps(int(MatchRules.protection_min * 60.0))
	var p2 := [md.is_protected(Nations.RED, Nations.BLUE), md.phase]
	Authority.simulate_client = true
	md.notify_attack(Nations.RED)
	Authority.simulate_client = false
	var ok: bool = p0 == [true, true] and p1 == [true, false] and p2 == [false, MatchDirector.Phase.RUNNING] \
		and not md.protection_broken.has(Nations.RED)
	return [ok, "Schutz Rot/Blau %s -> nach Blau-Angriff %s -> nach 10 min %s" % [p0, p1, p2]]


func test_choose_research_via_role_service() -> Array:
	_setup(false)
	var rs := RoleService.new()
	world.add_child(rs)
	eco.register_handlers(rs)
	var a := rs.submit(0, Nations.BLUE, RoleService.Role.COMMAND, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = &"rapid_build"}))
	var b := rs.submit(0, Nations.RED, RoleService.Role.WORKSHOP, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = &"tier2"}))
	rs.drain()
	Authority.simulate_client = true
	var c := eco.nation(Nations.RED).research.choose(&"high_octane")
	Authority.simulate_client = false
	var log_ok: Array = rs.action_log.map(func(e): return e.ok)
	var ok: bool = a == RoleService.Result.OK and b == RoleService.Result.OK and log_ok == [true, false] \
		and eco.nation(Nations.BLUE).research.current == &"rapid_build" and not c
	return [ok, "Einsatzleiter/Werkstatt %s, Client %s" % [log_ok, c]]


## Balance-Lauf (plan_m4 §6): 75 min ungestört – kein Platz ohne Flugbenzin, Meilenstein 33–40 min,
## Ende nach Zeitlimit; Raffinerie zerstört -> Depot-Flugbenzin binnen 10 min unter 2.000 l.
func test_balance_economy_sim() -> Array:
	var td: TerrainData = load("res://world/terrain/data/terrain_main.res")
	var res := []
	for scen in ["ruhig", "raffinerie"]:
		EntityIds.reset()
		EconomyEvents.reset()
		var host := Node.new()
		world.add_child(host)
		var sim := EconomySim.new()
		sim.build(host, td)
		if scen == "raffinerie":
			sim.events = [{t_s = 1200, nation = Nations.RED, kind = &"destroy", what = &"refinery"},
				{t_s = 1320, nation = Nations.RED, kind = &"lose_convoy", what = &""}]
		var sm := sim.run(75.0)
		res.append([sm, sim.shortfall.duplicate(), sim.depot_avgas.duplicate(true), sim.lost_convoys.duplicate()])
		sim.free_nodes()
		host.free()
	var q: Dictionary = res[0][0]
	var ok: bool = not res[0][1].has("0|aviation") and not res[0][1].has("1|aviation") \
		and q[0].tier2_min >= 33.0 and q[0].tier2_min <= 40.0 and q[1].tier2_min >= 33.0 and q[1].tier2_min <= 40.0 \
		and q.match == [MatchDirector.Phase.ENDED, q.match[1], "time_limit"]
	# Raffinerie zerstört (min 20, Wiederaufbau 15 min + Anfahrt): Depot-Flugbenzin steigt bis min 35
	# nicht mehr und liegt dann um bzw. unter 2.000 l (Prüfwert b, siehe Vertrag §10 W4).
	var av: Array = res[1][2].get(Nations.RED, [])
	var at20: float = av[19]
	var max_20_35: float = av.slice(20, 35).max()
	ok = ok and max_20_35 <= at20 + 1.0 and av[34] <= 2200.0 and not res[1][3].is_empty()
	return [ok, "ruhig: Tier II %.1f/%.1f min, Fehlmengen %s, Ende %s; Raffinerie Rot: Depot %.0f l (min 20) -> max %.0f l bis min 35, Kolonne verloren %s" % [
		q[0].tier2_min, q[1].tier2_min, res[0][1], q.match, at20, max_20_35, res[1][3]]]
