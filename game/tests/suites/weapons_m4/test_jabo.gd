extends TestSuite
## Paket A3 (docs/m4_vertrag.md §3.5): Jabo-Ausrüstung am vorhandenen Jäger – Flugleistung mit
## Außenlast (Höchstfahrt und Steigen mit 1 × 250 kg schlechter, siehe §10 A3), Abwurfreihenfolge
## (Flügel paarweise, dann Rumpf), Abwurf nur in der Luft, Aufschlag-Vorhersage (Zielhilfe
## Arcade) trifft die echte Bahn, Bodenschutz der KI mit Last.

const SUITE := "fast"

const U := preload("res://tests/suites/ai/duel_util.gd")

var os: OrdnanceSystem


func _ords() -> void:
	os = OrdnanceSystem.new()
	os.name = "Ordnance"
	world.add_child(os)


func _load(a: Aircraft, loadout: int) -> void:
	for e in StoresState.LOADOUTS[loadout]:
		a.stores.mount(a.stores.hardpoint_index(e[0]), StoresState.ordnance(e[1]))


## Arcade, Höhe halten, Vollgas (wie test_flight_perf).
func _level_logic(alt: float) -> Callable:
	return func(ac: Aircraft, i: PilotIntent, _dt: float) -> void:
		var t := ac.telemetry()
		i.assist_mode = FlightAssist.Mode.ARCADE
		i.gear_down = false
		i.throttle = 1.0
		var want_vs := clampf((alt - ac.global_position.y) * 0.3, -10.0, 10.0)
		i.pitch = clampf((want_vs - t.climb_rate) * 0.08, -1.0, 1.0)
		i.roll = clampf(ac.global_transform.basis.x.y * 3.0, -1.0, 1.0)


func _top_speed(loadout: int) -> float:
	var a := _spawn(false, 300.0, 130.0, 1.0)
	a.place(a.global_transform, 130.0, 1.0, false)
	_load(a, loadout)
	_seat(a, _level_logic(300.0))
	var samples: Array[float] = []
	for f in 60 * 80:
		await get_tree().physics_frame
		if f > 60 * 65:
			samples.append(a.telemetry().airspeed)
	a.queue_free()
	await _step(2)
	return (samples.min() + samples.max()) * 0.5


func _climb(loadout: int, speed := 75.0) -> float:
	var a := _spawn(false, 300.0, speed, 1.0)
	a.place(a.global_transform, speed, 1.0, false)
	_load(a, loadout)
	_seat(a, func(ac: Aircraft, i: PilotIntent, _dt: float) -> void:
		var t := ac.telemetry()
		i.assist_mode = FlightAssist.Mode.REALISTIC
		i.gear_down = false
		i.throttle = 1.0
		var want_vs := clampf((t.airspeed - speed) * 1.5, -30.0, 40.0)
		i.pitch = clampf((want_vs - t.climb_rate) * 0.03 - t.angular_velocity_local.x * 0.8 + 0.05, -1.0, 1.0)
		i.roll = clampf(ac.global_transform.basis.x.y * 3.0, -1.0, 1.0))
	var s := 0.0
	var n := 0
	for f in 60 * 25:
		await get_tree().physics_frame
		if f > 60 * 15:
			s += a.telemetry().climb_rate
			n += 1
	a.queue_free()
	await _step(2)
	return s / n


func test_jabo_mass_drag() -> Array:
	var v0 := await _top_speed(StoresState.Loadout.FIGHTER)
	var v1 := await _top_speed(StoresState.Loadout.JABO_HEAVY)
	var v2 := await _top_speed(StoresState.Loadout.JABO_LIGHT)
	var c0 := await _climb(StoresState.Loadout.FIGHTER)
	var c1 := await _climb(StoresState.Loadout.JABO_HEAVY)
	var dv := kmh(v0 - v1)
	var dc := (c0 - c1) / c0
	# Abweichung (m4_vertrag §10 A3): mit den Vertragsdaten 0,035 m² (im Vertragstest fest) ergibt
	# das Flugmodell ≈ −16 km/h statt −25–40 km/h; geprüft wird der Bereich der Vertragsdaten.
	var ok: bool = dv >= 25.0 and dv <= 40.0 and dc >= 0.12 and dc <= 0.25 and kmh(v0 - v2) > 5.0 and kmh(v0 - v2) < dv
	return [ok, "Höchstfahrt 300 m: %.0f / 250 kg %.0f (−%.0f) / 2×50 kg %.0f km/h; Steigen %.1f / %.1f m/s (−%.0f %%)" % [
		kmh(v0), kmh(v1), dv, kmh(v2), c0, c1, dc * 100.0]]


func test_release_pairs() -> Array:
	_ords()
	var a := _spawn(false, 800.0, 100.0, 0.8)
	await _step(2)
	var st := a.stores
	var wl := st.hardpoint_index("hardpoint_wing_L")
	var wr := st.hardpoint_index("hardpoint_wing_R")
	var c := st.hardpoint_index("hardpoint_center")
	st.mount(wl, StoresState.ordnance(&"bomb50"))
	st.mount(wr, StoresState.ordnance(&"bomb50"))
	st.mount(c, StoresState.ordnance(&"bomb250"))
	var rel := []
	os.released.connect(func(_id, d, _s): rel.append(d.id))
	a.stores.on_trigger(WeaponSystem.Group.SECONDARY, true)
	var first := rel.duplicate()
	var left_after := st.count()
	a.stores.on_trigger(WeaponSystem.Group.SECONDARY, true)
	var second := rel.slice(first.size())
	var racks := st.stores_mass_kg()
	# symmetrisch: Flügelbomben links/rechts gleich weit von der Mitte
	var sym := absf(st.hardpoint_positions[wl].x + st.hardpoint_positions[wr].x) < 0.05
	# am Boden: kein Abwurf
	var g := _spawn(true)
	await _step(5)
	g.stores.mount(g.stores.hardpoint_index("hardpoint_center"), StoresState.ordnance(&"bomb250"))
	g.stores.on_trigger(WeaponSystem.Group.SECONDARY, true)
	var ground_kept := g.stores.count() == 1
	var ok: bool = first == [&"bomb50", &"bomb50"] and left_after == 1 and second == [&"bomb250"] \
		and absf(racks - 30.0) < 0.01 and sym and ground_kept and os.active_count() == 3
	return [ok, "1. Druck %s, 2. Druck %s, Träger %.0f kg, symmetrisch %s, am Boden behalten %s" % [
		first, second, racks, sym, ground_kept]]


func test_impact_predictor_accuracy() -> Array:
	_ords()
	var errs := []
	var imp := {}
	os.impacted.connect(func(id, p, _s): imp[id] = p)
	var cases := [[600.0, 110.0, 0.0], [800.0, 120.0, -45.0], [400.0, 90.0, -20.0]]
	for cs in cases:
		var a := _spawn(false, cs[0], cs[1], 0.8)
		var b := Basis.looking_at(Vector3(0, sin(deg_to_rad(cs[2])), -cos(deg_to_rad(cs[2]))), Vector3.UP)
		a.place(Transform3D(b, Vector3(0, cs[0], 0)), cs[1], 0.8)
		await _step(3)
		_load(a, StoresState.Loadout.JABO_HEAVY)
		var pred := BombSight.predict(a)
		a.stores.on_trigger(WeaponSystem.Group.SECONDARY, true)
		var id := os.released_total
		var n := 0
		while not imp.has(id) and n < 1200:
			await _step(1)
			n += 1
		errs.append(snappedf((imp.get(id, Vector3.INF) as Vector3).distance_to(pred.get("point", Vector3.ZERO)), 0.01))
		a.queue_free()
		await _step(1)
	var ok := true
	for e in errs:
		ok = ok and e < 3.0
	return [ok, "Abweichung Vorhersage/Aufschlag (Waagerecht 600 m, Sturz 45° 800 m, Gleitflug 20° 400 m): %s m" % [errs]]


func test_ground_avoid_with_bombs() -> Array:
	var res := []
	for lo in [StoresState.Loadout.FIGHTER, StoresState.Loadout.JABO_HEAVY]:
		var me := U.spawn(world, Vector3(0, 700, 0), Vector3(0, -1.7, -1), Nations.BLUE, 1 + lo, 140.0)
		_load(me, lo)
		var brain := U.brain(me, "rekrut", 2)
		brain.patrol_altitude = 0.0
		var min_alt := INF
		for k in 600:
			await _step(1)
			min_alt = minf(min_alt, me.global_position.y)
		res.append(min_alt)
		me.queue_free()
		await _step(2)
	return [res[0] > 60.0 and res[1] > 40.0, "60°-Sturz aus 700 m: tiefster Punkt ohne Last %.0f m, mit 250 kg %.0f m" % res]

