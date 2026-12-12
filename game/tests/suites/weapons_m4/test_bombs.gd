extends TestSuite
## Paket A2 (docs/m4_vertrag.md §3.5): Bomben-Simulation (Eigenschaden: Zünder 0,5 s, die Maschine
## ist dann ≈ 50 m weiter – nur ein sehr tiefer Abwurf trifft die eigene Maschine) – Fallzeit, Sprengwirkung mit Abfall,
## Brücke mit einer 250-kg-Bombe, Raffinerie mit zwei, Aufschlag im Wasser, Eigenschaden bei zu
## tiefem Abwurf, Blindgänger, Server-Autorität, Determinismus.

const SUITE := "fast"

var reg: GroundTargetRegistry
var eco: Economy
var os: OrdnanceSystem


class WaterGround:
	extends RefCounted
	## Fluss bei 100 ≤ x ≤ 160 (Wasserspiegel 1 m über dem Grund 0 m, Flussbett −2 m).
	func height_at(x: float, _z: float) -> float:
		return -2.0 if x >= 100.0 and x <= 160.0 else 0.0

	func water_level_at(x: float, _z: float) -> float:
		return 1.0 if x >= 100.0 and x <= 160.0 else NAN


func _base(manual := true) -> void:
	reg = GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	world.add_child(reg)
	eco = Economy.new()
	eco.name = "Economy"
	world.add_child(eco)
	os = OrdnanceSystem.new()
	os.name = "Ordnance"
	world.add_child(os)
	if manual:
		os.set_physics_process(false)


## Bomben von Hand fortschreiben, bis keine mehr aktiv ist. Rückgabe: Ticks.
func _run_bombs(max_ticks := 6000) -> int:
	var n := 0
	while os.active_count() > 0 and n < max_ticks:
		os.step(1.0 / 60.0)
		n += 1
	return n


func test_bomb_fall_time() -> Array:
	_base()
	var b250 := StoresState.ordnance(&"bomb250")
	var b50 := StoresState.ordnance(&"bomb50")
	var t_imp := {}
	os.impacted.connect(func(id, _p, _s): t_imp[id] = true)
	var res := []
	for d in [b250, b50]:
		var ticks := 0
		var id := os.release(null, d, Vector3(0, 1000, 0), Vector3.ZERO)
		while not t_imp.has(id) and ticks < 3000:
			os.step(1.0 / 60.0)
			ticks += 1
		res.append(ticks / 60.0)
		_run_bombs()
	var pred := [OrdnanceSystem.fall_time(b250, 1000.0), OrdnanceSystem.fall_time(b50, 1000.0)]
	var ok: bool = absf(res[0] - 14.5) <= 14.5 * 0.05 and absf(res[1] - 14.5) <= 14.5 * 0.05 \
		and absf(res[0] - pred[0]) < 0.05 and absf(res[1] - pred[1]) < 0.05 and os.detonations == 2
	return [ok, "Fallzeit 1.000 m: 250 kg %.2f s (Vorhersage %.2f), 50 kg %.2f s (%.2f), Soll 14,5 s ±5 %%" % [
		res[0], pred[0], res[1], pred[1]]]


func test_blast_falloff() -> Array:
	_base()
	var got := {}
	var ids := []
	for d in [0.0, 5.0, 10.0, 25.0, 39.0, 45.0]:
		var dd: float = d
		var t := reg.register_box(0, DamageEvent.TargetKind.VEHICLE, Nations.RED, GroundTargetRegistry.Armor.SOFT,
			Vector3(dd + 1.0, 0, -300), 0.0, Vector3(1, 1, 1), func(ev: DamageEvent): got[dd] = ev.amount; ev.applied = ev.amount)
		ids.append(t.id)
	var b250 := StoresState.ordnance(&"bomb250")
	var hits := os.blast(Vector3(0, 0, -300), b250, 3, Nations.BLUE)
	var exp := {0.0: 1600.0, 5.0: 1600.0, 10.0: 1600.0, 25.0: 800.0, 39.0: 1600.0 / 30.0}
	var ok: bool = hits == 5 and not got.has(45.0)
	for k in exp:
		ok = ok and got.has(k) and absf(float(got[k]) - float(exp[k])) < 0.5
	return [ok, "Abstand (Box) -> Schaden %s, Treffer %d" % [got, hits]]


func test_bridge_one_250kg() -> Array:
	_base()
	var br := eco.add_structure(Economy.load_def(&"creek_bridge"), Nations.RED, &"t_bridge", Vector3(0, 0, -400))
	var b250 := StoresState.ordnance(&"bomb250")
	# Nahtreffer: 8 m neben der Brücke (Boxrand), 300 m Höhe, 90 m/s Vorwärtsfahrt eingerechnet
	var aim := Vector3(br.def.footprint.x * 0.5 + 8.0, 0, -400)
	var pr := OrdnanceSystem.predict_impact(b250, Vector3(0, 300, 0), Vector3(0, 0, -90))
	var start := aim - Vector3(pr.point.x, 0, pr.point.z) + Vector3(0, 300, 0)
	var surf := []
	os.impacted.connect(func(_id, _p, s): surf.append(s))
	os.release(null, b250, start, Vector3(0, 0, -90))
	_run_bombs()
	var bridge_dead := br.state == Structure.State.DESTROYED
	# 50 kg im gleichen Abstand reicht nicht
	var br2 := eco.add_structure(Economy.load_def(&"creek_bridge"), Nations.RED, &"t_bridge2", Vector3(500, 0, -400))
	os.release(null, StoresState.ordnance(&"bomb50"), Vector3(500 + br2.def.footprint.x * 0.5 + 8.0, 300, -400), Vector3.ZERO)
	_run_bombs()
	var ok: bool = bridge_dead and surf[0] == &"ground" and br2.state != Structure.State.DESTROYED
	return [ok, "250 kg 8 m neben der Brücke: zerstört %s (Aufschlag %s); 50 kg: Zustand %d, %.0f HP" % [
		bridge_dead, surf, br2.state, br2.hp]]


func test_refinery_two_hits() -> Array:
	_base()
	var ref := eco.add_structure(Economy.load_def(&"refinery"), Nations.RED, &"t_ref", Vector3(300, 0, -300))
	var b250 := StoresState.ordnance(&"bomb250")
	var surf := []
	os.impacted.connect(func(_id, _p, s): surf.append(s))
	os.release(null, b250, Vector3(305, 400, -300), Vector3.ZERO)
	_run_bombs()
	var st1 := ref.state
	os.release(null, b250, Vector3(290, 400, -295), Vector3.ZERO)
	_run_bombs()
	var ok: bool = st1 == Structure.State.DAMAGED and ref.state == Structure.State.DESTROYED and surf == [&"structure", &"structure"]
	return [ok, "Raffinerie nach 1 × 250 kg Zustand %d, nach 2 × %d (Aufschlag %s)" % [st1, ref.state, surf]]


func test_bomb_in_water() -> Array:
	_base()
	var old = WorldGround.provider
	var wg := WaterGround.new()
	WorldGround.set_provider(wg)
	var br := eco.add_structure(Economy.load_def(&"river_bridge"), Nations.RED, &"t_rbridge", Vector3(130, 0, -500))
	var surf := []
	var det := []
	os.impacted.connect(func(_id, p, s): surf.append([s, p.y]))
	os.detonated.connect(func(_id, p, _d, h): det.append(h))
	var b250 := StoresState.ordnance(&"bomb250")
	# Bombe ins Wasser 20 m neben der Brücke (Box 15 m breit): Sprengwirkung trifft die Brücke
	os.release(null, b250, Vector3(130, 200, -500 + 20.0 + br.def.footprint.z * 0.5), Vector3.ZERO)
	_run_bombs()
	var fx := CrashFx.impact(world, Vector3(130, 1, -470), false)
	var in_water := fx != null and fx.in_water
	WorldGround.provider = old
	var ok: bool = surf.size() == 1 and surf[0][0] == &"water" and absf(surf[0][1] - 1.0) < 0.01 and det == [1] \
		and br.hp < br.hp_max() and in_water
	return [ok, "Aufschlag %s, Treffer %s, Brücke %.0f/%.0f HP, Fontäne %s" % [surf, det, br.hp, br.hp_max(), in_water]]


func test_self_damage_low_release() -> Array:
	_base(false)
	var res := []
	for alt in [12.0, 300.0]:
		var a := _spawn(false, alt, 100.0, 0.8)
		await _step(2)
		var c := a.stores.hardpoint_index("hardpoint_center")
		a.stores.mount(c, StoresState.ordnance(&"bomb250"))
		var hp0: float = 0.0
		for z in DamageModel.Zone.COUNT:
			hp0 += a.damage.hp[z]
		a.stores.on_trigger(WeaponSystem.Group.SECONDARY, true)
		var n := 0
		while os.active_count() > 0 and n < 900:
			await _step(1)
			n += 1
		var hp1: float = 0.0
		for z in DamageModel.Zone.COUNT:
			hp1 += a.damage.hp[z]
		res.append(hp0 - hp1)
		a.queue_free()
		await _step(1)
	var ok: bool = res[0] > 0.0 and res[1] == 0.0 and os.released_total == 2 and os.detonations == 2
	return [ok, "Eigenschaden 250 kg aus 12 m: −%.0f HP, aus 300 m: −%.0f HP" % [res[0], res[1]]]


func test_dud_and_client() -> Array:
	_base()
	var ref := eco.add_structure(Economy.load_def(&"refinery"), Nations.RED, &"t_ref", Vector3(0, 0, -300))
	var b50 := StoresState.ordnance(&"bomb50")
	os.release(null, b50, Vector3(0, 200, -300), Vector3.ZERO, false)
	_run_bombs()
	var dud_ok := os.duds == 1 and os.detonations == 0 and ref.hp == ref.hp_max()
	Authority.simulate_client = true
	var rid := os.release(null, b50, Vector3(0, 200, -300), Vector3.ZERO)
	var bh := os.blast(ref.position, b50)
	Authority.simulate_client = false
	var ok: bool = dud_ok and rid == -1 and bh == 0 and os.active_count() == 0
	return [ok, "Blindgänger %s, Client: Abwurf %d, Sprengung %d" % [dud_ok, rid, bh]]


func _drop_run() -> int:
	EntityIds.reset()
	EconomyEvents.reset()
	EconomyEvents.bus().log_enabled = true
	_base()
	eco.add_structure(Economy.load_def(&"refinery"), Nations.RED, &"t_ref", Vector3(0, 0, -300))
	eco.add_structure(Economy.load_def(&"creek_bridge"), Nations.RED, &"t_br", Vector3(60, 0, -300))
	for i in 6:
		os.release(null, StoresState.ordnance(&"bomb50" if i % 2 == 0 else &"bomb250"),
			Vector3(i * 9.0, 350 + i * 13.0, -330), Vector3(0.7 * i, 0, 2.0 + i * 1.5))
	_run_bombs()
	var h := EconomyEvents.bus().log_hash()
	for n in [os, eco, reg]:
		n.free()
	return h


func test_bomb_determinism() -> Array:
	var h1 := _drop_run()
	var h2 := _drop_run()
	return [h1 == h2 and h1 != 0, "Log-Hash %d / %d" % [h1, h2]]
