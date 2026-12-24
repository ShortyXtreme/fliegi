extends TestSuite
## M4.7 Paket 1 (Feedback M4.6 L1, 15-16-54 „kamera kann in den boden“): Verfolger (mit Umsehen) und Orbit
## blieben ohne Geländegrenze; im Stand am Boden schaute die Kamera von unten durch den Platz. Jetzt halten
## alle Außenkameras Abstand zu Gelände und Gebäuden (Spring-Arm + Mindesthöhe); die Kameras zu Fuß und im
## Fahrzeug (CrewCamera) ebenso.

const SUITE := "fast"


func _rig(a: Aircraft) -> CameraRig:
	var cam := CameraRig.new()
	cam.target = a
	world.add_child(cam)
	return cam


func _ground_gap(p: Vector3) -> float:
	return p.y - WorldGround.height_at(p.x, p.z)


## Orbit nach unten gedreht (Bild 15-16-54: Kamera unter dem Platz) – Kamera bleibt über dem Boden.
func test_orbit_below_ground_is_clamped() -> Array:
	var a := _spawn(true)
	var cam := _rig(a)
	cam.mode = CameraRig.Mode.ORBIT
	var worst := INF
	for pitch in [0.3, 0.8, 1.2, 1.4]:
		cam.orbit_pitch = pitch
		for k in 4:
			cam.orbit_yaw = k * PI * 0.5
			await _step(2)
			worst = minf(worst, _ground_gap(cam.camera.global_position))
	var ok := worst >= CameraRig.GROUND_CLEAR - 0.05
	return [ok, "kleinster Abstand Kamera–Boden %.2f m (Soll ≥ %.2f)" % [worst, CameraRig.GROUND_CLEAR]]


## Verfolger mit Umsehen steil nach oben (Kamera wandert unter das Flugzeug) – bleibt über dem Boden.
func test_chase_freelook_up_is_clamped() -> Array:
	var a := _spawn(true)
	var pc := PlayerController.new()
	a.add_child(pc)
	a.pilot_seat.possess(pc)
	var cam := _rig(a)
	cam.player = pc
	cam.mode = CameraRig.Mode.CHASE
	await _step(5)
	var worst := INF
	for t in 90:
		pc.look_offset = Vector2(0.0, 1.4)       # Blick ganz nach oben
		cam._process(1.0 / 60.0)
		worst = minf(worst, _ground_gap(cam.camera.global_position))
		await get_tree().process_frame
	var ok := worst >= CameraRig.GROUND_CLEAR - 0.05
	return [ok, "kleinster Abstand Kamera–Boden %.2f m beim Umsehen" % worst]


## Gebäude zwischen Flugzeug und Orbit-Kamera: die Kamera rückt vor die Wand.
func test_orbit_stops_before_building() -> Array:
	var a := _spawn(true)
	var cam := _rig(a)
	cam.mode = CameraRig.Mode.ORBIT
	cam.orbit_pitch = -0.05
	cam.orbit_yaw = 0.0
	cam.orbit_dist = 30.0
	await _step(2)
	var free_d := cam.camera.global_position.distance_to(a.global_position)
	# Wand 12 m hinter dem Flugzeug (Richtung Kamera), 20 m breit, 10 m hoch, Ebene WORLD
	var dir := cam.camera.global_position - a.global_position
	dir.y = 0.0
	dir = dir.normalized()
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 10, 1)
	cs.shape = box
	wall.add_child(cs)
	world.add_child(wall)
	wall.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), a.global_position + dir * 12.0 + Vector3(0, 3, 0))
	await _step(3)
	var d := cam.camera.global_position.distance_to(a.global_position)
	var ok: bool = free_d > 25.0 and d < 12.0 and cam.arm_pulled
	return [ok, "frei %.1f m, mit Wand %.1f m (Wand bei 12 m), gezogen %s" % [free_d, d, cam.arm_pulled]]


## Zu Fuß und im Fahrzeug: Kamera über dem Boden auch bei Blick steil nach oben (CrewCamera).
func test_crew_camera_stays_above_ground() -> Array:
	var c := CrewCharacter.new()
	world.add_child(c)
	c.global_position = TestWorld.RUNWAY_START + Vector3(30, 0.1, 0)
	var cc := CrewCamera.new()
	world.add_child(cc)
	cc.follow(c)
	var worst := INF
	for pitch in [0.6, 1.0, 1.3, 1.5]:
		c.look_pitch = pitch
		cc.update_now()
		worst = minf(worst, _ground_gap(cc.camera.global_position))
	var ok := worst >= CrewCamera.GROUND_CLEAR - 0.05
	return [ok, "kleinster Abstand %.2f m" % worst]
