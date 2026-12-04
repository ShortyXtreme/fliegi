extends TestSuite
## M3.17 (Tester-Feedback 13-20-34): Abstellplatz-Marke als 3D-Ring am Boden, Etikett nur im freien
## Bildbereich, Off-Screen-Pfeil im unteren Mittelband – nie über den HUD-Panels (unten links bis 19 %,
## unten rechts ab 79 %, oben Kompass/Meldungen).


func _setup() -> Array:
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.global_position = Vector3(0, 3, 0)
	cam.look_at(Vector3(0, 2, -100), Vector3.UP)
	cam.make_current()
	var g := ParkingGuide.new()
	world.add_child(g)
	g.cam = cam
	g.from = Vector3.ZERO
	g.active = true
	return [cam, g]


func _panels_free(p: Vector2, vs: Vector2) -> bool:
	# Panels bei kleinen Fenstern (960×540): links bis 28 %, rechts ab 68 % (Pfeil-Halbbreite 3 %)
	var left := p.x < vs.x * 0.31 and p.y > vs.y * 0.55
	var right := p.x > vs.x * 0.65 and p.y > vs.y * 0.65
	var top := p.y < vs.y * 0.1
	var keybar := p.y > vs.y * 0.92
	return not (left or right or top or keybar)


func test_parking_marker_ground_and_safe_arrow() -> Array:
	var e := _setup()
	var cam: Camera3D = e[0]
	var g: ParkingGuide = e[1]
	var vs := g.get_viewport_rect().size
	# Ziel 90 m links hinten (wie im Bericht: Pfeil zeigte nach links)
	g.target = Vector3(-80, 0, 40)
	await _step(2)
	g.queue_redraw()
	await get_tree().process_frame
	var mode_off := g.last_mode
	var pos_off := g.last_pos
	var marker_ok := g.marker != null and g.marker.is_inside_tree() and g.marker.visible \
		and absf(g.marker.global_position.y) < 0.5 and g.marker.get_node("Ring") != null
	# Ziel voraus
	g.target = Vector3(5, 0, -90)
	await _step(2)
	g.queue_redraw()
	await get_tree().process_frame
	var mode_on := g.last_mode
	var pos_on := g.last_pos
	# Alle Peilungen: Pfeil bleibt im freien Band
	var all_free := true
	for k in 36:
		var p := ParkingGuide.safe_arrow_pos(vs, deg_to_rad(k * 10.0 - 180.0))
		all_free = all_free and _panels_free(p, vs)
	g.active = false
	await _step(2)
	var hidden := g.marker == null or not g.marker.visible
	g.queue_free()
	cam.queue_free()
	var ok := mode_off == "arrow" and _panels_free(pos_off, vs) and marker_ok and mode_on == "label" \
		and _panels_free(pos_on, vs) and all_free and hidden
	return [ok, "seitlich: %s bei %s, voraus: %s bei %s, 3D-Ring am Boden %s, alle Peilungen frei %s, aus %s" % [
		mode_off, pos_off, mode_on, pos_on, marker_ok, all_free, hidden]]
