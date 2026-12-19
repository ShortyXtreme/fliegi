extends TestSuite
## M4.3 (Feedback K5, PO-Antwort „der rechte Stick dreht im Flug die Kamera nicht“): Freelook mit dem
## rechten Stick (und der Maus) in Verfolger- und Cockpitkamera, Rückkehr nach Loslassen, auch bei
## Maus-Zielsteuerung; R3 (Zoom halten) setzt den Blick nur nach vorn, solange gedrückt.

const SUITE := "fast"


func _axis(axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _rig() -> Array:
	var a := _spawn(false, 800.0, 100.0, 0.7)
	var pc := PlayerController.new()
	a.add_child(pc)
	a.pilot_seat.possess(pc)
	var cam := CameraRig.new()
	cam.target = a
	cam.player = pc
	world.add_child(cam)
	await _step(20)
	return [a, pc, cam]


func _yaw_of(cam: CameraRig, a: Aircraft) -> float:
	# Winkel zwischen Flugzeug-Vorwärts und Kamera-Blickrichtung (grad, horizontal)
	var f := -a.global_transform.basis.z
	var c := -cam.camera.global_transform.basis.z
	return rad_to_deg(Vector2(f.x, f.z).angle_to(Vector2(c.x, c.z)))


func test_right_stick_turns_look_offset_and_returns() -> Array:
	var r := await _rig()
	var pc: PlayerController = r[1]
	_axis(JOY_AXIS_RIGHT_X, -1.0)         # Stick nach links
	await _step(40)
	var left := pc.look_offset.x
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _step(120)
	var back := pc.look_offset.x
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _step(40)
	var right := pc.look_offset.x
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, -1.0)         # Stick nach oben
	await _step(40)
	var up := pc.look_offset.y
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _step(120)
	var ok: bool = left > 1.0 and right < -1.0 and up > 0.4 and absf(back) < 0.05 and absf(pc.look_offset.y) < 0.05
	return [ok, "links %.2f rad, zurück %.2f, rechts %.2f, hoch %.2f, Ruhe %.2f/%.2f" % [left, back, right, up, pc.look_offset.x, pc.look_offset.y]]


func test_right_stick_works_with_mouse_aim() -> Array:
	var r := await _rig()
	var pc: PlayerController = r[1]
	pc.force_mouse_aim = true             # Arcade + gefangene Maus: früher zog die Maus-Rückkehr den Blick zurück
	await _step(5)
	_axis(JOY_AXIS_RIGHT_X, -1.0)
	await _step(60)
	var held := pc.look_offset.x
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _step(150)
	var back := pc.look_offset.x
	var ok: bool = pc.mouse_aim_active() and held > 2.0 and absf(back) < 0.05
	return [ok, "Maus-Zielsteuerung aktiv %s, Blick gehalten %.2f rad (Ziel 2,6), nach Loslassen %.2f" % [pc.mouse_aim_active(), held, back]]


func test_cameras_follow_look_offset() -> Array:
	var r := await _rig()
	var a: Aircraft = r[0]
	var pc: PlayerController = r[1]
	var cam: CameraRig = r[2]
	var chase0 := _yaw_of(cam, a)
	_axis(JOY_AXIS_RIGHT_X, -1.0)
	await _step(50)
	var chase_l := _yaw_of(cam, a)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _step(150)
	cam.next_mode()       # Cockpit
	await _step(5)
	var cock0 := _yaw_of(cam, a)
	_axis(JOY_AXIS_RIGHT_X, -1.0)
	await _step(50)
	var cock_l := _yaw_of(cam, a)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _step(150)
	var cock_back := _yaw_of(cam, a)
	var ok: bool = absf(chase_l - chase0) > 60.0 and absf(cock_l - cock0) > 60.0 and absf(cock_back - cock0) < 3.0
	return [ok, "Verfolger %.0f° → %.0f°, Cockpit %.0f° → %.0f° → zurück %.0f°" % [chase0, chase_l, cock0, cock_l, cock_back]]


func _r3(pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_RIGHT_STICK
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func test_stick_click_does_not_reset_look_or_zoom() -> Array:
	var r := await _rig()
	var pc: PlayerController = r[1]
	_axis(JOY_AXIS_RIGHT_X, -1.0)
	await _step(40)
	var before := pc.look_offset.x
	# R3 mitgeklickt, während der Stick weit ausgelenkt ist: kein Zoom, Blick bleibt (Feedback K5)
	_r3(true)
	await _step(10)
	var kept := pc.look_offset.x
	var zoom_on_deflected := pc.zoom_held()
	_r3(false)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _step(120)
	# bewusster Zoom: Stick in Ruhe, R3 halten – Zoom an, Blick nach vorn
	_r3(true)
	await _step(5)
	var zoom_on_rest := pc.zoom_held()
	_r3(false)
	var ok: bool = before > 1.0 and kept > 1.0 and not zoom_on_deflected and zoom_on_rest
	return [ok, "vor R3 %.2f, mit R3 bei Stickausschlag %.2f (Zoom %s), R3 in Ruhe: Zoom %s" % [before, kept, zoom_on_deflected, zoom_on_rest]]
