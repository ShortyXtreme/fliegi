extends TestSuite
## Schadensmodell P1: Geschossarten, Gurtung, Upgrade-Hook, Schadensereignis.

const SUITE := "fast"
const Z := DamageModel.Zone


func _ac(nation := Nations.BLUE) -> Aircraft:
	var a := _spawn(true)
	a.nation_id = nation
	a.set_physics_process(false)
	return a


## Segment-Treffer wie im ProjectileSystem (lokal).
func _hit(a: Aircraft, from: Vector3, aim: Vector3) -> Dictionary:
	return a.damage.hitboxes.intersect_segment(aim + from * 30.0, aim - from * 30.0)


func test_belt_tracer_pattern_unchanged() -> Array:
	var w: WeaponDef = load("res://weapons/data/mg_t1.tres")
	var ok := w.belt != null and w.belt.rounds.size() == 5
	var kinds := []
	for s in 10:
		ok = ok and w.is_tracer_shot(s) == (s % w.tracer_every == 0)
		kinds.append(AmmoDef.Kind.keys()[w.ammo_for(s).kind])
	# Gurt enthält Brand und B-Patrone (Lichtblitz)
	ok = ok and w.belt.share(AmmoDef.Kind.INCENDIARY) > 0.3 and w.belt.share(AmmoDef.Kind.OBSERVATION) > 0.0
	return [ok, "Leuchtspur jeder 5. wie bisher, Gurt %s" % [kinds.slice(0, 5)]]


func test_penetration_and_speed() -> Array:
	var smk: AmmoDef = load("res://weapons/data/ammo/792_smk.tres")
	var api: AmmoDef = load("res://weapons/data/ammo/127_api.tres")
	var he: AmmoDef = load("res://weapons/data/ammo/20_he.tres")
	var mine: AmmoDef = load("res://weapons/data/ammo/20_mine.tres")
	var p_near := smk.pen_at(smk.ref_speed)
	var p_far := smk.pen_at(smk.ref_speed * 0.7)
	var ok := is_equal_approx(p_near, smk.pen_mm) and p_far < p_near * 0.65 \
		and smk.pen_at(700) < 8.0 and api.pen_at(780) > 8.0 and he.pen_mm == 0.0 \
		and absf(he.blast_radius() - 0.218) < 0.01 and absf(mine.blast_radius() - 0.315) < 0.01 \
		and mine.he_g > he.he_g * 2.5 and mine.hole_area() > 0.05
	return [ok, "SmK %.1f mm (70 %% v: %.1f), 12,7 API %.0f mm, Radius HE %.2f m / Mine %.2f m, Minenloch %.3f m²" % [
		p_near, p_far, api.pen_at(780), he.blast_radius(), mine.blast_radius(), mine.hole_area()]]


## Rückenpanzer aus Daten: 7,92 mm von hinten bleibt meist in der Platte, 12,7 mm geht durch.
func test_rear_plate_by_penetration() -> Array:
	var smk: AmmoDef = load("res://weapons/data/ammo/792_smk.tres")
	var api: AmmoDef = load("res://weapons/data/ammo/127_api.tres")
	var res := []
	for ammo in [smk, api]:
		var a := _ac()
		var through := 0
		for k in 40:
			a.damage.reset()
			var h := _hit(a, Vector3(0, 0.05, 1).normalized(), Vector3(0.15, 0.6, 1.2))
			if h.zone != Z.COCKPIT:
				continue
			var ev := a.damage.apply_projectile(h, ammo, null, 1000 + k, 700.0)
			if ev != null and ev.applied > 0.0:
				through += 1
		res.append(through)
		a.free()
	var ok: bool = res[0] <= 20 and res[1] >= 36
	return [ok, "von 6 Uhr ins Cockpit wirksam: 7,92 SmK %d/40, 12,7 API %d/40" % res]


func test_event_and_determinism() -> Array:
	var a := _ac()
	var e := _ac(Nations.RED)
	var pmk: AmmoDef = load("res://weapons/data/ammo/792_pmk.tres")
	var log := []
	a.damage.damage_event.connect(func(ev): log.append(ev))
	var h := _hit(a, Vector3(1, 0.05, 0).normalized(), Vector3(0, 0.05, -1.8))
	var ev := a.damage.apply_projectile(h, pmk, e, 77, 700.0)
	var hp1 := a.damage.hp[Z.ENGINE]
	a.damage.reset()
	a.damage.apply_projectile(h, pmk, e, 77, 700.0)
	var same := is_equal_approx(hp1, a.damage.hp[Z.ENGINE])
	var arr := ev.to_array()
	var back := DamageEvent.from_array(arr)
	var ok := ev != null and log.size() == 2 and ev.target_kind == DamageEvent.TargetKind.AIRCRAFT \
		and ev.part == &"fus_front" and ev.weapon == &"792_pmk" and ev.applied > 0.0 and same \
		and back.part == ev.part and back.attacker_id == e.entity_id
	return [ok, "Ereignis %s, gleicher Seed gleiches Ergebnis %s" % [ev.log_line() if ev != null else "-", same]]


func test_tank_fire_by_ammo_kind() -> Array:
	var a := _ac()
	var pmk: AmmoDef = load("res://weapons/data/ammo/792_pmk.tres")
	var smk: AmmoDef = load("res://weapons/data/ammo/792_smk.tres")
	var counts := []
	for ammo in [pmk, smk]:
		var n := 0
		for k in 400:
			a.damage.reset()
			a.damage.fuel.set_fraction(0.5)
			var h := _hit(a, Vector3(0, 1, 0), Vector3(-1.15, -0.22, 0.05))
			a.damage.apply_projectile(h, ammo, null, 5000 + k, 700.0)
			if a.damage.is_burning(Z.FUEL_L):
				n += 1
		counts.append(n)
	# Brand 0,10 × (0,5 + 0,5) = 10 % ± 3, Stahlkern 1 %
	var ok: bool = counts[0] >= 28 and counts[0] <= 52 and counts[1] <= 10
	return [ok, "Tankbrand je Treffer (halb voll): PmK %d/400, SmK %d/400" % counts]


func test_upgrade_hook() -> Array:
	WeaponCatalog.reset()
	var a := _ac()
	var before := a.weapons.weapon_of_group(0)
	var locked := not WeaponCatalog.equip(a, &"mgff_20")
	WeaponCatalog.unlock(a.nation_id, &"waffe_20")
	var avail := WeaponCatalog.available(a.nation_id)
	var done := WeaponCatalog.equip(a, &"mgff_20")
	var w := a.weapons.weapon_of_group(0)
	var b := _ac()
	var shared_ok := b.weapons.weapon_of_group(0) == before
	var ok := before.display_name.contains("7,92") and locked and done and w.caliber_mm == 20.0 \
		and a.weapons.ammo(0) == 120 and shared_ok and avail.has(&"mgff_20") and not avail.has(&"hmg_127")
	WeaponCatalog.reset()
	return [ok, "Standard %s, gesperrt %s, nach Forschung %s (%d Schuss), andere Maschine unverändert %s" % [
		before.display_name, locked, w.display_name, a.weapons.ammo(0), shared_ok]]
