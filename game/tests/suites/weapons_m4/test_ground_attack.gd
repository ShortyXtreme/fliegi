extends TestSuite
## Paket A1 (docs/m4_vertrag.md §3.4): Bordwaffen gegen Bodenziele – Lkw stoppen, hart/weich,
## Brand an Tankwagen und Fässern, Munitionswagen explodiert, nur der Server wendet Schaden an,
## Splitterschutz im Wall, Treffer-Debug F3 zeigt Bodentreffer.

const SUITE := "fast"

var reg: GroundTargetRegistry
var eco: Economy
var ords: OrdnanceSystem
var cs: ConvoyService
var step := 0


func _base() -> void:
	step = 0
	reg = GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	world.add_child(reg)
	eco = Economy.new()
	eco.name = "Economy"
	world.add_child(eco)
	ords = OrdnanceSystem.new()
	ords.name = "Ordnance"
	world.add_child(ords)


## Gerade Straße Depot (0,0,0) -> Tanklager (3000,0,0), eine Kolonne mit 2 Lkw.
func _convoy_setup() -> void:
	_base()
	eco.rules = eco.rules.duplicate()
	eco.rules.trucks_per_convoy = 2
	eco.rules.convoys_per_nation = 1
	for ne in eco.nations:
		ne.rules = eco.rules
	var B := Nations.BLUE
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(3000, 0, 10))
	eco.add_structure(Economy.load_def(&"ammo_bunker"), B, &"t_bunker", Vector3(3000, 0, -20))
	var R := RoadNet.EdgeKind.ROAD
	var g := {nodes = PackedVector3Array([Vector3(0, 0, 0), Vector3(1500, 0, 0), Vector3(3000, 0, 0)]),
		edges = [{a = 0, b = 1, kind = R, width = 5.0}, {a = 1, b = 2, kind = R, width = 5.0}]}
	cs = ConvoyService.new()
	cs.name = "Convoys"
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_dict(g))


func _site(id: StringName) -> int:
	return eco.structure_at(id).id


func _run(n: int) -> void:
	for i in n:
		step += 1
		eco.tick(step)
		cs.tick(step)


## Ein Geschoss von schräg oben auf p schießen und bis zum Einschlag laufen lassen.
func _shoot_at(shooter: Node3D, p: Vector3, w: WeaponDef, shot: int) -> void:
	var from := p + Vector3(0, 40, 120)
	projectiles.spawn(shooter, 0, shot, from, (p - from).normalized() * w.muzzle_velocity, w, 0)
	await _step(20)


func _shooter(nation := Nations.RED) -> Node3D:
	var s := Node3D.new()
	s.name = "Schuetze%d" % nation
	world.add_child(s)
	return s


func test_strafe_truck_6_12_hits() -> Array:
	_convoy_setup()
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_fuel"), {Goods.AMMO_792: 10000.0})
	var c := cs.get_convoy(id)
	_run(200)
	var t := c.trucks[0]
	var driving := c.state == Convoy.State.DRIVING
	var mg: WeaponDef = load("res://weapons/data/mg_t1.tres")
	var sh := _shooter()
	var shots := 0
	while not t.lost and shots < 20:
		await _shoot_at(sh, t.position + Vector3(0, 1.2, 0), mg, shots)
		shots += 1
	var hits := projectiles.ground_hits
	# 12,7 mm stoppt den zweiten Lkw schneller
	var hmg: WeaponDef = load("res://weapons/data/hmg_127.tres")
	var t2 := c.trucks[1]
	var shots2 := 0
	var h0 := projectiles.ground_hits
	while not t2.lost and shots2 < 20:
		await _shoot_at(sh, t2.position + Vector3(0, 1.2, 0), hmg, 100 + shots2)
		shots2 += 1
	var hits2 := projectiles.ground_hits - h0
	var ok: bool = driving and t.lost and hits >= 6 and hits <= 12 and t2.lost and hits2 < hits
	return [ok, "Lkw fährt %s: 7,92 mm %d Treffer (%d Schuss) bis Verlust, 12,7 mm %d Treffer" % [driving, hits, shots, hits2]]


func test_mg_vs_hard_target() -> Array:
	_base()
	var ref := eco.add_structure(Economy.load_def(&"refinery"), Nations.BLUE, &"t_ref", Vector3(0, 0, -200))
	var mg: WeaponDef = load("res://weapons/data/mg_t1.tres")
	var sh := _shooter()
	for i in 20:
		await _shoot_at(sh, ref.position + Vector3(0, 3, 0), mg, i)
	var lost_mg := ref.hp_max() - ref.hp
	var cannon: WeaponDef = load("res://weapons/data/mgff_20.tres")
	var hp1 := ref.hp
	for i in 5:
		await _shoot_at(sh, ref.position + Vector3(0, 3, 0), cannon, 50 + i)
	var lost_20 := hp1 - ref.hp
	var ok: bool = projectiles.ground_hits == 25 and absf(lost_mg - 20 * mg.damage * 0.1) < 0.01 \
		and absf(lost_20 - 5 * cannon.damage * 0.1) < 0.01 and ref.state == Structure.State.INTACT
	return [ok, "Raffinerie: 20 × 7,92 mm −%.0f HP, 5 × 2 cm −%.0f HP (×0,1 hart), Zustand %d" % [lost_mg, lost_20, ref.state]]


func test_fuel_truck_fire() -> Array:
	_base()
	var ft := FuelTruck.new()
	ft.nation_id = Nations.BLUE
	world.add_child(ft)
	ft.place(Vector3(40, 0, -60), 0.0)
	var vt := VehicleTarget.attach(ft)
	await _step(2)
	var full := ft.tank.total()
	var n := 0
	while not vt.is_burning() and n < 40:
		reg.apply_damage(DamageEvent.make(vt.target_id, DamageEvent.Kind.BULLET, 1.0, &"7.92mm", 9, Nations.RED))
		n += 1
	var burning := vt.is_burning()
	for i in 21:
		vt.burn(1.0)
	var ok_truck: bool = burning and vt.wrecked and ft.tank.total() < 0.01 and absf(vt.burned - full) < 0.01 \
		and not reg.get_target(vt.target_id).enabled and ft.get_meta(&"wrecked", false)
	# Fässer am Tanklager: Bordwaffentreffer zünden mit 8 %, Brand frisst 8 HP/s für 30 s
	var fires := GroundFires.new()
	world.add_child(fires)
	var store := eco.add_structure(Economy.load_def(&"fuel_store"), Nations.BLUE, &"t_fuel", Vector3(0, 0, -300))
	var m := 0
	while not fires.is_burning(store.id) and m < 60:
		var ev := DamageEvent.make(store.id, DamageEvent.Kind.BULLET, 10.0, &"7.92mm", 9, Nations.RED)
		ev.tick = m
		reg.apply_damage(ev)
		m += 1
	var hp_fire := store.hp
	for i in 35:
		fires.step(i)
	var burned_hp := hp_fire - store.hp
	var ok_store: bool = m < 60 and absf(burned_hp - GroundFires.BURN_DPS * GroundFires.BURN_S) < 0.01 \
		and not fires.is_burning(store.id) and store.state == Structure.State.DAMAGED
	return [ok_truck and ok_store, "Tankwagen brennt nach %d Treffern, verbrannt %.0f/%.0f l, Wrack %s; Fasslager brennt nach %d Treffern, Brand −%.0f HP (Zustand %d)" % [
		n, vt.burned, full, vt.wrecked, m, burned_hp, store.state]]


func test_ammo_truck_explodes() -> Array:
	_base()
	var cart := AmmoCart.new()
	cart.nation_id = Nations.BLUE
	world.add_child(cart)
	cart.place(Vector3(0, 0, -80), 0.0)
	var vt := VehicleTarget.attach(cart)
	var near := []
	reg.register_box(0, DamageEvent.TargetKind.VEHICLE, Nations.BLUE, GroundTargetRegistry.Armor.SOFT,
		Vector3(8, 0, -80), 0.0, Vector3(1, 1, 2), func(ev: DamageEvent): near.append(ev); ev.applied = ev.amount)
	await _step(2)
	var n := 0
	while not vt.is_burning() and n < 40:
		reg.apply_damage(DamageEvent.make(vt.target_id, DamageEvent.Kind.BULLET, 1.0, &"7.92mm", 9, Nations.RED))
		n += 1
	var burning := vt.is_burning()
	for i in 7:
		vt.burn(1.0)
	var before_blast := vt.wrecked
	vt.burn(1.0)
	var ok_cart: bool = burning and not before_blast and vt.wrecked and near.size() == 1 \
		and near[0].kind == DamageEvent.Kind.BLAST and cart.store.total() == 0
	# Kolonnen-Lkw mit Munition explodiert ebenso (ConvoyService, W2-Haken)
	_convoy_setup()
	var id := cs.dispatch(Nations.BLUE, _site(&"t_depot"), _site(&"t_bunker"), {Goods.AMMO_792: 5000.0})
	var c := cs.get_convoy(id)
	_run(200)
	var t := c.trucks[0]
	cs.halt(id, false)
	var near2 := []
	reg.register_box(0, DamageEvent.TargetKind.VEHICLE, Nations.BLUE, GroundTargetRegistry.Armor.SOFT,
		t.position + Vector3(0, 0, 10), 0.0, Vector3(1, 1, 2), func(ev: DamageEvent): near2.append(ev); ev.applied = ev.amount)
	var k := 0
	while not t.is_burning() and k < 30:
		var ev := DamageEvent.make(t.id, DamageEvent.Kind.BULLET, 1.0, &"7.92mm", 9, Nations.RED)
		ev.tick = k
		reg.apply_damage(ev)
		k += 1
	var cburn := t.is_burning()
	_run(9)
	var ok_convoy: bool = cburn and t.lost and near2.size() >= 1
	return [ok_cart and ok_convoy, "Munitionswagen brennt nach %d Treffern, explodiert nach 8 s (Nachbar %d Ereignis); Kolonnen-Lkw nach %d Treffern, Explosion %d" % [
		n, near.size(), k, near2.size()]]


func test_ground_hits_server_only() -> Array:
	_base()
	var got := []
	var tgt := reg.register_box(0, DamageEvent.TargetKind.TRUCK, Nations.BLUE, GroundTargetRegistry.Armor.SOFT,
		Vector3(0, 0, -150), 0.0, Vector3(1.2, 1.4, 3.0), func(ev: DamageEvent): got.append(ev); ev.applied = ev.amount)
	var applied := []
	EconomyEvents.bus().damage_applied.connect(func(ev): applied.append(ev))
	var mg: WeaponDef = load("res://weapons/data/mg_t1.tres")
	var sh := _shooter()
	var ghits := []
	projectiles.ground_hit.connect(func(_s, id, _e, _p): ghits.append(id))
	var from := tgt.position + Vector3(0, 40, 120)
	projectiles.spawn(sh, 0, 0, from, (tgt.position + Vector3(0, 1.2, 0) - from).normalized() * mg.muzzle_velocity, mg, 0)
	Authority.simulate_client = true
	await _step(14)
	# Fahrzeug-Ziel: Client wendet nichts an
	var cart := AmmoCart.new()
	world.add_child(cart)
	cart.place(Vector3(50, 0, -50), 0.0)
	var vt := VehicleTarget.attach(cart)
	await _step(1)
	var vt_client := reg.apply_damage(DamageEvent.make(vt.target_id, DamageEvent.Kind.BULLET, 50.0, &"7.92mm", 9, Nations.RED))
	var fires := GroundFires.new()
	world.add_child(fires)
	var ign := fires.ignite(12345)
	Authority.simulate_client = false
	var ok: bool = ghits == [tgt.id] and got.is_empty() and applied.is_empty() and not vt_client \
		and vt.hp == VehicleTarget.HP and not ign
	return [ok, "Client: Treffer gemeldet %s, angewendet %d, Wagen %s, Brand %s" % [ghits, got.size(), vt_client, ign]]


func test_revetment_blast_mul() -> Array:
	_base()
	var wall := eco.add_structure(Economy.load_def(&"revetment"), Nations.BLUE, &"t_wall", Vector3(0, 0, -100))
	var inside := FuelTruck.new()
	inside.nation_id = Nations.BLUE
	world.add_child(inside)
	inside.place(Vector3(0, 0, -100), 0.0)
	var outside := FuelTruck.new()
	outside.nation_id = Nations.BLUE
	world.add_child(outside)
	outside.place(Vector3(200, 0, -100), 0.0)
	var vi := VehicleTarget.attach(inside)
	var vo := VehicleTarget.attach(outside)
	await _step(VehicleTarget.SHELTER_EVERY + 2)
	var mul_in := vi.blast_mul
	var mul_out := vo.blast_mul
	var b50 := StoresState.ordnance(&"bomb50")
	# Bombe 12 m neben jedem Wagen (Wall selbst ist hart und nimmt eigenen Schaden)
	ords.blast(inside.global_position + Vector3(12, 0, 0), b50, 9, Nations.RED)
	ords.blast(outside.global_position + Vector3(12, 0, 0), b50, 9, Nations.RED)
	var lost_in := VehicleTarget.HP - vi.hp
	var lost_out := VehicleTarget.HP - vo.hp
	# Wall zerstört -> kein Schutz mehr
	wall.take_damage(DamageEvent.make(wall.id, DamageEvent.Kind.BLAST, 10000.0))
	await _step(VehicleTarget.SHELTER_EVERY + 1)
	var ok: bool = is_equal_approx(mul_in, 0.2) and mul_out == 1.0 and lost_in > 0.0 and lost_in < 60.0 \
		and vo.wrecked and not vi.wrecked and vi.blast_mul == 1.0
	return [ok, "Wall ×%.1f / frei ×%.1f: Schaden %.0f / %.0f HP (Wrack %s), Wall zerstört -> ×%.1f" % [
		mul_in, mul_out, lost_in, lost_out, vo.wrecked, vi.blast_mul]]


func test_hit_debug_ground() -> Array:
	_base()
	var hd := HitDebug.new()
	hd.log_enabled = false
	world.add_child(hd)
	var sh := _shooter()
	hd.own = sh
	var tgt := reg.register_box(0, DamageEvent.TargetKind.TRUCK, Nations.BLUE, GroundTargetRegistry.Armor.SOFT,
		Vector3(0, 0, -150), 0.0, Vector3(1.2, 1.4, 3.0), func(ev: DamageEvent): ev.applied = ev.amount)
	var mg: WeaponDef = load("res://weapons/data/mg_t1.tres")
	await _shoot_at(sh, tgt.position + Vector3(0, 1.2, 0), mg, 0)
	var mine := hd.mine()
	var mk := hd.markers()
	var ok: bool = mine.size() == 1 and String(mine[0].target_name).begins_with("Lkw") and mine[0].damage == mg.damage \
		and mk.size() == 1 and mk[0].has("world_point")
	return [ok, "Eintrag %s, Markierungen %d" % [mine[0].target_name if not mine.is_empty() else "-", mk.size()]]
