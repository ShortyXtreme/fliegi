extends TestSuite
## Schadensmodell P2/P3: Systeme (Kühler, Öl, Seile, Fahrwerk, Waffen) und Bauteile (Haut,
## Holm, Abtrennung mit Kaskade, Fassade der 7 Zonen). docs/recherche_schadensmodell.md §5.1.

const SUITE := "fast"
const Z := DamageModel.Zone
const S := DamageLayout.Sys


func _ac(nation := Nations.BLUE) -> Aircraft:
	var a := _spawn(true)
	a.nation_id = nation
	a.set_physics_process(false)
	return a


func _ammo(id: String) -> AmmoDef:
	return load("res://weapons/data/ammo/%s.tres" % id)


## Treffer durch einen Punkt (lokal) aus Richtung from.
func _shoot(a: Aircraft, ammo: AmmoDef, from: Vector3, aim: Vector3, seed: int, attacker: Node = null) -> DamageEvent:
	var h := a.damage.hitboxes.intersect_segment(aim + from.normalized() * 30.0, aim - from.normalized() * 30.0)
	if h.is_empty():
		return null
	return a.damage.apply_projectile(h, ammo, attacker, seed, ammo.ref_speed)


func test_layout_parts_and_systems() -> Array:
	var a := _ac()
	var L := a.damage.layout
	var ok: bool = L.parts.size() == 20 and L.systems.size() == S.COUNT
	for id in [&"wing_root_L", &"wing_outer_L", &"wingtip_L", &"aileron_L", &"flap_L", &"stab_R", &"elevator_R", &"fin", &"rudder", &"canopy"]:
		ok = ok and L.idx(id) >= 0
	var sub := L.subtree(L.idx(&"wing_root_L"))
	ok = ok and sub.size() == 5
	return [ok, "%d Bauteile, %d Systeme, Kaskade Flügelwurzel L -> %d Teile" % [L.parts.size(), L.systems.size(), sub.size()]]


## Kühler: 2 MG-Treffer -> Glykolleck -> Überhitzen (Kühlmodell M3.11) -> fest in 60–180 s Vollgas.
func test_radiator_leak_overheats() -> Array:
	var sim := TtkSim.new()
	sim.setup(world)
	var d := sim.aircraft.damage
	d.reset()
	var smk := _ammo("792_smk")
	var box := d.layout.systems[S.RADIATOR].box
	var aim := box.get_center()
	var n := 0
	var seed := 1
	while n < 2 and seed < 50:
		var before := d.sys_hp[S.RADIATOR]
		_shoot(sim.aircraft, smk, Vector3(0, -1, 0.05), aim, seed)
		if d.sys_hp[S.RADIATOR] < before:
			n += 1
		seed += 1
	var leak := d.coolant_leak
	var t := 0.0
	var tmax := 0.0
	while t < 400.0 and not d.is_disabled():
		sim.virtual_tick(1.0)
		t += 1.0
		tmax = maxf(tmax, sim.aircraft.flight.engine.coolant_temp)
	var ok: bool = n == 2 and d.coolant_leaking() == (d.coolant > 0.0) and leak > 0.3 and t >= 60.0 and t <= 180.0 \
		and tmax > 125.0 and d.disable_reason() == "Kühler"
	sim.free_aircraft()
	return [ok, "2 Kühlertreffer: Leck %.2f l/s, Höchsttemperatur %.0f °C, Motor fest nach %.0f s (%s)" % [leak, tmax, t, d.disable_reason()]]


func test_oil_leak_seizes() -> Array:
	var a := _ac()
	var d := a.damage
	d._damage_system(S.OIL, 30.0, null)
	var leak := d.oil_leak
	var t := 0.0
	while t < 600.0 and not d.engine_dead:
		d.tick(0.5)
		t += 0.5
	var ok: bool = not d.system_ok(S.OIL) and leak > 0.1 and d.engine_dead and t < 200.0 and d.oil <= 0.0
	return [ok, "Öltank zerstört: Leck %.2f l/s, fest nach %.0f s" % [leak, t]]


## Steuerseile einzeln: Querruder links lose, rechts heil; Höhenseil -> Abschuss (Steuerung).
func test_cables_single_axis() -> Array:
	var a := _ac()
	var e := _ac(Nations.RED)
	var d := a.damage
	var log := []
	CombatEvents.bus().aircraft_destroyed.connect(func(v, k, c): log.append(c))
	d._hrng.seed = 99
	d.apply_hit(Z.WING_L, 1.0, e)   # Kredit
	d._damage_system(S.CABLE_ROLL_L, 20.0, e)
	d._apply_modifiers()
	var ail_l := d.modifiers.control[5]
	var ail_r := d.modifiers.control[2]
	var alive := not d.is_destroyed
	d._damage_system(S.CABLE_YAW, 20.0, e)
	d._apply_modifiers()
	var rud := d.modifiers.control[8]
	var elev := d.modifiers.control[6]
	var alive2 := not d.is_destroyed
	d._damage_system(S.CABLE_PITCH, 20.0, e)
	d._apply_modifiers()
	d._check_destroyed()
	var ok: bool = ail_l == 0.0 and ail_r == 1.0 and alive and rud == 0.0 and elev == 1.0 and alive2 \
		and d.is_destroyed and log.size() == 1 and log[0] == CombatEvents.Cause.CONTROLS and d.critical_attacker == e
	return [ok, "Querruder L %.0f / R %.0f, Seitenruder %.0f, Höhenruder %.0f, Höhenseil -> Abschuss %s" % [ail_l, ail_r, rud, elev, log]]


func test_gear_and_gun_systems() -> Array:
	var a := _ac()
	var d := a.damage
	d._damage_system(S.GEAR_R, 50.0, null)
	d._damage_system(S.GUN_L, 50.0, null)
	d._apply_modifiers()
	var gear_ok := d.modifiers.gear_failed[1] == 1 and d.modifiers.gear_failed[0] == 0
	var guns := [d.gun_ok(-2.35), d.gun_ok(2.35)]
	# Waffe links schweigt, rechts feuert
	var it := PilotIntent.new()
	it.fire_primary = true
	var before := [a.weapons.gun_ammo(0), a.weapons.gun_ammo(1)]
	a.weapons.tick(it, 0.2)
	var fired := [before[0] - a.weapons.gun_ammo(0), before[1] - a.weapons.gun_ammo(1)]
	var left_mount_x: float = a.weapons.mounts()[0].position.x
	var silent: int = fired[0] if left_mount_x < 0.0 else fired[1]
	var loud: int = fired[1] if left_mount_x < 0.0 else fired[0]
	var ok: bool = gear_ok and guns == [false, true] and silent == 0 and loud > 0
	return [ok, "Fahrwerk rechts zerschossen %s, Waffen %s, Schüsse links/rechts %s" % [gear_ok, guns, fired]]


## Lochfläche: 3 Minentreffer in den Außenflügel -> Cd·A +0,15…0,35 m², Auftrieb sinkt.
func test_hole_area_drag_lift() -> Array:
	var a := _ac()
	var d := a.damage
	var mine := _ammo("20_mine")
	var outer := d.layout.idx(&"wing_outer_L")
	for k in 3:
		d._hrng.seed = k
		d._hole(outer, mine.hole_area(true))
	d._apply_modifiers()
	var cda := d.modifiers.extra_drag_area
	var lift := d.modifiers.lift[5]
	# 30 MG-Löcher merkt man kaum
	var b := _ac()
	var smk := _ammo("792_smk")
	for k in 30:
		b.damage._hole(b.damage.layout.idx(&"wing_outer_R"), smk.hole_area(true) + smk.hole_area(false))
	b.damage._apply_modifiers()
	var ok: bool = cda > 0.15 and cda < 0.35 and lift < 0.97 and lift > 0.7 \
		and b.damage.modifiers.extra_drag_area < 0.02 and b.damage.modifiers.lift[2] > 0.99
	return [ok, "3 Minenlöcher: Cd·A +%.3f m², Auftrieb Spitze L ×%.3f; 30 MG-Löcher: +%.4f m²" % [cda, lift, b.damage.modifiers.extra_drag_area]]


## Kaskade: Flügelwurzel ab -> Außenflügel, Spitze, Querruder, Klappe; Auftrieb 0, Masse fehlt.
func test_detach_cascade_and_mass() -> Array:
	var a := _ac()
	var e := _ac(Nations.RED)
	var d := a.damage
	var got := []
	d.part_detached.connect(func(id): got.append(id))
	d.apply_hit(Z.WING_R, 1.0, e)
	var n := d.detach_part(d.layout.idx(&"wing_root_L"))
	d._sync_facade()
	d._apply_modifiers()
	d._check_destroyed()
	var ok: bool = n == 5 and d.is_part_detached(&"aileron_L") and d.is_part_detached(&"flap_L") \
		and d.modifiers.lift[3] == 0.0 and d.modifiers.lift[4] == 0.0 and d.modifiers.lift[5] == 0.0 \
		and d.modifiers.control[5] == 0.0 and d.modifiers.missing_mass_kg > 150.0 \
		and d.modifiers.missing_mass_pos.x < -1.5 and d.hp[Z.WING_L] == 0.0 and d.is_destroyed \
		and d.destroy_cause == CombatEvents.Cause.WING_BROKEN and got == [&"wing_root_L"]
	return [ok, "%d Teile ab, fehlende Masse %.0f kg bei x=%.2f, Fassade Flügel L %.0f, Abschuss %s" % [
		n, d.modifiers.missing_mass_kg, d.modifiers.missing_mass_pos.x, d.hp[Z.WING_L], d.is_destroyed]]


## Spitze ab: kein Abschuss, Flug beherrschbar; Außenflügel ab: Abschuss.
func test_tip_off_survivable_outer_off_kill() -> Array:
	var a := _ac()
	var d := a.damage
	d.detach_part(d.layout.idx(&"wingtip_R"))
	d._sync_facade()
	d._apply_modifiers()
	d._check_destroyed()
	var tip_alive := not d.is_destroyed and d.modifiers.lift[2] > 0.5 and d.modifiers.lift[2] < 0.7 \
		and d.hp_fraction(Z.WING_R) <= 0.8
	var b := _ac()
	b.damage.detach_part(b.damage.layout.idx(&"wing_outer_R"))
	b.damage._sync_facade()
	b.damage._check_destroyed()
	var ok: bool = tip_alive and b.damage.is_destroyed and b.damage.is_part_detached(&"wingtip_R") \
		and b.damage.is_part_detached(&"aileron_R") and not b.damage.is_part_detached(&"flap_R")
	return [ok, "Spitze ab: Auftrieb Spitzenfläche ×%.2f, weiter flugfähig %s; Außenflügel ab: Abschuss %s" % [
		d.modifiers.lift[2], tip_alive, b.damage.is_destroyed]]


## Holmschaden senkt die Bruchlast je Bauteil (Außenflügel), intakt bricht nichts.
func test_spar_break_load_per_part() -> Array:
	var a := _ac()
	var d := a.damage
	var t = a.flight.telemetry
	var outer := d.layout.idx(&"wing_outer_L")
	t.g_load = 10.0
	d.tick(0.2)
	var intact_ok := not d.is_part_detached(&"wing_outer_L")
	d._spar(outer, d.layout.parts[outer].spar_hp * 0.7)   # 30 %
	var lim := d.part_break_g(outer)
	t.g_load = lim - 0.3
	d.tick(0.2)
	var below_ok := not d.is_part_detached(&"wing_outer_L")
	t.g_load = lim + 0.3
	d.tick(0.05)
	d.tick(0.06)
	var ok: bool = intact_ok and below_ok and d.is_part_detached(&"wing_outer_L") and d.is_destroyed \
		and lim > 5.0 and lim < 9.0 and not d.is_part_detached(&"wing_root_L")
	t.g_load = 1.0
	return [ok, "Außenflügel 30 %% Holm: Bruch ab %.1f g, intakt 10 g hält %s, gebrochen %s" % [lim, intact_ok, d.is_part_detached(&"wing_outer_L")]]


## Summenregel entfällt: viele verteilte Zonen-Treffer (300 HP) ohne Grund brechen nichts.
func test_no_invisible_structure_break() -> Array:
	var a := _ac()
	var d := a.damage
	for z in [Z.WING_L, Z.WING_R, Z.TAIL, Z.FUEL_L, Z.FUEL_R]:
		d.apply_hit(z, 60.0, null)
	d.extinguish()
	var ok: bool = d.total_damage() >= 299.0 and not d.is_destroyed
	return [ok, "Gesamtschaden %.0f HP, zerstört %s (vorher Bruch ab 280)" % [d.total_damage(), d.is_destroyed]]


## Fassade und Zustand: Zonen-HP aus Bauteilen, get_state/set_state verlustfrei.
func test_facade_and_state_roundtrip() -> Array:
	var a := _ac()
	var d := a.damage
	var he := _ammo("20_he")
	for k in 6:
		_shoot(a, he, Vector3(0, 1, 0), Vector3(-3.6 + 0.1 * k, 0.0, 0.0), 300 + k)
	var st := d.get_state()
	var hp1 := d.hp.duplicate()
	var b := _ac()
	b.damage.set_state(st)
	var ok: bool = b.damage.hp == hp1 and b.damage.part_spar == d.part_spar and b.damage.part_off == d.part_off \
		and b.damage.modifiers.lift == d.modifiers.lift and d.hp[Z.WING_L] < d.hp_max[Z.WING_L]
	return [ok, "6 HE in den linken Flügel: Fassade %.0f/%.0f HP, Holm Außenflügel %.0f, Zustand gleich %s" % [
		d.hp[Z.WING_L], d.hp_max[Z.WING_L], d.part_spar[d.layout.idx(&"wing_outer_L")], ok]]


## Verzögert kritisch: Kühlertreffer, Motor frisst nach > 30 s fest -> Kredit bleibt beim Schützen.
func test_delayed_critical_credit() -> Array:
	var a := _ac()
	var e := _ac(Nations.RED)
	var d := a.damage
	d.apply_hit(Z.WING_L, 1.0, e)
	d._damage_system(S.RADIATOR, 30.0, e)
	for k in 80:
		d.tick(0.5)
	var ok: bool = d.credited_attacker() == e and d.elapsed > MatchRules.kill_credit_window
	return [ok, "Kühlertreffer vor %.0f s, Kredit weiter beim Schützen: %s" % [d.elapsed, d.credited_attacker() == e]]


## P2 Darstellung: Glykolfahne weiß am Kühler, Öl bräunlich; Verwundung/Blut (drastisch)/Sternbruch.
func test_smoke_colors_and_wound_overlay() -> Array:
	var a := Aircraft.create(load(FIGHTER), true)
	a.nation_id = Nations.BLUE
	world.add_child(a)
	a.place_on_ground(world.runway_spawn(), TestWorld.RUNWAY_DIR)
	a.set_physics_process(false)
	var fx := a.visual.fx
	var d := a.damage
	await _step(1)
	d._damage_system(S.RADIATOR, 30.0, null)
	d._damage_system(S.OIL, 10.0, null)
	await _step(2)
	var gly: bool = fx.glycol.emitting and not fx.fire[Z.ENGINE].smoke.emitting
	var oil_c: Color = (fx.oil.process_material as ParticleProcessMaterial).color_ramp.gradient.get_color(0)
	var gly_c: Color = (fx.glycol.process_material as ParticleProcessMaterial).color_ramp.gradient.get_color(0)
	var colors := gly_c.r > 0.9 and gly_c.b > 0.9 and oil_c.r > oil_c.b + 0.05
	# Bildeffekte
	var ov := WoundOverlay.new()
	WoundOverlay.drastic = true
	ov.update_from(d, 0.016)
	var idle := ov.visible
	d.apply_hit(Z.COCKPIT, 45.0, null)
	d._hole(d.layout.idx(&"canopy"), 0.001)
	ov.update_from(d, 0.016)
	var vis := ov.visible and ov.hit_level() > 0.5 and ov.cracks.size() == 1 and d.pilot_wounded()
	WoundOverlay.drastic = false
	ov.update_from(d, 0.016)
	var mat := ov.material as ShaderMaterial
	var off: bool = float(mat.get_shader_parameter("hit")) == 0.0
	WoundOverlay.drastic = true
	# M4.11: der Treffer-Rand klingt ab
	for i in 120:
		ov.update_from(d, 0.1)
	off = off and ov.hit_level() == 0.0
	ov.free()
	var ok := gly and colors and vis and off
	return [ok, "Glykolfahne %s (weiß %s, Öl bräunlich), Overlay vorher sichtbar %s, Treffer: Rand %d, Sternbruch %d, drastisch aus/abgeklungen -> kein Blut %s" % [
		gly, colors, idle, 1 if vis else 0, 1 if vis else 0, off]]
