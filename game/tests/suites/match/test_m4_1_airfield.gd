extends TestSuite
## M4.1 (Feedback M4.0 H1–H3): M4-Bauten am Platz in der echten Hauptszene.
## - Splitterschutzwälle (Erdwall, U-förmig) mit Kollision (WORLD, solid_obstacle) und als Hindernis der
##   Wegsuche; Wagen stehen frei in ihrer Bucht, Einfahrt/Fahrspur/Abstellplätze/Hallen bleiben frei.
## - Tanklager, Bunker, Halle ohne zweiten Platzhalter-Quader; übrige Bauten am Platz mit Kollision.
## - Figur kann nicht in einen Wall laufen, Wagen nicht hineinfahren.
## - Freies Spiel: keine Partie-Dienste/-Anzeigen (Partieuhr „Schutzphase“), Bericht „Freies Spiel“.

var _counter: MatchSelftest.ErrorCounter = null


func before_each() -> void:
	Game.scenario_kind = Game.SCENARIO_MATCH
	MatchSetup.zeitraffer = false
	_counter = MatchSelftest.ErrorCounter.new()
	OS.add_logger(_counter)


func after_each() -> void:
	Game.scenario_kind = &""
	CrewPlayerController.input_blocked = false
	if _counter != null:
		OS.remove_logger(_counter)
	_counter = null


func _game(frames := 30) -> Game:
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(frames)
	return g


func _free(g: Game) -> void:
	g.queue_free()
	await _step(3)


func _space() -> PhysicsDirectSpaceState3D:
	return get_tree().root.get_world_3d().direct_space_state


## Liegt ein Quader (Mitte p, Größe s, Gier yaw) in Kollision mit WORLD (ohne Gelände)?
func _box_hits(p: Vector3, s: Vector3, yaw: float, exclude: Array = []) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	q.shape = bs
	q.transform = Transform3D(Basis(Vector3.UP, yaw), p)
	q.collision_mask = Layers.WORLD
	q.exclude = exclude
	var out := []
	for h in _space().intersect_shape(q, 8):
		var c: Object = h.collider
		if c is StaticBody3D and (c as Node).is_in_group(&"solid_obstacle"):
			out.append(c)
	return out


func test_revetments_solid_and_clear() -> Array:
	var g := await _game()
	var sv := StructureVisuals.current
	var miss := []
	if g.m4 == null or sv == null:
		await _free(g)
		return [false, "keine Partie"]
	var lay: AirfieldLayout = g.blue_ops.layout
	var revs := []
	var hosted := 0
	var solids := 0
	for v: StructureVisual in sv.visuals.values():
		if v.structure.nation_id != Nations.BLUE or not v.at_airfield():
			continue
		match v.kind():
			&"revetment":
				revs.append(v)
			&"hosted":
				hosted += 1
				if v.solid != null:
					miss.append("M3-Gebäude mit zweitem Körper " + String(v.structure.def.id))
		if v.kind() != &"hosted":
			if v.solid == null or not v.solid.is_in_group(&"solid_obstacle") or v.solid.collision_layer != Layers.WORLD:
				miss.append("ohne Kollision " + String(v.structure.site_id))
			else:
				solids += 1
	if revs.size() != 2 or hosted != 3:
		miss.append("Wälle %d, M3-Gebäude %d" % [revs.size(), hosted])
	# Wall steht wirklich: Querschnitt am Seitenarm und an der Rückwand trifft den Körper
	for v: StructureVisual in revs:
		var hl := EarthBerm.inner_hl_for(v.structure.site_id)
		var arm := v.global_transform * Vector3(hl + EarthBerm.BASE_HW, 1.0, -1.0)
		var back := v.global_transform * Vector3(0, 1.0, EarthBerm.BACK_Z - EarthBerm.BASE_HW)
		for p in [arm, back]:
			if _box_hits(p, Vector3(0.4, 0.6, 0.4), 0.0).is_empty():
				miss.append("Wall %s ohne Kollision bei %s" % [v.structure.site_id, lay.to_local(p).snapped(Vector3.ONE * 0.1)])
	# Wagen stehen frei in ihrer Bucht (Wagenkörper + 0,5 m), Fahrspur/Einfahrt frei
	for veh: GroundVehicle in [g.blue_ops.truck, g.blue_ops.cart]:
		var hw := maxf(veh.body_radius, 1.12)
		var hits := _box_hits(veh.global_position + Vector3(0, 1.0, 0), Vector3(hw * 2.0 + 1.0, 1.4, veh.body_length + 1.0),
			veh.heading, [veh.get_rid()])
		if not hits.is_empty():
			miss.append("%s steht im Wall" % veh.name)
	var lane_x := GroundCrewDispatch.LANE_X
	for z in range(int(lay.parking_positions[0].z) - 40, int(lay.parking_positions[lay.parking_count() - 1].z) + 40, 4):
		var p := lay.to_scene(Vector3(lane_x, 0, z)) + Vector3(0, 1.0, 0)
		if not _box_hits(p, Vector3(3.6, 1.4, 3.0), 0.0).is_empty():
			miss.append("Fahrspur blockiert bei z %d" % z)
			break
	for i in lay.parking_count():
		var xf := lay.parking_transform(i)
		if not _box_hits(xf.origin + Vector3(0, 1.5, 0), Vector3(12.0, 2.0, 10.0), 0.0).is_empty():
			miss.append("Abstellplatz %d berührt einen Bau" % i)
	# Wegsuche: Wall ist Hindernis, Weg vom Stellplatz zum Abstellplatz existiert und meidet ihn
	var obs := GroundNav.obstacles([g.blue_ops.truck])
	var r0: StructureVisual = revs[0]
	var arm_c := r0.global_transform * Vector3(EarthBerm.INNER_HL_TRUCK + EarthBerm.BASE_HW, 0, -1.0)
	if GroundNav.min_dist(obs, arm_c.x, arm_c.z) > 0.01:
		miss.append("Wall nicht in der Wegsuche")
	var path := GroundNav.find_path(obs, g.blue_ops.truck.global_position, lay.parking_transform(3).origin + Vector3(-8.5, 0, 0), 2.0)
	if path.is_empty():
		miss.append("kein Weg Stellplatz -> Abstellplatz")
	var prev := g.blue_ops.truck.global_position
	for q in path:
		if not GroundNav.segment_free(obs, prev, q, 1.0):
			miss.append("Weg durch ein Hindernis")
			break
		prev = q
	if _counter != null and not _counter.errors.is_empty():
		miss.append("Fehler: " + _counter.errors[0])
	await _free(g)
	return [miss.is_empty(), "fehlt: %s" % str(miss) if not miss.is_empty() else
		"2 Wälle, %d Bauten am Platz mit Kollision, M3-Gebäude ohne Doppel, Fahrspur/Abstellplätze frei, Weg %d Punkte" % [
		solids, path.size()]]


## Figur läuft gegen die Rückwand, Wagen fährt gegen einen Seitenarm: beide bleiben davor stehen.
func test_cannot_walk_or_drive_into_revetment() -> Array:
	var g := await _game()
	var sv := StructureVisuals.current
	if g.m4 == null or sv == null:
		await _free(g)
		return [false, "keine Partie"]
	var rev: StructureVisual = null
	for v: StructureVisual in sv.visuals.values():
		if v.structure.nation_id == Nations.BLUE and v.kind() == &"revetment":
			rev = v
			break
	# Figur: in der Bucht vor der Rückwand, läuft 6 s Richtung Rückwand
	var ch := CrewTestUtil.make_crew(get_tree().root, rev.global_transform * Vector3(-3.0, 0, -2.0), 9)
	var c := CrewTestUtil.ctl(ch)
	var back_dir := rev.global_transform.basis * Vector3(0, 0, -1)
	c.ci.look_yaw = atan2(-back_dir.x, -back_dir.z)
	c.ci.move = Vector2(0, 1)
	await _step(360)
	var ch_local := rev.global_transform.affine_inverse() * ch.global_position
	var wall_inner := EarthBerm.BACK_Z
	# Wagen: Munitionswagen aus seiner Bucht seitlich gegen den Arm (Fahrer mit Vollgas, Lenkung 0)
	var cart: AmmoCart = g.blue_ops.cart
	var cart_rev: StructureVisual = null
	for v: StructureVisual in sv.visuals.values():
		if v.structure.nation_id == Nations.BLUE and v.kind() == &"revetment" \
				and v.global_position.distance_to(cart.global_position) < 4.0:
			cart_rev = v
	var dc := CrewTestUtil.FixedCrewController.new()
	dc.pi.throttle = 1.0
	cart.add_child(dc)
	cart.driver_seat.release()
	cart.driver_seat.possess(dc)
	# Kurs = lokale +X des Walls (zum Arm), d. h. Wagen-Vorwärts (-Z) zeigt auf den Arm
	var arm_dir := cart_rev.global_transform.basis * Vector3(1, 0, 0)
	cart.place(cart.global_position, atan2(-arm_dir.x, -arm_dir.z))
	await _step(300)
	var cart_local := cart_rev.global_transform.affine_inverse() * cart.global_position
	var hl := EarthBerm.inner_hl_for(cart_rev.structure.site_id)
	# Flanke steigt 2 m auf 1,25 m: Kapsel bzw. Wagenkörper berühren sie oberhalb des Fußes
	var ok_ch: bool = ch_local.z > wall_inner - 0.5
	var ok_cart: bool = cart_local.x + cart.body_length * 0.5 < hl + 1.3
	var bow := cart_local.x + cart.body_length * 0.5
	cart.driver_seat.release()
	ch.queue_free()
	await _free(g)
	return [ok_ch and ok_cart, "Figur bleibt vor der Rückwand (z lokal %.2f, Wand innen %.1f), Wagen vor dem Arm (Bug x %.2f, Arm innen %.1f)" % [
		ch_local.z, wall_inner, bow, hl]]


## Freies Spiel (Luftkampf): keine Partie-Dienste, keine Partieuhr, kein Splitterschutz-Platzhalter;
## der Bericht nennt die Spielart richtig.
func test_free_play_has_no_match_parts() -> Array:
	Game.scenario_kind = Game.SCENARIO_COMBAT
	var g := await _game()
	var found := []
	if g.m4 != null:
		found.append("MatchSetup")
	for pair in [["Economy", Economy.current], ["StructureVisuals", StructureVisuals.current], ["MatchDirector", MatchDirector.current],
			["RoleService", RoleService.current]]:
		if pair[1] != null:
			found.append(pair[0])
	if not g.find_children("*", "MatchHud", true, false).is_empty():
		found.append("MatchHud")
	if g.hud.ground_hud.channels.size() != 4:
		found.append("Funkkanäle %d" % g.hud.ground_hud.channels.size())
	var label := Feedback.scenario_label(g)
	await _free(g)
	Game.scenario_kind = Game.SCENARIO_MATCH
	var gm := await _game()
	var label_m := Feedback.scenario_label(gm)
	await _free(gm)
	var ok := found.is_empty() and label == "Freies Spiel" and label_m == "Partie gegen Rot"
	return [ok, "im Freien Spiel gefunden: %s; Bericht „%s“ / „%s“" % [str(found), label, label_m]]
