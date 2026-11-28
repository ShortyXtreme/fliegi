extends TestSuite
## M3.15 (Tester-Feedback 16-14-38 „ansicht flieger und nicht fallschirm“): Nach dem Notausstieg
## folgt die Kamera dem Fallschirmspringer, nicht dem abstürzenden Flugzeug.


func test_camera_follows_parachute() -> Array:
	var a := _spawn(false, 800.0, 80.0, 0.8)
	var cam := CameraRig.new()
	world.add_child(cam)
	cam.target = a
	await _step(10)
	var ok_eject: bool = a.damage.eject(true)
	await _step(150)
	var chute := CameraRig.parachute_of(a)
	var d_chute := cam.global_position.distance_to(chute.global_position) if chute != null else INF
	var d_plane := cam.global_position.distance_to(a.global_position)
	cam.queue_free()
	var ok: bool = ok_eject and chute != null and d_chute < 25.0 and d_plane > 40.0
	return [ok, "Ausstieg %s, Kamera–Fallschirm %.1f m, Kamera–Flugzeug %.1f m" % [ok_eject, d_chute, d_plane]]
