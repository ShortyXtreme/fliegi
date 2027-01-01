extends TestSuite
## M4.9 (PO-Entscheidung 25.12.2026): Flugzeuge in den Hallen. Stellplätze (zwei je Halle, auf die Hallen verteilt),
## Schlepp-Wege ohne Durchclippen (Hallenwand, andere Maschine), KI lässt schleppen und kommt zum Abstellplatz,
## Kette (vordere Maschine zuerst), Hineinschleppen, Schieben von Hand am Spornrad (Wand hält auf), Motor in der Halle
## gesperrt, Funk-Befehl, Mehrspieler-Weg über ServerRequests, Neustart nach Landung bleibt draußen.

const CENTER := Vector3(700, 0, -250)    # Jolt: WorldBoundary nur ±1000 m


func before_each() -> void:
	HangarService.start_in_hall = true


func after_each() -> void:
	HangarService.start_in_hall = false
	GroundCrewBrain.player_probe = Callable()


func _ops() -> Dictionary:
	var l := AirfieldLayout.make_default(0, TerrainWorld.RUNWAY_LENGTH, TerrainWorld.RUNWAY_WIDTH, Nations.BLUE)
	l.center = CENTER
	var board := JobBoard.new()
	board.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	world.add_child(board)
	var host := Node3D.new()
	world.add_child(host)
	var ops := AirfieldOps.new()
	world.add_child(ops)
	ops.setup(l, board, host, [])
	var halls := []
	for k in AirfieldOps.HANGAR_COUNT:
		halls.append(ops.get_node("hangar" if k == 0 else "hangar_%d" % k))
	ops.hangars.setup(l, halls, true)          # Partie-Schalter ohne MatchSetup
	var sm := SpawnManager.new()
	world.add_child(sm)
	GroundCrewBrain.player_probe = func(): return []
	return {l = l, board = board, host = host, ops = ops, hs = ops.hangars, sm = sm}


func _free(s: Dictionary) -> void:
	for br in GroundCrewBrain.all.duplicate():
		var bd: Node = br.body()
		(bd if bd != null else br).queue_free()
	for k in ["ops", "host", "board", "sm"]:
		s[k].queue_free()
	await _step(2)


func _aircraft(s: Dictionary, nm: String) -> Aircraft:
	var a := Aircraft.create(load(FIGHTER), false)
	a.nation_id = Nations.BLUE
	a.name = nm
	a.set_meta("display_name", nm)
	(s.host as Node).add_child(a)
	return a


## Je Halle zwei Stellplätze: beide frei von Wänden, überlappen sich nicht; Schlepp-Wege hinaus (vorn mit belegtem
## hinteren Platz, hinten bei freiem vorderen) und hinein ohne einen Punkt in einer Hallenwand oder anderen Maschine.
func test_berths_and_paths_no_clipping() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var halls := hs.hall_xforms()
	var wall := 0
	for h in hs.halls.size():
		for b in HangarService.BERTHS.size():
			var p := hs.berth_pose(h, b)
			wall += HangarGeometry.wall_hits(p[0], p[1], halls)
	var f := hs.berth_pose(0, HangarService.FRONT)
	var bk := hs.berth_pose(0, HangarService.BACK)
	var overlap := HangarGeometry.aircraft_overlap(f[0], f[1], bk[0], bk[1], 0.25)
	var a := _aircraft(s, "Vorn")
	var b := _aircraft(s, "Hinten")
	a.place_on_ground(f[0], f[1], false)
	b.place_on_ground(bk[0], bk[1], false)
	await _step(2)
	var j: HangarService.Job = hs._plan(a, false, 0)
	var out_wall := hs.path_wall_hits(j, 0.5)
	var out_ac := hs.path_aircraft_hits(j, 0.5)
	var end_ok: bool = j != null and (j.pos[j.pos.size() - 1] as Vector3).distance_to(Vector3(s.l.parking_transform(j.spot).origin.x, 0, s.l.parking_transform(j.spot).origin.z)) < 0.3
	b.queue_free()
	await _step(2)
	var c := _aircraft(s, "Hinten2")
	c.place_on_ground(bk[0], bk[1], false)
	a.place_on_ground(hs.berth_pose(2, HangarService.FRONT)[0], f[1], false)    # vorn in Halle 1 frei
	await _step(2)
	var jb: HangarService.Job = hs._plan(c, false, 0)
	var back_wall := hs.path_wall_hits(jb, 0.5)
	# hinein: von einem Abstellplatz rückwärts auf den hinteren Platz einer leeren Halle
	var sp: Transform3D = s.l.parking_transform(5)
	a.place_on_ground(sp.origin, -sp.basis.z, false)
	await _step(2)
	var ji: HangarService.Job = hs._plan(a, true, -1)
	var in_wall := hs.path_wall_hits(ji, 0.5)
	var in_ac := hs.path_aircraft_hits(ji, 0.5)
	var ok: bool = wall == 0 and not overlap and j != null and out_wall == 0 and out_ac == 0 and end_ok and jb != null \
		and back_wall == 0 and ji != null and in_wall == 0 and in_ac == 0 and ji.berth >= 0
	await _free(s)
	return [ok, "Stellplätze in Wand %d, vorn/hinten überlappen %s; hinaus (vorn): Wand %d, Maschine %d, Ende am Platz %s (%.0f m); hinten: Wand %d; hinein: Wand %d, Maschine %d (Halle %d Platz %d)" % [
		wall, overlap, out_wall, out_ac, end_ok, j.length if j != null else -1.0, back_wall, in_wall, in_ac, ji.hall if ji != null else -1, ji.berth if ji != null else -1]]


## Partiestart/Neubau: SpawnManager stellt Maschinen in die Hallen (erst vorn in allen Hallen, dann hinten), halb
## betankt; Motor in der Halle nicht anlassbar (Hinweis); Neustart nach der Landung bleibt am Abstellplatz.
func test_spawn_in_halls_engine_blocked() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var sm: SpawnManager = s.sm
	var list := []
	for k in 4:
		var a := _aircraft(s, "Blau %d" % (k + 1))
		sm.register_ground(a, null, s.l)
		sm.spawn_on_ground(a, s.l, MatchRules.StartKind.FIRST)
		list.append(a)
	await _step(3)
	var halls_used := {}
	var all_in := true
	for a: Aircraft in list:
		var h := hs.hall_of(a)
		all_in = all_in and h >= 0
		halls_used[h] = true
	var fuel := (list[0] as Aircraft).damage.fuel.fraction()
	var ec := EngineControl.of(list[0])
	var msgs := []
	ec.message.connect(func(t, _w): msgs.append(t))
	ec.toggle()
	await _step(5)
	var blocked := ec.phase == EngineControl.Phase.OFF and not msgs.is_empty() and String(msgs[0]).contains("Halle")
	var hard := ec.hard_start_problem()
	var land := _aircraft(s, "Gelandet")
	sm.register_ground(land, null, s.l)
	sm.entries[land]["kind"] = MatchRules.StartKind.AFTER_LANDING
	sm.respawn_now(land)
	await _step(2)
	var outside := hs.hall_of(land) < 0
	var ok: bool = all_in and halls_used.size() == 3 and fuel > 0.3 and fuel < 0.7 and blocked and hard != "" and outside
	await _free(s)
	return [ok, "in Hallen %s (Hallen benutzt %d), Tank %.0f %%, Motor gesperrt %s (%s), harter Grund „%s“, nach Landung draußen %s" % [
		all_in, halls_used.size(), fuel * 100.0, blocked, msgs, hard, outside]]


## KI-Pilot mit Auftrag (launch_hold aus) in der Halle: bestellt den Schlepper, wird ohne Wandberührung zum
## Abstellplatz gezogen (kinematisch), danach parking_index = Zielplatz, Motor frei, Abfertigung möglich.
func test_ai_tows_out_and_can_start() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var sm: SpawnManager = s.sm
	var a := _aircraft(s, "Blau 2")
	var br := AIPilotBrain.new()
	world.add_child(br)
	a.pilot_seat.possess(br)
	sm.register_ground(a, br, s.l)
	sm.spawn_on_ground(a, s.l, MatchRules.StartKind.FIRST)
	br.airfield.launch_hold = false
	await _step(30)
	var requested := HangarService.is_pending(a)
	var wall := 0
	var guard := 0
	var j: HangarService.Job = hs.jobs.get(a, null)
	while hs.jobs.has(a) and guard < 2000:
		hs._tick_job(j, 0.25)
		hs.tug.tick(0.25)
		if guard % 4 == 0:
			wall += HangarGeometry.wall_hits(a.global_position, HangarService._nose(a), hs.hall_xforms(), 0.5)
		guard += 1
	await _step(2)
	var spot := j.spot if j != null else -1
	var at_spot := spot >= 0 and Vector2(a.global_position.x - s.l.parking_transform(spot).origin.x,
		a.global_position.z - s.l.parking_transform(spot).origin.z).length() < 0.5
	var idx_ok := br.airfield.parking_index == spot
	var free := EngineControl.of(a).hard_start_problem() == "" and not a.freeze
	var ok: bool = requested and wall == 0 and at_spot and idx_ok and free and not HangarService.in_hall(a)
	await _free(s)
	return [ok, "Schlepper bestellt %s, Wandpunkte unterwegs %d, am Platz %d %s, parking_index %s, Motor frei %s (%d Schritte)" % [
		requested, wall, spot + 1, at_spot, idx_ok, free, guard]]


## M4.9b: In der größeren Halle kommt die hintere Maschine an der vorderen vorbei (Spannweiten getrennt) – kein Umweg
## über die vordere; steht etwas im Weg (Kette), wird erst die vordere hinausgeschleppt.
func test_back_berth_chain() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var f := hs.berth_pose(0, HangarService.FRONT)
	var bk := hs.berth_pose(0, HangarService.BACK)
	var a := _aircraft(s, "Vorn")
	var b := _aircraft(s, "Hinten")
	a.place_on_ground(f[0], f[1], false)
	b.place_on_ground(bk[0], bk[1], false)
	await _step(2)
	var accepted := hs.request_tow(b, false)
	var direct := hs.jobs.has(b) and not hs.jobs.has(a)
	var j: HangarService.Job = hs.jobs.get(b, null)
	var hits := hs.path_aircraft_hits(j, 0.5) if j != null else -1
	hs.finish_now(b)
	# vorne quer gestellt (im Weg): Kette – M4.11: ohne tug.park(), der Schlepper ist noch auf dem Heimweg
	b.place_on_ground(bk[0], bk[1], false)
	var mid := hs.hall_xf(0) * Vector3(5.6, 0, -6.0)
	a.place_on_ground(Vector3(mid.x, 0, mid.z), (hs.hall_xf(0).basis * Vector3(1, 0, 0)).normalized(), false)
	await _step(2)
	hs.request_tow(b, false)
	var chain := hs.jobs.has(a) and hs.queue.any(func(q): return q.aircraft == b)
	var ok: bool = accepted and direct and hits == 0 and chain
	await _free(s)
	return [ok, "angenommen %s, direkt hinaus %s (Berührungen %d), Kette bei Maschine im Weg %s" % [accepted, direct, hits, chain]]


## Spieler zu Fuß am Spornrad: Schieben bewegt die Maschine (Anhänger um das Hauptfahrwerk), seitlich in die Wand
## hält auf (keine Wandpunkte), Loslassen gibt die Maschine frei. Funk-Befehl Kanal 4 „Hinausschleppen“ und der
## Mehrspieler-Weg (ServerRequests._rpc_tow) stellen einen Auftrag.
func test_push_by_hand_and_radio() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var a := _aircraft(s, "Blau 1")
	var f := hs.berth_pose(0, HangarService.FRONT)
	a.place_on_ground(f[0], f[1], false)
	await _step(3)
	var th := hs.attach_handle(a)
	await _step(1)
	var ch := CrewTestUtil.make_crew(world, th.global_position + HangarService._nose(a) * -0.6)
	await _step(1)
	var grabbed := th.grab(ch)
	var start := a.global_position
	var nose := HangarService._nose(a)
	var p := ch.global_position
	for i in 40:                                    # 4 m zum Tor schieben
		p += nose * 0.1
		p = th.constrain(p)
	var moved := Vector2(a.global_position.x - start.x, a.global_position.z - start.z).length()
	var side := Vector3(-nose.z, 0, nose.x)          # nach links (zur Hallenwand)
	for i in 120:
		p += -side * 0.1
		p = th.constrain(p)
	var wall := HangarGeometry.wall_hits(a.global_position, HangarService._nose(a), hs.hall_xforms())
	var blocked := th.blocked_steps > 0
	var engine := HangarService.engine_block(a) != ""
	th.release()
	await _step(2)
	var released := not a.freeze and not th.held() and ch.carried == null
	# Funk und RPC
	a.place_on_ground(f[0], f[1], false)
	await _step(2)
	var n := (s.ops as AirfieldOps).dispatch.command(GroundCrewBrain.Command.TOW_OUT, a)
	var radio := n == 1 and hs.jobs.has(a)
	hs.finish_now(a)
	a.place_on_ground(f[0], f[1], false)
	await _step(2)
	var sr := ServerRequests.new()
	world.add_child(sr)
	var ch2 := CrewTestUtil.make_crew(world, f[0] + Vector3(0, 0, 0), 2)       # M4.11 (M1): Absender mit Figur (Blau)
	sr.simulate_rpc("_rpc_tow", 2, [a.entity_id, false])
	var rpc_ok := hs.jobs.has(a) and int(sr.last_result.get("tow", -1)) == RoleService.Result.OK
	ch2.queue_free()
	var ok: bool = grabbed and moved > 3.0 and wall == 0 and blocked and engine and released and radio and rpc_ok
	var steps := th.blocked_steps
	ch.queue_free()
	sr.queue_free()
	await _free(s)
	return [ok, "angefasst %s, geschoben %.1f m, Wandpunkte %d (aufgehalten %d×), Motor gesperrt %s, losgelassen %s, Funk %s, RPC %s" % [
		grabbed, moved, wall, steps, engine, released, radio, rpc_ok]]


## Nach der Landung: am Abstellplatz „In die Halle schleppen“ – rückwärts hinein, Nase zum Tor, danach in der Halle.
func test_tow_back_in() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var a := _aircraft(s, "Blau 3")
	var sp: Transform3D = s.l.parking_transform(3)
	a.place_on_ground(sp.origin, -sp.basis.z, false)
	await _step(3)
	var ok_req := hs.request_tow(a, true)
	var j: HangarService.Job = hs.jobs.get(a, null)
	hs.finish_now(a)
	await _step(2)
	var inside := hs.hall_of(a) >= 0
	var door := hs.hall_xf(j.hall if j != null else 0).basis * Vector3(0, 0, -1)
	var nose_out := HangarService._nose(a).dot(Vector3(door.x, 0, door.z).normalized()) > 0.95
	var ok: bool = ok_req and inside and nose_out
	await _free(s)
	return [ok, "angenommen %s, in der Halle %s, Nase zum Tor %s" % [ok_req, inside, nose_out]]


## M4.9b: Ausstattung je Halle – feste Teile überlappen sich nicht, liegen in der Halle, keins steht auf einem
## Stellplatz, Schleppweg oder dem Gang zur Anbau-Tür; die drei Hallen sind verschieden (Art, Seed); jede Hallenlampe
## hängt am Bogen; Vorfeld vor dem Tor; Platz-Gebäude (Hallen + Anbau-Fläche, Tanklager, Bunker, Abstellplätze,
## Wagen-Stellplätze) überlappen sich nicht.
func test_hall_dressing_layout() -> Array:
	var s := _ops()
	await _step(2)
	var ops: AirfieldOps = s.ops
	var bad := []
	var kinds := {}
	var seeds := {}
	var lamps := 0
	for k in AirfieldOps.HANGAR_COUNT:
		var h: Node3D = ops.get_node("hangar" if k == 0 else "hangar_%d" % k)
		var root := h.get_node_or_null("Ausstattung")
		if root == null:
			bad.append("Halle %d ohne Ausstattung" % k)
			continue
		kinds[root.get_meta("kind")] = true
		seeds[root.get_meta("seed")] = true
		var sol := HangarDressing.solids(h)
		for i in sol.size():
			var c: Vector3 = sol[i][0]
			var z: Vector3 = sol[i][1]
			if absf(c.x) + z.x * 0.5 > AirfieldOps.HANGAR_HALF_W - 0.3 or absf(c.z) + z.z * 0.5 > AirfieldOps.HANGAR_BACK_Z - 0.3:
				bad.append("H%d Teil %d an der Wand" % [k, i])
			for fz in HangarDressing.free_zones():
				if c.x + z.x * 0.5 > fz[0] and c.x - z.x * 0.5 < fz[1] and c.z + z.z * 0.5 > fz[2] and c.z - z.z * 0.5 < fz[3]:
					bad.append("H%d Teil %d im Weg %s" % [k, i, fz])
			for j in range(i + 1, sol.size()):
				var d: Vector3 = c - (sol[j][0] as Vector3)
				var hh: Vector3 = (z + (sol[j][1] as Vector3)) * 0.5 - Vector3(0.02, 0.02, 0.02)
				if absf(d.x) < hh.x and absf(d.y) < hh.y and absf(d.z) < hh.z:
					bad.append("H%d Teile %d/%d überlappen" % [k, i, j])
		for l: Light3D in root.find_children("*", "Light3D", true, false):
			lamps += 1
			var ay := float(l.get_meta("anchor_y", -1.0))
			var lx := h.to_local(l.global_position).x
			if absf(float(l.get_meta("cable_top", -9.0)) - ay) > 0.02 or absf(ay - HangarDressing.arch_height(lx)) > 0.3:
				bad.append("H%d Lampe ohne Halt" % k)
	# Platz: Grundflächen (Platz-lokal x/z) der Gebäude und Stellplätze
	var l: AirfieldLayout = s.l
	var rects := []
	for k in AirfieldOps.HANGAR_COUNT:
		var hz := l.hangar.z - AirfieldOps.HANGAR_SPACING * k
		var hx := l.hangar.x + AirfieldOps.HANGAR_SHIFT
		rects.append(["Halle %d" % k, hx - AirfieldOps.HANGAR_BACK_Z - (10.5 if k == 0 else 0.0), hx + AirfieldOps.HANGAR_BACK_Z + 14.0,
			hz - AirfieldOps.HANGAR_HALF_W - 0.4, hz + AirfieldOps.HANGAR_HALF_W + 0.4])
	for nm in ["fuel_depot", "ammo_bunker"]:
		var bb := GroundNav.model_aabb(ops.get_node(nm))
		var c := l.to_local(ops.get_node(nm).global_transform * bb.get_center())
		rects.append([nm, c.x - bb.size.z * 0.5, c.x + bb.size.z * 0.5, c.z - bb.size.x * 0.5, c.z + bb.size.x * 0.5])
	for i in l.parking_count():
		var p := l.parking_positions[i]
		rects.append(["Abstellplatz %d" % (i + 1), p.x - 5.4, p.x + 5.4, p.z - 6.0, p.z + 3.0])
	for i in l.vehicle_spawns.size():
		var v := l.vehicle_spawns[i]
		rects.append(["Wagen %d" % i, v.x - 1.5, v.x + 1.5, v.z - 3.5, v.z + 3.5])
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			var a: Array = rects[i]
			var b: Array = rects[j]
			if a[1] < b[2] and a[2] > b[1] and a[3] < b[4] and a[4] > b[3]:
				bad.append("%s überlappt %s" % [a[0], b[0]])
	var ok: bool = bad.is_empty() and kinds.size() == 3 and seeds.size() == 3 and lamps >= 15
	await _free(s)
	return [ok, "Hallenarten %s, Seeds %d, Lampen %d, Fehler %s" % [kinds.keys(), seeds.size(), lamps, bad]]


## M4.9b: Schlepper mit Kollision – Körper und Seil auf GROUND_VEHICLE (Strahl trifft), Person vor dem Kühler hält das
## Schleppen an (danach weiter), fremde Maschine auf dem Anfahrtsweg lässt ihn warten; die Spielerfigur läuft nicht durch.
func test_tug_collision() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var a := _aircraft(s, "Blau 1")
	var f := hs.berth_pose(0, HangarService.FRONT)
	a.place_on_ground(f[0], f[1], false)
	await _step(2)
	hs.request_tow(a, false)
	var j: HangarService.Job = hs.jobs.get(a, null)
	for i in 200:
		hs.tug.tick(0.25)
		hs._tick_job(j, 0.25)
		if j.phase == 1 and j.s > 3.0:
			break
	await _step(2)
	var space := world.get_world_3d().direct_space_state
	var tp := hs.tug.global_position
	var q := PhysicsRayQueryParameters3D.create(tp + Vector3(-4, 0.8, 0.3), tp + Vector3(4, 0.8, 0.3), Layers.GROUND_VEHICLE)
	var hit_body := not space.intersect_ray(q).is_empty()
	var rope_on := hs.tug.rope_body.process_mode != Node.PROCESS_MODE_DISABLED
	# Person vor dem Kühler
	var fwd := -hs.tug.global_transform.basis.z
	var ch := CrewTestUtil.make_crew(world, tp + fwd * 2.2)
	await _step(1)
	var s0 := j.s
	for i in 8:
		hs._tick_job(j, 0.25)
	var stopped := absf(j.s - s0) < 1e-4 and hs.tug.waited > 0
	ch.queue_free()
	await _step(2)
	for i in 4:
		hs._tick_job(j, 0.25)
	var resumed := j.s > s0 + 0.5
	hs.finish_now(a)
	# M4.11: Heimweg über die Schleppspur statt tug.park() – der Schlepper kommt selbst an seinen Stellplatz
	var home_guard := 0
	while hs.tug.state != TowTug.State.PARKED and home_guard < 600:
		hs.tug.tick(0.25)
		home_guard += 1
	var came_home := hs.tug.state == TowTug.State.PARKED and hs.tug.fallbacks == 0
	# fremde Maschine auf dem Anfahrtsweg (Schlepper fährt zur nächsten)
	var b := _aircraft(s, "Blau 2")
	b.place_on_ground(hs.berth_pose(0, HangarService.BACK)[0], f[1], false)
	var blocker := _aircraft(s, "Quer")
	var mid := (hs.tug.global_position + hs.hall_xf(0) * Vector3(5.6, 0, AirfieldOps.HANGAR_FRONT_Z - 4.5)) * 0.5
	blocker.place_on_ground(Vector3(mid.x, 0, mid.z), (hs.hall_xf(0).basis * Vector3(1, 0, 0)).normalized(), false)
	await _step(2)
	hs.request_tow(b, false)
	var w0 := hs.tug.waited
	# M4.13: der Schlepper plant selbst um die Maschine herum (vorher wartete er vor ihr) – er berührt sie nie und kommt
	# an (oder wartet, wo kein Weg ist)
	var touch := 0
	for i in 160:
		hs.tug.tick(0.25)
		if hs.tug.arrived():
			break
		for tq in _tug_points(hs.tug):
			if HangarGeometry.inside_aircraft(tq, blocker.global_position, HangarService._nose(blocker), 0.0):
				touch += 1
	var arrived := hs.tug.arrived()
	var waits := touch == 0 and (arrived or hs.tug.waited > w0)
	var ok: bool = hit_body and rope_on and stopped and resumed and came_home and waits
	await _free(s)
	return [ok, "Körper getroffen %s, Seil mit Kollision %s, hält vor Person %s, fährt weiter %s, allein heim %s (%d Schritte), weicht Maschine aus %s (Berührungen %d, angekommen %s)" % [
		hit_body, rope_on, stopped, resumed, came_home, home_guard, waits, touch, arrived]]


## Grundriss-Punkte des Schleppers (Welt-XZ).
static func _tug_points(t: TowTug) -> Array:
	var out := []
	for lx in [-TowTug.SIZE.x * 0.5, 0.0, TowTug.SIZE.x * 0.5]:
		for lz in [-TowTug.SIZE.z * 0.5, 0.0, TowTug.SIZE.z * 0.5]:
			var q := t.global_transform * Vector3(lx, 0, lz + 0.05)
			out.append(Vector2(q.x, q.z))
	return out


## M4.11 (Prüfung 31.12. S1/S2, Tester „kann in Wand schauen“): Hallen-Kollision nach dem Bogen.
##  * S1: nach open_doors bleiben beide Torpfeiler fest (vorher je 5,6-m-Loch: gleiche Breite wie ein Torflügel),
##    die Toröffnung ist frei.
##  * S2: außen keine unsichtbaren Wände über dem flachen Bogenfuß (Seite, Rückwand-Ecke); innen hält die Dachhaut
##    nahe der Seite (Strahl nach oben trifft unter dem sichtbaren Bogen); die Schulterkamera einer Figur an der
##    Seitenwand (steil nach unten geblickt, Kamera oben) bleibt unter der Dachhaut.
func test_hall_collision_arch() -> Array:
	var s := _ops()
	await _step(3)
	var hs: HangarService = s.hs
	var h: Node3D = hs.halls[0]
	var space := world.get_world_3d().direct_space_state
	var hit := func(a: Vector3, b: Vector3) -> Dictionary:
		var q := PhysicsRayQueryParameters3D.create(h.to_global(a), h.to_global(b), Layers.WORLD)
		var r := space.intersect_ray(q)
		if r.is_empty() or (r.collider as Node).get_parent() != h:
			return {}
		return {pos = h.to_local(r.position)}
	var fz := AirfieldOps.HANGAR_FRONT_Z
	var pier_l: bool = not hit.call(Vector3(-14.0, 2.0, fz - 6.0), Vector3(-14.0, 2.0, fz + 3.0)).is_empty()
	var pier_r: bool = not hit.call(Vector3(14.0, 2.0, fz - 6.0), Vector3(14.0, 2.0, fz + 3.0)).is_empty()
	var door_free: bool = hit.call(Vector3(0.0, 2.0, fz - 6.0), Vector3(0.0, 2.0, fz + 3.0)).is_empty() \
		and hit.call(Vector3(9.0, 2.0, fz - 6.0), Vector3(9.0, 2.0, fz + 3.0)).is_empty() \
		and hit.call(Vector3(-9.0, 2.0, fz - 6.0), Vector3(-9.0, 2.0, fz + 3.0)).is_empty()
	var lintel: bool = not hit.call(Vector3(0.0, 8.0, fz - 6.0), Vector3(0.0, 8.0, fz + 3.0)).is_empty()
	# außen: in 6 m Höhe von der Seite heran bis x = 15 (Bogen dort erst bei x ≈ 14,4) – frei
	var out_side: bool = hit.call(Vector3(26.0, 6.0, 0.0), Vector3(15.0, 6.0, 0.0)).is_empty()
	# außen hinter der Rückwand-Ecke in 8 m Höhe (Bogen bei x = 15 nur ≈ 4,9 m hoch) – frei
	var out_back: bool = hit.call(Vector3(15.0, 8.0, 22.0), Vector3(15.0, 8.0, 5.0)).is_empty()
	# Seite/Boden-Rand weiter fest (Figur läuft nicht hindurch)
	var side_low: bool = not hit.call(Vector3(26.0, 0.8, 0.0), Vector3(10.0, 0.8, 0.0)).is_empty()
	# innen bei x = 15,5 nach oben: Treffer unter der sichtbaren Dachhaut
	var up: Dictionary = hit.call(Vector3(15.5, 1.0, 0.0), Vector3(15.5, 11.0, 0.0))
	var skin := HangarDressing.arch_height(15.5)
	var roof_ok: bool = not up.is_empty() and float(up.pos.y) <= skin + 0.3
	# Schulterkamera an der Seitenwand
	var ch := CrewTestUtil.make_crew(world, h.to_global(Vector3(15.0, 0, 3.0)))
	var dx: Vector3 = h.global_basis.x
	CrewTestUtil.ctl(ch).ci.look_yaw = atan2(dx.x, dx.z)        # Kamera hinter der Figur Richtung Seitenwand
	CrewTestUtil.ctl(ch).ci.look_pitch = -1.1                  # steil nach unten → Kamera oben
	var cam := CrewCamera.new()
	world.add_child(cam)
	await _step(3)
	cam.follow(ch)
	cam.update_now()
	var cl := h.to_local(cam.camera.global_position)
	var cam_ok := absf(cl.x) < AirfieldOps.HANGAR_HALF_W and cl.y < HangarDressing.arch_height(cl.x) - 0.05
	ch.queue_free()
	cam.queue_free()
	var ok: bool = pier_l and pier_r and door_free and lintel and out_side and out_back and side_low and roof_ok and cam_ok
	await _free(s)
	return [ok, "Pfeiler links %s rechts %s, Tor frei %s, Sturz %s; außen Seite frei %s, Rückwand-Ecke frei %s, Seite unten fest %s; Dach innen bei y %.2f (Haut %.2f) %s; Kamera (%.2f, %.2f) Haut %.2f %s" % [
		pier_l, pier_r, door_free, lintel, out_side, out_back, side_low, float(up.get("pos", Vector3(0, -1, 0)).y), skin, roof_ok,
		cl.x, cl.y, HangarDressing.arch_height(cl.x), cam_ok]]


## Grundriss des Schleppers (Ecken und Mitte) in einer Maschine außer der geschleppten?
func _tug_in_aircraft(hs: HangarService) -> bool:
	var t := hs.tug
	var f := -t.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var r := Vector3(-f.z, 0, f.x)
	for m in GroundNav.movers:
		if not (m is Aircraft) or m == t.towed or not is_instance_valid(m):
			continue
		for lx in [-TowTug.SIZE.x * 0.5, 0.0, TowTug.SIZE.x * 0.5]:
			for lz in [-TowTug.SIZE.z * 0.5, 0.0, TowTug.SIZE.z * 0.5]:
				var q: Vector3 = t.global_position + r * lx + f * lz
				if HangarGeometry.inside_aircraft(Vector2(q.x, q.z), (m as Node3D).global_position, -(m as Node3D).global_transform.basis.z, 0.0):
					return true
	return false


## M4.11 (Prüfung 31.12. S3, Tester „Schlepper bleibt hängen“): drei Maschinen in drei Hallen, alle drei Aufträge auf
## einmal (Warteschlange), danach nur der echte Ablauf (_physics_process) – kein tug.park() zwischen den Aufträgen.
## Alle drei kommen an ihren Abstellplatz, der Schlepper fährt nie durch eine Maschine (Heimweg über die Schleppspur
## statt Luftlinie durch die eben abgestellte) und steht am Ende allein an seinem Stellplatz, ohne Rückfall.
func test_several_tows_in_a_row() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var sm: SpawnManager = s.sm
	var list := []
	for k in 3:
		var a := _aircraft(s, "Blau %d" % (k + 1))
		sm.register_ground(a, null, s.l)
		var p := hs.berth_pose(k, HangarService.FRONT)
		a.place_on_ground(p[0], p[1], false)
		list.append(a)
	await _step(2)
	var accepted := 0
	for a: Aircraft in list:
		if hs.request_tow(a, false):
			accepted += 1
	var through := 0
	var steps := 0
	while steps < 4000 and (not hs.jobs.is_empty() or not hs.queue.is_empty() or hs.tug.state != TowTug.State.PARKED):
		hs._physics_process(0.25)
		if _tug_in_aircraft(hs):
			through += 1
		steps += 1
	await _step(2)
	var spots := {}
	var at_spot := 0
	for a: Aircraft in list:
		if hs.hall_of(a) < 0 and not HangarService.is_pending(a):
			for sp in s.l.parking_count():
				var o: Vector3 = s.l.parking_transform(sp).origin
				if Vector2(a.global_position.x - o.x, a.global_position.z - o.z).length() < 0.6:
					at_spot += 1
					spots[sp] = true
	var home: bool = hs.tug.state == TowTug.State.PARKED and Vector2(hs.tug.global_position.x - hs.tug.home.x, hs.tug.global_position.z - hs.tug.home.z).length() < 0.1
	var ok: bool = accepted == 3 and at_spot == 3 and spots.size() == 3 and through == 0 and home and hs.tug.fallbacks == 0
	var txt := "angenommen %d, am Abstellplatz %d (Plätze %s), Schlepper in Maschine %d×, daheim %s, Rückfall %d, Schritte %d, gewartet %d" % [
		accepted, at_spot, spots.keys(), through, home, hs.tug.fallbacks, steps, hs.tug.waited]
	await _free(s)
	return [ok, txt]


## M4.11 (S3): Rückfall – der Heimweg ist dauerhaft versperrt (Maschine quer auf dem Wegpunkt): nach FALLBACK_WAITS
## Wartezyklen überspringt der Schlepper den Punkt bzw. stellt sich an seinen Stellplatz (kein ewiges Warten).
## M4.13: Der Schlepper sucht den Weg selbst und fährt um die Maschine herum – kein Rückfall, kein Umsetzen.
func test_tug_fallback_when_blocked() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var t := hs.tug
	var start := hs.hall_xf(1) * Vector3(0, 0, AirfieldOps.HANGAR_FRONT_Z - 8.0)
	t._place_at(start, Vector3(1, 0, 0))
	var mid := (Vector3(start.x, 0, start.z) + t.home) * 0.5
	var blocker := _aircraft(s, "Quer")
	blocker.place_on_ground(Vector3(mid.x, 0, mid.z), (t.home - start).normalized().cross(Vector3.UP), false)
	await _step(2)
	t.go_home([])
	var n := 0
	# M4.13 (PO 01.01.: kein Springen/Teleportieren): der Schlepper plant um die quer stehende Maschine herum und fährt
	# heim – ohne Rückfall (vorher: nach FALLBACK_WAITS Wartezyklen an den Stellplatz gesetzt), ohne Berührung, ohne
	# Sprung (je tick höchstens Tempo × Zeit) und ohne Drehsprung
	var touch := 0
	var jump := 0.0
	var turn := 0.0
	var last := t.global_position
	var last_yaw := t.heading()
	while t.state != TowTug.State.PARKED and n < TowTug.FALLBACK_WAITS * 3:
		t.tick(0.25)
		n += 1
		for q in _tug_points(t):
			if HangarGeometry.inside_aircraft(q, blocker.global_position, HangarService._nose(blocker), 0.0):
				touch += 1
		jump = maxf(jump, Vector2(t.global_position.x - last.x, t.global_position.z - last.z).length() - HangarService.TUG_SPEED * 0.25)
		turn = maxf(turn, absf(wrapf(t.heading() - last_yaw, -PI, PI)))
		last = t.global_position
		last_yaw = t.heading()
	var home := t.state == TowTug.State.PARKED and Vector2(t.global_position.x - t.home.x, t.global_position.z - t.home.z).length() < 0.3
	var ok: bool = home and t.fallbacks == 0 and t.nav_stats.fallbacks == 0 and touch == 0 and jump < 0.05 and turn < 0.6
	var txt := "daheim %s nach %d Zyklen, Rückfälle %d/%d, Berührungen %d, größter Sprung %.2f m, größte Drehung je Schritt %.0f°" % [
		home, n, t.fallbacks, t.nav_stats.fallbacks, touch, maxf(jump, 0.0), rad_to_deg(turn)]
	await _free(s)
	return [ok, txt]


## M4.11 (Prüfung 31.12. S4, Tester „Flieger in Munitionswagen“): Wagen zählen als Hindernis.
##  * Schleppen: Tankwagen auf dem Weg – die Maschine wartet davor (kein Punkt im Wagen), fährt weiter, wenn er weg ist.
##  * Schieben von Hand: Lage im Munitionswagen nicht erlaubt (pose_free).
##  * Abstellplatz mit Wagen darauf ist nicht frei (spot_free); Schlepper hält vor einem Wagen (path_clear).
func test_tow_and_push_respect_vehicles() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var ops: AirfieldOps = s.ops
	var sm: SpawnManager = s.sm
	var a := _aircraft(s, "Blau 1")
	var f := hs.berth_pose(0, HangarService.FRONT)
	a.place_on_ground(f[0], f[1], false)
	await _step(2)
	hs.request_tow(a, false)
	var j: HangarService.Job = hs.jobs.get(a, null)
	if j == null:
		await _free(s)
		return [false, "kein Auftrag"]
	# Tankwagen 4 m neben dem Weg (Mitte des Schleppwegs): der Schlepper kommt vorbei, die Tragfläche nicht
	var mp: Array = HangarService.pose_at(j, j.length * 0.55)
	var md: Vector3 = mp[1]
	var truck: GroundVehicle = ops.truck
	truck.place((mp[0] as Vector3) + Vector3(-md.z, 0, md.x) * 4.0, atan2(md.x, md.z))
	await _step(1)
	var in_truck := 0
	var guard := 0
	while hs.jobs.has(a) and guard < 600 and not (j.phase == 1 and j.blocked > 8):
		hs._tick_job(j, 0.25)
		hs.tug.tick(0.25)
		if HangarGeometry.aircraft_vehicle_hit(a.global_position, HangarService._nose(a), HangarGeometry.vehicle_rects([hs.tug]), 0.0):
			in_truck += 1
		guard += 1
	var waited := j.blocked > 0 and hs.jobs.has(a)
	var vh := hs.path_vehicle_hits(j, 0.5)
	# Wagen weg: weiter bis zum Abstellplatz
	truck.place(ops.dispatch.home_of(truck), 0.0)
	await _step(1)
	guard = 0
	while hs.jobs.has(a) and guard < 800:
		hs._tick_job(j, 0.25)
		hs.tug.tick(0.25)
		guard += 1
	var done := not hs.jobs.has(a) and hs.hall_of(a) < 0
	# Schieben von Hand: Munitionswagen direkt neben die Maschine
	var cart: GroundVehicle = ops.cart
	var nose := HangarService._nose(a)
	var side := Vector3(-nose.z, 0, nose.x)
	cart.place(a.global_position + side * 7.0, atan2(nose.x, nose.z))
	await _step(1)
	var push_block := not hs.pose_free(a, a.global_position + side * 1.5, nose)
	var push_free := hs.pose_free(a, a.global_position - side * 0.5, nose)
	# Abstellplatz mit Wagen
	var sp := 5
	var sxf: Transform3D = s.l.parking_transform(sp)
	var free_before := sm.spot_free(s.l, sp)
	cart.place(sxf.origin + sxf.basis.x * 4.0, 0.0)
	await _step(1)
	var free_with := sm.spot_free(s.l, sp)
	# Schlepper vor einem Wagen
	var tf := -hs.tug.global_transform.basis.z
	cart.place(hs.tug.global_position + tf * 3.5, 0.0)
	await _step(1)
	var tug_stops := not hs.tug.path_clear(hs.tug.global_position + tf * 0.5, tf, [])
	var ok: bool = waited and in_truck == 0 and vh > 0 and done and push_block and push_free and free_before and not free_with and tug_stops
	await _free(s)
	return [ok, "Schleppen wartet vor Wagen %s (Schritte im Wagen %d, Wegpunkte im Wagen %d), danach am Platz %s; Schieben in Wagen gesperrt %s, weg davon frei %s; Platz frei ohne/mit Wagen %s/%s; Schlepper hält vor Wagen %s" % [
		waited, in_truck, vh, done, push_block, push_free, free_before, free_with, tug_stops]]


## M4.11 (Prüfung 31.12. M1): Schlepp-RPC prüft den echten Absender – ohne Figur/Rolle (Nation unbekannt) und aus der
## anderen Nation abgewiesen, ebenso wenn ein anderer Mensch im Pilotensitz sitzt; eigene Nation mit freiem Sitz: Auftrag.
func test_tow_rpc_checks_sender() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var a := _aircraft(s, "Blau 1")
	var f := hs.berth_pose(0, HangarService.FRONT)
	a.place_on_ground(f[0], f[1], false)
	await _step(2)
	var sr := ServerRequests.new()
	world.add_child(sr)
	var res := func(peer: int) -> int:
		sr.last_result.erase("tow")
		sr.simulate_rpc("_rpc_tow", peer, [a.entity_id, false])
		return int(sr.last_result.get("tow", -1))
	var unknown: int = res.call(5)
	var job_unknown := hs.jobs.has(a)
	var red := CrewTestUtil.make_crew(world, f[0] + Vector3(30, 0, 0), 3)
	red.nation_id = Nations.RED
	var r_red: int = res.call(3)
	var blue := CrewTestUtil.make_crew(world, f[0] + Vector3(32, 0, 0), 2)
	var pilot := Controller.new()
	pilot.peer_id = 4
	a.add_child(pilot)
	a.pilot_seat.possess(pilot)
	var r_seat: int = res.call(2)
	var job_seat := hs.jobs.has(a)
	a.pilot_seat.release()
	var r_ok: int = res.call(2)
	var job_ok := hs.jobs.has(a)
	var ok: bool = unknown == RoleService.Result.BAD_NATION and not job_unknown and r_red == RoleService.Result.BAD_NATION \
		and r_seat == RoleService.Result.OCCUPIED and not job_seat and r_ok == RoleService.Result.OK and job_ok
	var txt := "ohne Figur %d (Auftrag %s), Rot %d, anderer Mensch im Sitz %d (Auftrag %s), eigene Nation %d (Auftrag %s)" % [
		unknown, job_unknown, r_red, r_seat, job_seat, r_ok, job_ok]
	red.queue_free()
	blue.queue_free()
	sr.queue_free()
	await _free(s)
	return [ok, txt]


## M4.11 (Tester „Flugzeug in Tanker“): Tank-/Munitionswagen stehen nicht auf Schleppwegen. Für jede Halle, jeden
## Stellplatz und jeden Abstellplatz stromab: entlang des ganzen Schleppwegs ≥ 2 m zwischen Maschine und den Wagen
## an ihren Stellplätzen sowie den Wällen ihrer Splitterschutz-Buchten (EarthBerm, Standort = Wagen-Stellplatz);
## am Abstellplatz beim Abfertigen ≥ 2 m zwischen Wagen und Flügelspitze.
func test_vehicles_park_clear_of_tow_paths() -> Array:
	var s := _ops()
	await _step(2)
	var hs: HangarService = s.hs
	var l: AirfieldLayout = s.l
	var ops: AirfieldOps = s.ops
	var rects := HangarGeometry.vehicle_rects([hs.tug])
	# Wälle der Buchten als Rechtecke (Standort = Wagen-Stellplatz, Drehung wie MapPlanner: PI/2)
	for k in mini(2, l.vehicle_spawns.size()):
		var site := Transform3D(Basis(Vector3.UP, PI * 0.5), l.to_scene(l.vehicle_spawns[k]))
		var hl := EarthBerm.INNER_HL_TRUCK if k == 0 else EarthBerm.INNER_HL_CART
		for seg in EarthBerm.revetment_segments(hl):
			var a := site * Vector3((seg.a as Vector2).x, 0, (seg.a as Vector2).y)
			var b := site * Vector3((seg.b as Vector2).x, 0, (seg.b as Vector2).y)
			var d := Vector2(b.x - a.x, b.z - a.z)
			var c := (a + b) * 0.5
			rects.append([Vector2(c.x, c.z), d.normalized(), EarthBerm.BASE_HW, d.length() * 0.5 + EarthBerm.BASE_HW])
	var bad := []
	var paths := 0
	for h in hs.halls.size():
		for berth in HangarService.BERTHS.size():
			var bp := hs.berth_pose(h, berth)
			for sp in l.parking_count():
				var j := HangarService.Job.new()
				j.hall = h
				j.berth = berth
				j.spot = sp
				var xf := l.parking_transform(sp)
				var hd := -xf.basis.z
				if hd.dot(hs._exit_point(h, berth) - xf.origin) > -(HangarService.LANE_IN + HangarService.S_LEN + 1.0):
					continue                                   # nicht stromab (wählt _target_spot nie)
				hs._path_out(j, bp[0], bp[1])
				paths += 1
				var t := 0.0
				while t <= j.length:
					var pd := HangarService.pose_at(j, t)
					if HangarGeometry.aircraft_vehicle_hit(pd[0], pd[1], rects, 2.0):
						bad.append("H%d/%d → %d bei %.0f m" % [h, berth, sp, t])
						break
					t += 0.5
	# Abfertigung: Wagen am Halteplatz neben der Maschine
	var a := _aircraft(s, "Blau 1")
	var sxf: Transform3D = l.parking_transform(2)
	a.place_on_ground(sxf.origin, -sxf.basis.z, false)
	await _step(2)
	var svc := []
	for cart in [false, true]:
		var p = ops.dispatch.vehicle_spot(a, cart)
		if p is Vector3:
			var v: GroundVehicle = ops.cart if cart else ops.truck
			svc.append([Vector2(p.x, p.z), Vector2(-sxf.basis.z.x, -sxf.basis.z.z).normalized(), maxf(v.body_radius, 1.12), v.body_length * 0.5])
	var svc_hit := HangarGeometry.aircraft_vehicle_hit(a.global_position, HangarService._nose(a), svc, 2.0)
	var ok: bool = bad.is_empty() and paths >= 6 and svc.size() == 2 and not svc_hit
	var txt := "Schleppwege %d, zu nah an Wagen/Wall: %s; Abfertigung: Wagen ≥ 2 m zur Flügelspitze %s" % [paths, bad.slice(0, 6), not svc_hit]
	await _free(s)
	return [ok, txt]
