extends TestSuite
## M4.11 (Prüfung 31.12. M7, Tester M4.10 „kann in Wand schauen“): Außenkameras dürfen nicht hinter Wände rücken.
##  * Wand näher als der frühere Mindestabstand (2 m): die Kamera bleibt vor der Wand (vorher auf 2 m hinter die Wand).
##  * Kugelradius ≥ halbe Diagonale der Nahebene (sonst schneidet die Nahebene die Wand an).
##  * Absturz- und Fallschirmkamera halten ebenfalls vor Gebäuden (vorher ohne Prüfung).

const SUITE := "fast"


func _wall(center: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	wall.add_child(cs)
	world.add_child(wall)
	wall.global_position = center
	return wall


func _rig(a: Aircraft) -> CameraRig:
	var cam := CameraRig.new()
	cam.target = a
	world.add_child(cam)
	return cam


## Wand 1 m hinter dem Drehpunkt: Ergebnis vor der Wandfläche (z < 1,0 − Radius·0,9), nicht 2 m dahinter.
func test_arm_never_behind_close_wall() -> Array:
	var a := _spawn(false, 300.0)
	a.freeze = true
	var cam := _rig(a)
	await _step(2)
	var pivot := a.global_position + Vector3(0, 0, 0)
	var w := _wall(pivot + Vector3(0, 0, 1.1), Vector3(30, 30, 0.2))      # Fläche bei z + 1,0
	await _step(2)
	var p := cam.clear_view(pivot, pivot + Vector3(0, 0, 16))
	var front := pivot.z + 1.0
	var ok := cam.arm_pulled and p.z < front - cam.arm_radius() * 0.9
	w.queue_free()
	return [ok, "Wandfläche z %.2f, Kamera z %.2f (Radius %.2f), gezogen %s" % [front - pivot.z, p.z - pivot.z, cam.arm_radius(), cam.arm_pulled]]


## Radius ≥ halbe Nahebenen-Diagonale (near 0,3 m, Sichtfeld 80°, 16:9) – Konstante und laufender Wert.
func test_arm_radius_covers_near_plane() -> Array:
	var a := _spawn(false, 300.0)
	var cam := _rig(a)
	await _step(2)
	var need := CameraRig.near_half_diagonal(0.3, 80.0, 16.0 / 9.0)
	cam.camera.near = 0.3
	cam.camera.fov = 80.0
	var r := cam.arm_radius()
	var ok := CameraRig.ARM_RADIUS >= CameraRig.near_half_diagonal(0.3, 70.0, 16.0 / 9.0) and r >= need
	return [ok, "halbe Diagonale %.3f m (80°), Konstante %.2f, laufend %.3f" % [need, CameraRig.ARM_RADIUS, r]]


## Absturzkamera (fallendes Wrack) und Fallschirmkamera mit Wand zwischen Ziel und Wunschposition: Kamera vor der Wand.
func test_crash_and_chute_cam_stop_at_wall() -> Array:
	var a := _spawn(false, 300.0)
	a.freeze = true
	var cam := _rig(a)
	await _step(2)
	var p := a.global_position
	# Absturzkamera: Wunsch p + (0, 9, 30) bei Flugrichtung −Z; Wand bei z + 10
	var w := _wall(p + Vector3(0, 0, 10.0), Vector3(80, 80, 0.4))
	await _step(2)
	cam._crash_dir = Vector3(0, 0, -1)
	cam.global_position = p + Vector3(0, 9, 30)
	for i in 3:
		cam._update_crash_cam(a.global_transform, 1.0)
	var crash_z := cam.global_position.z - p.z
	# Fallschirmkamera: Wunsch hinter dem Springer (−_chute_dir · 19 m), Wand bei z + 8
	w.global_position = p + Vector3(0, 0, 8.0)
	await _step(2)
	var chute := Node3D.new()
	world.add_child(chute)
	chute.global_position = p
	cam._chute_dir = Vector3(0, 0, -1)
	cam.global_position = p + Vector3(0, 5, 19)
	for i in 3:
		cam._update_chute_cam(chute, 1.0)
	var chute_z := cam.global_position.z - p.z
	chute.queue_free()
	w.queue_free()
	var ok := crash_z < 10.0 - 0.2 and chute_z < 8.0 - 0.2
	return [ok, "Absturzkamera z %.1f (Wand 9,8), Fallschirmkamera z %.1f (Wand 7,8)" % [crash_z, chute_z]]
