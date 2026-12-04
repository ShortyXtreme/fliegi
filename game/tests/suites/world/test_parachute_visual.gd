extends TestSuite
## M3.17 (Tester-Feedback 13-30-35 „keine Person am Fallschirm“): Pilotfigur unter der Kappe, Leinen,
## Kappe Ø ≈ 7,3 m (CDA_OPEN), Fallschirmkamera hat Pilot und Kappe gleichzeitig im Bild.


func test_parachute_visual_scale() -> Array:
	var p := Parachute.new()
	world.add_child(p)
	p.global_position = Vector3(0, 500, 0)
	p._build_visual()
	p._apply_open(1.0)
	var canopy: MeshInstance3D = p._canopy.get_child(0)
	var ab := canopy.get_aabb()
	var dia := maxf(ab.size.x, ab.size.z) * p._canopy.scale.x
	var fig: Node3D = p.get_node("Pilot")
	var head_y := 1.75
	var rim_y := p._canopy.position.y
	var lines: MeshInstance3D = p.get_node("Lines")
	var n_lines := (lines.mesh as ArrayMesh).surface_get_array_len(0) / 2
	p.queue_free()
	var ok := dia > 6.8 and dia < 7.8 and fig != null and fig.get_child_count() >= 8 \
		and rim_y - head_y > 3.5 and rim_y < 8.0 and n_lines == Parachute.GORES
	return [ok, "Kappe Ø %.2f m, Rand %.1f m über dem Gurt (Kopf %.2f m), Figur %d Teile, %d Leinen" % [
		dia, rim_y, head_y, fig.get_child_count() if fig else 0, n_lines]]


func test_parachute_camera_frames_pilot_and_canopy() -> Array:
	var a := _spawn(false, 900.0, 80.0, 0.8)
	var cam := CameraRig.new()
	world.add_child(cam)
	cam.target = a
	await _step(10)
	a.damage.eject(true)
	await _step(300)
	var chute := CameraRig.parachute_of(a)
	var feet := chute.global_position if chute else Vector3.ZERO
	var apex := feet + Vector3.UP * (Parachute.CANOPY_Y + Parachute.CANOPY_H)
	var c := cam.camera
	var in_view := func(q: Vector3) -> bool:
		if c.is_position_behind(q):
			return false
		var sp := c.unproject_position(q)
		var vs := c.get_viewport().get_visible_rect().size
		return sp.x > 0.0 and sp.y > 0.0 and sp.x < vs.x and sp.y < vs.y
	var ok_feet: bool = chute != null and in_view.call(feet)
	var ok_apex: bool = chute != null and in_view.call(apex)
	var dist := cam.global_position.distance_to(feet)
	cam.queue_free()
	return [ok_feet and ok_apex and dist < 25.0, "Füße im Bild %s, Kappenscheitel im Bild %s, Abstand %.1f m" % [
		ok_feet, ok_apex, dist]]
