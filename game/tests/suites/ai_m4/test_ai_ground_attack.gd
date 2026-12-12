extends TestSuite
## Paket A5 (docs/m4_vertrag.md §6 A5): KI fliegt Sorties gegen Bodenziele. Abnahme über
## 10 Seeds: ≥ 7/10 stoppen einen Lkw (Tiefangriff mit Bordwaffen), ≥ 6/10 beschädigen die
## Raffinerie (Sturzangriff mit 1 × 250 kg, Abwurf 600–800 m), 0 Bodenberührungen.

const SUITE := "fast"
const TEST_SUITES := {"test_ai_strafe_convoy_10_seeds": "slow", "test_ai_dive_bomb_refinery_10_seeds": "slow"}
const U := preload("res://tests/suites/ai/duel_util.gd")

var reg: GroundTargetRegistry
var eco: Economy
var os: OrdnanceSystem
var cs: ConvoyService


func _base() -> void:
	reg = GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	world.add_child(reg)
	eco = Economy.new()
	eco.name = "Economy"
	world.add_child(eco)
	os = OrdnanceSystem.new()
	os.name = "Ordnance"
	world.add_child(os)


func _clear() -> void:
	for n in [reg, eco, os, cs]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	cs = null
	await _step(2)


func _sortie(kind: int, target: int, pos: Vector3, nation := Nations.BLUE) -> Sortie:
	var s := Sortie.new()
	s.id = 1
	s.kind = kind
	s.target_id = target
	s.target_pos = pos
	s.nation_id = nation
	return s


## Start rng-abhängig 3,5–5 km vom Ziel, Richtung beliebig.
func _start(seed: int, center: Vector3, dist: Vector2, alt: float) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed * 7919 + 17
	var ang := r.randf_range(0.0, TAU)
	var d := r.randf_range(dist.x, dist.y)
	var p := center + Vector3(cos(ang), 0, sin(ang)) * d
	p.y = alt
	var fwd := (center - p)
	fwd.y = 0.0
	fwd = fwd.normalized().rotated(Vector3.UP, r.randf_range(-0.6, 0.6))
	return [p, fwd]


## Einen Lauf: KI-Jabo gegen eine fahrende Kolonne. Rückgabe {stopped, min_agl, crashed, t}.
func _convoy_run(seed: int, max_s := 120.0) -> Dictionary:
	_base()
	eco.rules = eco.rules.duplicate()
	eco.rules.trucks_per_convoy = 2
	eco.rules.convoys_per_nation = 1
	for ne in eco.nations:
		ne.rules = eco.rules
	var R := Nations.RED
	var dep := eco.add_structure(Economy.load_def(&"depot"), R, &"t_depot", Vector3(-3000, 0, -2000))
	var fuel := eco.add_structure(Economy.load_def(&"fuel_store"), R, &"t_fuel", Vector3(6000, 0, -2000))
	var E := RoadNet.EdgeKind.ROAD
	var g := {nodes = PackedVector3Array([Vector3(-3000, 0, -2000), Vector3(1500, 0, -2000), Vector3(6000, 0, -2000)]),
		edges = [{a = 0, b = 1, kind = E, width = 5.0}, {a = 1, b = 2, kind = E, width = 5.0}]}
	cs = ConvoyService.new()
	cs.name = "Convoys"
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_dict(g))
	var id := cs.dispatch(R, dep.id, fuel.id, {Goods.AMMO_792: 10000.0})
	var c := cs.get_convoy(id)
	var step := 0
	for k in 240:
		step += 1
		eco.tick(step)
		cs.tick(step)
	var st := _start(seed, c.trucks[0].position, Vector2(3500, 5000), 600.0)
	var a := U.spawn(world, st[0], st[1], Nations.BLUE, 1, 120.0)
	var br := U.brain(a, "erfahren", seed)
	br.sortie = _sortie(Sortie.Kind.CONVOY_HUNT, id, c.trucks[0].position)
	br.home = st[0]
	var min_agl := INF
	var t := 0.0
	var stopped := false
	var tick := 0
	while t < max_s:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		tick += 1
		if tick % 60 == 0:
			step += 1
			eco.tick(step)
			cs.tick(step)
		min_agl = minf(min_agl, a.global_position.y - WorldGround.height_at(a.global_position.x, a.global_position.z))
		stopped = c.trucks.any(func(x): return x.lost)
		if stopped:
			break
	var res := {stopped = stopped, min_agl = min_agl, crashed = a.damage.is_destroyed, t = t,
		phase = br.ground_attack.phase_name() if br.ground_attack != null else "-", passes = br.ground_attack.passes if br.ground_attack != null else 0}
	a.queue_free()
	await _clear()
	return res


func _refinery_run(seed: int, max_s := 110.0) -> Dictionary:
	_base()
	var ref := eco.add_structure(Economy.load_def(&"refinery"), Nations.RED, &"t_ref", Vector3(0, 0, -3000))
	var st := _start(seed, ref.position, Vector2(4000, 5500), 1700.0)
	var a := U.spawn(world, st[0], st[1], Nations.BLUE, 1, 125.0)
	a.stores.mount(a.stores.hardpoint_index("hardpoint_center"), StoresState.ordnance(&"bomb250"))
	var br := U.brain(a, "erfahren", seed)
	br.sortie = _sortie(Sortie.Kind.STRIKE, ref.id, ref.position)
	br.home = st[0]
	var min_agl := INF
	var t := 0.0
	var impact := [Vector3.INF]
	os.impacted.connect(func(_id, p, _s): impact[0] = p)
	while t < max_s:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		min_agl = minf(min_agl, a.global_position.y - WorldGround.height_at(a.global_position.x, a.global_position.z))
		if br.ground_attack != null and br.ground_attack.released and os.active_count() == 0 and t > 5.0 \
				and br.ground_attack.phase != GroundAttack.Phase.DIVE:
			if impact[0] != Vector3.INF:
				break
	var ga := br.ground_attack
	var miss := -1.0
	if impact[0] != Vector3.INF:
		miss = OrdnanceSystem.box_distance(reg.get_target(ref.id), impact[0])
	var res := {damaged = ref.state != Structure.State.INTACT, min_agl = min_agl, crashed = a.damage.is_destroyed,
		release_agl = ga.release_agl if ga != null else -1.0, dive = ga.release_dive_deg if ga != null else -1.0,
		miss = miss, t = t}
	a.queue_free()
	await _clear()
	return res


func test_ai_strafe_convoy_10_seeds() -> Array:
	var ok_n := 0
	var min_agl := INF
	var crashed := 0
	var rows := []
	for sd in 10:
		var r := await _convoy_run(sd + 1)
		ok_n += 1 if r.stopped else 0
		min_agl = minf(min_agl, r.min_agl)
		crashed += 1 if r.crashed else 0
		rows.append("%s/%.0fs" % ["ja" if r.stopped else "nein", r.t])
	var ok: bool = ok_n >= 7 and crashed == 0 and min_agl > 15.0
	return [ok, "Lkw gestoppt %d/10 %s, tiefster Punkt %.0f m, Abstürze %d" % [ok_n, rows, min_agl, crashed]]


func test_ai_dive_bomb_refinery_10_seeds() -> Array:
	var ok_n := 0
	var min_agl := INF
	var crashed := 0
	var rows := []
	for sd in 10:
		var r := await _refinery_run(sd + 1)
		ok_n += 1 if r.damaged else 0
		min_agl = minf(min_agl, r.min_agl)
		crashed += 1 if r.crashed else 0
		rows.append("%.0fm/%.0f°/%.0fm" % [r.release_agl, r.dive, r.miss])
	var ok: bool = ok_n >= 6 and crashed == 0 and min_agl > 15.0
	return [ok, "Raffinerie beschädigt %d/10 (Abwurfhöhe/Sturzwinkel/Ablage %s), tiefster Punkt %.0f m, Abstürze %d" % [
		ok_n, rows, min_agl, crashed]]


## Schnelle Variante (Suite fast): je ein Seed Tiefangriff und Sturzangriff.
func test_ai_ground_attack_smoke() -> Array:
	var r1 := await _convoy_run(3)
	var r2 := await _refinery_run(3)
	var ok: bool = r1.stopped and r2.damaged and not r1.crashed and not r2.crashed and r1.min_agl > 15.0 and r2.min_agl > 15.0 \
		and r2.release_agl >= GroundAttack.RELEASE_MIN - 30.0 and r2.release_agl <= GroundAttack.RELEASE_MAX + 30.0 \
		and r2.dive >= 40.0 and r2.dive <= 65.0
	return [ok, "Kolonne: gestoppt %s nach %.0f s (%s, %d Anflüge); Raffinerie: beschädigt %s, Abwurf %.0f m bei %.0f° Sturz, Ablage %.0f m" % [
		r1.stopped, r1.t, r1.phase, r1.passes, r2.damaged, r2.release_agl, r2.dive, r2.miss]]


## Begleitschutz hält sich am Schützling, Abfangen fliegt zum Plot-Ort.
func test_escort_and_intercept() -> Array:
	var lead := U.spawn(world, Vector3(0, 1500, 0), Vector3(0, 0, -1), Nations.BLUE, 1, 120.0)
	var lb := U.brain(lead, "erfahren", 1)
	var ls := _sortie(Sortie.Kind.PATROL, 0, Vector3(0, 1500, -20000))
	ls.id = 7
	lb.sortie = ls
	var esc := U.spawn(world, Vector3(120, 1700, 350), Vector3(0, 0, -1), Nations.BLUE, 2, 120.0)
	var eb := U.brain(esc, "erfahren", 2)
	var es := _sortie(Sortie.Kind.ESCORT, 0, Vector3.ZERO)
	es.id = 8
	es.escort_of = 7
	eb.sortie = es
	var ic := U.spawn(world, Vector3(-3000, 1000, 0), Vector3(1, 0, 0), Nations.BLUE, 3, 120.0)
	var ib := U.brain(ic, "erfahren", 3)
	ib.sortie = _sortie(Sortie.Kind.INTERCEPT, 0, Vector3(-3000, 2000, -8000))
	var d0 := esc.global_position.distance_to(lead.global_position)
	var i0 := Vector2(ic.global_position.x + 3000, ic.global_position.z + 8000).length()
	for f in 60 * 40:
		await get_tree().physics_frame
	var d1 := esc.global_position.distance_to(lead.global_position)
	var i1 := Vector2(ic.global_position.x + 3000, ic.global_position.z + 8000).length()
	var ok: bool = d1 < 700.0 and i1 < i0 - 2500.0 and ic.global_position.y > 1200.0
	return [ok, "Begleitschutz Abstand %.0f -> %.0f m; Abfangen Restweg %.0f -> %.0f m, Höhe %.0f m" % [d0, d1, i0, i1, ic.global_position.y]]
