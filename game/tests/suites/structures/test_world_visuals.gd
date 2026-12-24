extends TestSuite
## Paket A6 (docs/m4_vertrag.md §6 A6): Gebäude als Bodenziele, Darstellung folgt dem Sim-Zustand
## (Rauch/Brand/Trümmer/Gerüst), Kolonnen-Darstellung folgt der Sim im 6-km-Umkreis, Straßen-
## Mesh, Flak 2 cm trifft einen Jabo-Anflug ein paar Mal (stört, ersetzt keine Jäger).

const SUITE := "fast"

var reg: GroundTargetRegistry
var eco: Economy


func _base() -> void:
	reg = GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	world.add_child(reg)
	eco = Economy.new()
	eco.name = "Economy"
	world.add_child(eco)


func test_structure_hitboxes_registered() -> Array:
	_base()
	var ids := []
	var ok := true
	var txt := []
	for d in [&"refinery", &"creek_bridge", &"fuel_store", &"flak_position", &"hangar"]:
		var s := eco.add_structure(Economy.load_def(d), Nations.RED, StringName("t_" + String(d)), Vector3(ids.size() * 200.0, 0, -100), 0.4)
		ids.append(s.id)
		var t := reg.get_target(s.id)
		var half: Vector3 = t.boxes[0].half
		ok = ok and t != null and half.is_equal_approx(s.def.footprint * 0.5) and is_equal_approx(t.yaw, 0.4) \
			and t.armor == s.def.armor and t.kind == (DamageEvent.TargetKind.BRIDGE if d == &"creek_bridge" else DamageEvent.TargetKind.STRUCTURE)
		txt.append("%s %s" % [d, half * 2.0])
	return [ok and reg.count() == 5, "Boxen %s" % [txt]]


func test_state_visuals_switch() -> Array:
	_base()
	var fires := GroundFires.new()
	world.add_child(fires)
	var sv := StructureVisuals.new()
	world.add_child(sv)
	var ref := eco.add_structure(Economy.load_def(&"refinery"), Nations.RED, &"t_ref", Vector3(0, 0, -200))
	var br := eco.add_structure(Economy.load_def(&"creek_bridge"), Nations.RED, &"t_br", Vector3(200, 0, -200))
	sv.setup(eco)
	var v := sv.visual_of(ref.id)
	var vb := sv.visual_of(br.id)
	await _step(1)
	var s0 := [v.visual_state, v.smoke, v.fire]
	# Treffer -> im selben Tick Rauch (Ereignis structure_state)
	ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 1600.0))
	var s1 := [v.visual_state, v.smoke, v.fire, v.smoke_black]
	ref.take_damage(DamageEvent.make(ref.id, DamageEvent.Kind.BLAST, 1600.0))
	var s2 := [v.visual_state, v.smoke, v.fire, v.smoke_black]
	br.take_damage(DamageEvent.make(br.id, DamageEvent.Kind.BLAST, 1600.0))
	var bridge_gone := vb.visual_state == Structure.State.DESTROYED and vb.is_bridge()
	# Wiederaufbau -> sauber
	ref.rebuild()
	await _step(1)
	var s3 := [v.visual_state, v.smoke, v.fire]
	# Fässer-Brand am Tanklager zeigt Feuer
	var fs := eco.add_structure(Economy.load_def(&"fuel_store"), Nations.RED, &"t_fuel", Vector3(400, 0, -200))
	sv.sync()
	fires.ignite(fs.id)
	var vf := sv.visual_of(fs.id)
	await _step(1)
	var fire_ok := vf.fire and vf.smoke_black and vf.visual_state == Structure.State.INTACT
	var I := Structure.State.INTACT
	var ok: bool = s0 == [I, false, false] and s1 == [Structure.State.DAMAGED, true, true, false] \
		and s2 == [Structure.State.DESTROYED, true, true, true] and bridge_gone and s3 == [I, false, false] and fire_ok
	return [ok, "intakt %s -> beschädigt %s -> zerstört %s -> aufgebaut %s; Brücke zerstört %s; Fässer-Brand %s" % [
		s0, s1, s2, s3, bridge_gone, fire_ok]]


func test_visual_follows_sim() -> Array:
	_base()
	eco.rules = eco.rules.duplicate()
	eco.rules.trucks_per_convoy = 2
	eco.rules.convoys_per_nation = 1
	for ne in eco.nations:
		ne.rules = eco.rules
	var B := Nations.BLUE
	var dep := eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	var fuel := eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(3000, 0, 10))
	var R := RoadNet.EdgeKind.ROAD
	var g := {nodes = PackedVector3Array([Vector3(0, 0, 0), Vector3(1500, 0, 0), Vector3(3000, 0, 0)]),
		edges = [{a = 0, b = 1, kind = R, width = 5.0}, {a = 1, b = 2, kind = R, width = 5.0}]}
	var cs := ConvoyService.new()
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_dict(g))
	var cv := ConvoyVisual.new()
	world.add_child(cv)
	cv.setup(cs)
	cv.focus = Vector3(1000, 0, 0)
	var id := cs.dispatch(B, dep.id, fuel.id, {Goods.AVGAS: 1200.0})
	var c := cs.get_convoy(id)
	var errs := []
	for k in 260:
		eco.tick(k + 1)
		cs.tick(k + 1)
		cv.update(1.0)
	for t in c.trucks:
		var n: Node3D = cv.trucks.get(t.id)
		errs.append(snappedf(Vector2(n.position.x - t.position.x, n.position.z - t.position.z).length(), 0.01) if n != null else -1.0)
	var moving := c.state == Convoy.State.DRIVING
	cv.focus = Vector3(20000, 0, 0)
	cv.update(1.0)
	var far_none := cv.trucks.is_empty()
	var ok: bool = moving and errs.size() == 2 and errs.all(func(e): return e >= 0.0 and e < 0.5) and far_none
	return [ok, "fährt %s, Abweichung Darstellung/Sim %s m, außerhalb 6 km keine Modelle %s" % [moving, errs, far_none]]


func test_roads_visual() -> Array:
	var R := RoadNet.EdgeKind
	var g := {nodes = PackedVector3Array([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(130, 0, 0), Vector3(200, 0, 50)]),
		edges = [{a = 0, b = 1, kind = R.ROAD, width = 5.0}, {a = 1, b = 2, kind = R.BRIDGE, width = 4.0},
			{a = 2, b = 3, kind = R.TRACK, width = 3.0}]}
	var rv := RoadsVisual.create(g)
	world.add_child(rv)
	var arr: Array = rv.mesh.surface_get_arrays(0) if rv.mesh != null else []
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] if not arr.is_empty() else PackedVector3Array()
	var on_ground := verts.size() > 0
	for v in verts:
		on_ground = on_ground and absf(v.y - (WorldGround.height_at(v.x, v.z) + RoadsVisual.LIFT)) < 0.01
	# Straße 100 m + Feldweg 86 m in 5-m-Abschnitten; die Brückenkante zeichnet die Brücke
	var ok: bool = rv.quads == 20 + 18 and on_ground
	return [ok, "Abschnitte %d, Punkte %d auf dem Gelände %s" % [rv.quads, verts.size(), on_ground]]


## M4.7: Bachbrücke verbindet die Straßenenden; die Kolonnen fahren auf der Fahrbahn.
func test_road_bridge_deck() -> Array:
	var rb := RoadBridge.new()
	world.add_child(rb)
	rb.position = Vector3(5000, 0, 5000)
	rb.build(&"keine", 60.0, false)
	var y0 := RoadBridge.surface_y(5000, 4970.5)
	var ym := RoadBridge.surface_y(5000, 5000)
	var side := RoadBridge.surface_y(5010, 5000)
	var ok: bool = absf(y0 - RoadsVisual.LIFT) < 0.3 and ym > 0.8 and ym > y0 and side < -1e6
	rb.free()
	var gone := RoadBridge.surface_y(5000, 5000) < -1e6
	return [ok and gone, "Rampenfuß %.2f m, Fahrbahn %.2f m, daneben keine %s, abgebaut %s" % [y0, ym, side < -1e6, gone]]


## M4.7: Zickzack-Weg wird glatt; Enden bleiben, Kolonnen-Netz und Darstellung nutzen dieselben Punkte.
func test_roads_smoothed() -> Array:
	var nodes := PackedVector3Array()
	var edges := []
	for i in 11:
		nodes.append(Vector3(i * 50.0, 0, 50.0 * (i % 2)))
		if i > 0:
			edges.append({a = i - 1, b = i, kind = RoadNet.EdgeKind.ROAD, width = 5.0})
	var roads := {nodes = nodes, edges = edges}
	var sm := RoadShape.smooth_nodes(roads)
	var ends := sm[0] == nodes[0] and sm[10] == nodes[10]
	var line := RoadShape.spline(RoadShape.chains(roads)[0].pts, 5.0)
	var worst := 0.0
	for i in range(2, line.size()):
		var a := Vector2(line[i - 1].x - line[i - 2].x, line[i - 1].z - line[i - 2].z)
		var b := Vector2(line[i].x - line[i - 1].x, line[i].z - line[i - 1].z)
		worst = maxf(worst, absf(rad_to_deg(a.angle_to(b))))
	var ok: bool = ends and worst < 20.0 and line[0].distance_to(nodes[0]) < 0.1 and line[line.size() - 1].distance_to(nodes[10]) < 0.1
	return [ok, "Enden fest %s, größter Knick je 5 m %.1f° (vorher 90°)" % [ends, worst]]


## Jabo-Anflug (300 m, 120 m/s, gerade) über zwei 2-cm-Geschütze, 4 Seeds: im Mittel 1–3 Treffer,
## meist überlebt die Maschine (stört/beschädigt, ersetzt keine Jäger).
func _flak_pass(seed: int) -> Array:
	MatchRules.match_seed = seed
	var guns := []
	for k in 2:
		var s := eco.add_structure(Economy.load_def(&"flak_position"), Nations.RED, StringName("t_flak%d_%d" % [seed, k]),
			Vector3(-150.0 + 300.0 * k, 0, -2600))
		var gun := FlakGun.create(s)
		world.add_child(gun)
		guns.append(gun)
	var a := _spawn(false, 300.0, 120.0, 0.9)
	a.place(Transform3D(Basis.looking_at(Vector3(0, 0, -1), Vector3.UP), Vector3(0, 300, 0)), 120.0, 0.9, false)
	_seat(a, func(ac: Aircraft, i: PilotIntent, _dt: float) -> void:
		var t := ac.telemetry()
		i.assist_mode = FlightAssist.Mode.ARCADE
		i.gear_down = false
		i.throttle = 0.9
		var want_vs := clampf((300.0 - ac.global_position.y) * 0.3, -10.0, 10.0)
		i.pitch = clampf((want_vs - t.climb_rate) * 0.08, -1.0, 1.0)
		i.roll = clampf(ac.global_transform.basis.x.y * 3.0, -1.0, 1.0))
	var hits := [0]
	var cb := func(sh, tg, _z, _d, _p, _l, r): if tg == a and sh is FlakGun and r == 0: hits[0] += 1
	projectiles.hit_resolved.connect(cb)
	for f in 60 * 45:
		await get_tree().physics_frame
	projectiles.hit_resolved.disconnect(cb)
	var fired: int = guns[0].shots + guns[1].shots
	var alive := not a.damage.is_destroyed
	for g in guns:
		g.queue_free()
	a.queue_free()
	await _step(2)
	return [hits[0], fired, alive]


func test_flak_hit_rate() -> Array:
	_base()
	var seed0 := MatchRules.match_seed
	var res := []
	for sd in [1, 2, 3, 4]:
		res.append(await _flak_pass(sd))
	MatchRules.match_seed = seed0
	var tot := 0.0
	var alive := 0
	var fired_ok := true
	for r in res:
		tot += r[0]
		alive += 1 if r[2] else 0
		fired_ok = fired_ok and r[1] > 60
	var mean := tot / res.size()
	var ok: bool = mean >= 1.0 and mean <= 3.0 and alive >= 3 and fired_ok
	return [ok, "je Anflug [Treffer, Schuss, überlebt] %s, Mittel %.1f Treffer" % [res, mean]]
