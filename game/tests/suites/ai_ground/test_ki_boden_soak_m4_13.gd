extends TestSuite
## M4.13 Boden-KI, Dauerlauf (slow): echte Hauptszene (Partie, Hallenstart, Wälle, Schlepper) mit Abfertigungs-Wellen.
## Drei Maschinen auf dem Vorfeld werden leer gesetzt, sobald sie versorgt sind (10 Spielminuten, etwa 5 Wellen), dazu
## zwei Schlepp-Aufträge aus den Hallen. Geprüft: kein Auftrag hängt (jeder offene Auftrag wird innerhalb
## JOB_LIMIT_S fertig), keine Umsetzung von Wagen, kein Sprung, kein Eindringen eines Wagens in Maschine oder Bau, der
## Schlepper ohne Rückfall. Die 75-min-Partie (Sim-LOD, Zeitraffer) prüft tools/match_selftest.gd.

const SUITE := "slow"
const SOAK_S := 600.0
const JOB_LIMIT_S := 300.0


func before_each() -> void:
	super()
	Game.scenario_kind = Game.SCENARIO_MATCH
	MatchSetup.zeitraffer = false
	HangarService.start_in_hall = true
	Game.match_start_in_hall = true


func after_each() -> void:
	Game.scenario_kind = &""
	HangarService.start_in_hall = false
	Game.match_start_in_hall = false
	GroundCrewBrain.player_probe = Callable()
	super()


func test_apron_soak_no_hanging_jobs() -> Array:
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(90)
	var ops: AirfieldOps = g.blue_ops
	var lay := ops.layout
	var hs: HangarService = ops.hangars
	var planes := []
	for sp in [1, 3, 5]:
		var a := Aircraft.create(load(FIGHTER), false)
		a.nation_id = Nations.BLUE
		a.name = "Blau %d" % (10 + sp)
		a.set_meta("display_name", a.name)
		g.add_child(a)
		var xf := lay.parking_transform(sp)
		a.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
		g.spawn_manager.register(a, null, func(): pass)
		planes.append(a)
	GroundCrewBrain.player_probe = func(): return [lay.to_scene(lay.parking_positions[2])]
	var pl: Aircraft = g.player_aircraft
	if hs.enabled and HangarService.in_hall(pl):
		hs.request_tow(pl, false)
	var first_seen := {}
	var oldest := 0.0
	var waves := 0
	var pen := 0
	var jumps := 0
	var last := {}
	var statics := []
	for e in GroundNav._statics:
		if is_instance_valid(e.node) and not (e.node is TowTug) and e.get("kind", &"") != &"hall":
			statics.append(GroundNav._box((e.node as Node3D).global_transform * e.xf, Vector3.ZERO, e.h))
	var t := 0.0
	while t < SOAK_S:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var f := Engine.get_physics_frames()
		for j: GroundJob in g.job_board.open_jobs():
			if j.reserved:
				continue
			if not first_seen.has(j.id):
				first_seen[j.id] = t
			oldest = maxf(oldest, t - float(first_seen[j.id]))
		for a: Aircraft in planes:
			if g.job_board.is_serviced(a) and a.damage.fuel.fraction() > 0.97 and a.weapons.ammo() == a.weapons.ammo_max() \
					and g.job_board.open_jobs(a).is_empty():
				a.damage.fuel.set_fraction(0.15)
				a.weapons.set_ammo_fraction(0.0)
				waves += 1
		if f % 6 == 0:
			for v: GroundVehicle in [ops.truck, ops.cart]:
				var hw := maxf(v.body_radius, 1.12)
				var hl := v.body_length * 0.5
				var boxes := statics.duplicate()
				for a: Aircraft in planes + [pl]:
					boxes.append_array(GroundNav.aircraft_boxes(a))
				for q in [Vector3(-hw, 0, -hl), Vector3(hw, 0, -hl), Vector3(-hw, 0, hl), Vector3(hw, 0, hl), Vector3.ZERO]:
					var p: Vector3 = v.global_transform * q
					if GroundNav.min_dist(boxes, p.x, p.z) < -0.05:
						pen += 1
						break
		for v: Node3D in [ops.truck, ops.cart, hs.tug]:
			if v == null:
				continue
			var p := v.global_position
			if last.has(v) and Vector2(p.x - last[v].x, p.z - last[v].z).length() > 0.6:
				jumps += 1
			last[v] = p
	var tele := 0
	for br: GroundCrewBrain in ops.brains:
		tele += br.unstick_count[1]
	var tug_fb: int = hs.tug.fallbacks + hs.tug.nav_stats.fallbacks if hs.tug != null else 0
	var ok: bool = oldest <= JOB_LIMIT_S and tele == 0 and jumps == 0 and pen == 0 and tug_fb == 0 and waves >= 3
	var txt := "%.0f s: Wellen %d, ältester Auftrag %.0f s (Grenze %.0f), umgesetzt %d, Sprünge %d, Eindringen %d, Schlepper-Rückfälle %d, offen am Ende %d" % [
		SOAK_S, waves, oldest, JOB_LIMIT_S, tele, jumps, pen, tug_fb, g.job_board.open_jobs().size()]
	GroundCrewBrain.player_probe = Callable()
	g.queue_free()
	await _step(3)
	return [ok, txt]
