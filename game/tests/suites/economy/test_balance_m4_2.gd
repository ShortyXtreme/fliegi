extends TestSuite
## M4.2 „Balance und Feinschliff“ (docs/m4_vertrag.md §12): Balance-Prüfwerte plan_m4 §6 (a)–(d) mit
## der echten Nachschub-KI (RoleSim ohne Flüge, BalanceProbe), Flugbenzin-Reserve am Platz-Tanklager
## (Ersatz wird getankt, Leistungsverlust wirkt) und Verbrauchsschätzung der Nachschub-KI.

const SUITE := "fast"
const TEST_SUITES := {"test_balance_checks_both_nations": "slow"}
const U := preload("res://tests/suites/ground_ops/job_util.gd")


## Platz-Tanklager der Wirtschaft hält die Flugbenzin-Reserve: darunter gibt der Tankwart Ersatz aus,
## die Maschine bekommt Ersatz in den Tank, die Motorleistung sinkt (FuelSystem.power_mul).
func test_avgas_reserve_refuels_ersatz() -> Array:
	var eco := Economy.new()
	world.add_child(eco)
	var s := eco.add_structure(Economy.load_def(&"fuel_store"), Nations.BLUE, &"t_fuel", Vector3(0, 0, 0))
	var fd: FuelDepot = eco.nation(Nations.BLUE).store(s.id) as FuelDepot
	var reserve := fd.reserve_l
	var above := fd.pick_grade()
	Goods.take(fd, Goods.AVGAS, fd.available(Goods.AVGAS) - reserve * 0.5)   # Raffinerie aus, Kolonne verloren
	var below := fd.pick_grade()
	var ers0 := fd.available(Goods.ERSATZ)
	var a := _spawn(true)
	a.damage.fuel.set_fraction(0.2)
	var board := U.make_board(world, MatchRules.GroundRealism.EINFACH)
	var ids := board.plan_service(a, fd, null, {"repair": false})
	U.run_job(board, board.get_job(ids[0]))
	await _step(2)
	var mix := a.damage.fuel.grade_mix
	var pm := a.damage.modifiers.engine_power_mul
	var used := ers0 - fd.available(Goods.ERSATZ)
	# ohne Ersatz im Lager: Flugbenzin unter der Reserve wird trotzdem ausgegeben (kein Stillstand)
	Goods.take(fd, Goods.ERSATZ, fd.available(Goods.ERSATZ))
	var last := fd.pick_grade()
	var m3 := FuelDepot.new()
	m3.draw(FuelSystem.GRADE_AVIATION, m3.available(FuelSystem.GRADE_AVIATION) - 100.0)
	var ok: bool = reserve >= 1000.0 and above == Goods.AVGAS and below == Goods.ERSATZ and used > 100.0 \
		and mix > 0.5 and pm < 0.95 and last == Goods.AVGAS and m3.pick_grade() == FuelSystem.GRADE_AVIATION
	eco.queue_free()
	return [ok, "Reserve %.0f l: darüber %s, darunter %s, getankt Ersatz %.0f l, Mischung %.2f, Leistung ×%.3f, ohne Ersatz %s, M3-Lager %s" % [
		reserve, above, below, used, mix, pm, last, m3.pick_grade()]]


## Nachschub-KI: Verbrauchsschätzung aus der beobachteten Abnahme, Fahrt bevor das Lager unter das
## Band fällt, Ladung bis zum Füllziel (nicht über 90 %), Flugzeugwerk nur mit freier Reserve-Kolonne.
func test_supply_brain_forecast() -> Array:
	MatchRules.match_seed = 1
	var sim := RoleSim.new()
	var host := Node.new()
	world.add_child(host)
	sim.build(host, load("res://world/terrain/data/terrain_main.res"))
	sim.simulate_flights = false
	sim.run(30.0)
	var b: SupplyBrain = sim.ais[Nations.RED].brains[RoleService.Role.SUPPLY]
	var ne := sim.eco.nation(Nations.RED)
	var fs := ne.first_of(&"fuel_store")
	var rate := b.rate_of(fs.id, Goods.AVGAS) * 3600.0
	var fills := BalanceProbe.fill(sim, Nations.RED, "fuel_store.aviation")
	var lo: float = Array(fills.slice(15)).min()
	var hi: float = Array(fills).max()
	var to_fuel := sim.departures.filter(func(d): return int(d[0]) == Nations.RED and d[2] == &"fuel_store")
	var load_l := float((to_fuel[0][3] as Dictionary).get(Goods.AVGAS, 0.0)) if not to_fuel.is_empty() else 0.0
	var ok := absf(rate / EconomySim.USE_PER_H[Goods.AVGAS] - 1.0) < 0.15 and lo >= 0.25 and hi <= 0.9 and load_l >= 1800.0
	sim.free_nodes()
	host.free()
	return [ok, "geschätzter Verbrauch %.0f l/h (Sim %.0f), Tanklager %d–%d %%, erste Fuhre %.0f l" % [
		rate, EconomySim.USE_PER_H[Goods.AVGAS], roundi(lo * 100.0), roundi(hi * 100.0), load_l]]


## (a)–(d) für beide Nationen, Seeds 1–2: ungestört alle Lager im Band 25–90 % ab Minute 15, keine Fehlmengen,
## Bomben 50 kg am Platz nie unter 4; Raffinerie zerstört + Kolonne verloren: Depot < 2.000 l binnen
## 13 min, Kolonne mit Ersatz, Platz tankt Ersatz nach 15–25 min; zwei Bunker-Kolonnen verloren: spürbare
## Teilbeladung (≥ 10 min) in der Stunde danach.
func test_balance_checks_both_nations() -> Array:
	var ok := true
	var info := []
	for seed in [1, 2]:
		for n in Nations.COUNT:
			for scen in ["ruhig", "raffinerie", "kolonnen"]:
				MatchRules.match_seed = seed
				EconomyEvents.reset()
				var sim := RoleSim.new()
				var host := Node.new()
				world.add_child(host)
				sim.build(host, load("res://world/terrain/data/terrain_main.res"))
				sim.simulate_flights = false
				sim.events = BalanceProbe.events(scen, n)
				sim.run(75.0)
				match scen:
					"ruhig":
						var r := BalanceProbe.eval_a(sim, seed, n)
						var good: bool = r[1] == "–" and int(r[3]) >= 4 and r[4] == "–"
						ok = ok and good
						if not good:
							info.append("%s/%d (a) %s, Bomben %d, Fehlmengen %s" % [Nations.display_name(n), seed, r[1], r[3], r[4]])
					"raffinerie":
						var r := BalanceProbe.eval_b(sim, seed, n)
						var low := int(String(r[1]).to_int()) if r[1] != "nie" else 99
						var ers := int(String(r[3]).to_int()) if r[3] != "nie" else 99
						var good: bool = low <= 13 and r[2] != "nie" and ers >= 15 and ers <= 25
						ok = ok and good
						info.append("%s/%d (b) Depot < 2.000 l nach %s, Ersatz-Kolonne %s, Platz tankt Ersatz %s" % [
							Nations.display_name(n), seed, r[1], r[2], r[3]])
					"kolonnen":
						var r := BalanceProbe.eval_c(sim, seed, n)
						ok = ok and int(r[2]) >= 10
						info.append("%s/%d (c) Teilbeladung %d min" % [Nations.display_name(n), seed, r[2]])
				sim.free_nodes()
				host.free()
	return [ok, "; ".join(info)]
