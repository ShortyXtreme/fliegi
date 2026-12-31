extends SceneTree
## M4.11 (Fehlerbehebung Hallen/Schlepper/Kamera): Bilder fix_* für docs/screens_fix/.
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_fix_hallen.gd -- <out_dir> [1,2,…]
## Leichte Szene ohne Landschaft: Platz-Kulisse (AirfieldOps.setup_decor: Hallen, Wagen an ihren Stellplätzen,
## Splitterschutz-Wälle), Schlepper mit Fahrer, Maschine am Seil auf der Schleppspur, Figur an der Spornrad-Deichsel,
## leerer Stellplatz in der Halle, Schulterkamera an der Seitenwand.

var out_dir := "user://"
var only := PackedStringArray()
var cam: Camera3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		only = a[1].split(",")
	_run.call_deferred()


func _shot(name: String, frames := 3) -> void:
	if not (only.is_empty() or only.has(name.substr(0, 1))):
		return
	for i in frames:
		await process_frame
	var p := out_dir.path_join("fix_%s.png" % name)
	root.get_texture().get_image().save_png(p)
	print("gespeichert: ", p)


func _camera(pos: Vector3, at: Vector3, fov := 60.0) -> void:
	if cam == null:
		cam = Camera3D.new()
		root.add_child(cam)
	cam.fov = fov
	cam.position = pos
	cam.look_at(at)
	cam.make_current()


func _env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.70, 0.80)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.42, 0.24)
	gm.roughness = 1.0
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	fl.mesh = pm
	fl.material_override = gm
	fl.position = Vector3(-80, -0.02, 520)
	root.add_child(fl)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.8, 2.4, 0)
	root.add_child(sun)


func _aircraft(pos: Vector3, nose: Vector3) -> Aircraft:
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"))
	a.nation_id = Nations.BLUE
	root.add_child(a)
	a.place_on_ground(pos, nose, true)
	a.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	a.freeze = true
	return a


func _pose(a: Aircraft, p: Vector3, nose: Vector3) -> void:
	a.global_transform = Transform3D(Basis.looking_at(nose, Vector3.UP) * Basis(Vector3.RIGHT, deg_to_rad(a.data.ground_pitch_deg)),
		Vector3(p.x, 0, p.z) + Vector3.UP * a.data.ground_height)


func _run() -> void:
	InputBindings.setup()
	_env()
	var l := AirfieldLayout.make_default(0, TerrainWorld.RUNWAY_LENGTH, TerrainWorld.RUNWAY_WIDTH, Nations.BLUE)
	var ops := AirfieldOps.new()
	root.add_child(ops)
	ops.setup_decor(l, 0)
	for h in ["hangar", "hangar_1", "hangar_2"]:
		var hn := ops.get_node_or_null(h) as Node3D
		if hn != null:
			AirfieldOps.build_hangar_collision(hn)
			HangarService.open_doors(hn)
	# Splitterschutz-Wälle an den Wagen-Stellplätzen (wie MapPlanner: Drehung PI/2)
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = EarthBerm.build_mesh(EarthBerm.revetment_segments(EarthBerm.INNER_HL_TRUCK if k == 0 else EarthBerm.INNER_HL_CART), k)
		mi.material_override = EarthBerm.material()
		root.add_child(mi)
		mi.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), l.to_scene(l.vehicle_spawns[k]))
	var hall := ops.get_node("hangar") as Node3D
	# Maschine am Seil auf der Schleppspur auf Höhe der Bucht des Tankwagens, Schlepper davor
	var lane_x := l.parking_positions[0].x - HangarService.LANE_OFFSET
	var tp := Vector3(lane_x, 0, l.vehicle_spawns[0].z + 2.0)
	var towed := _aircraft(tp, Vector3(0, 0, 1))
	_pose(towed, tp, Vector3(0, 0, 1))
	var tug := TowTug.new()
	root.add_child(tug)
	tug.hold_at(tp + Vector3(0, 0, HangarService.TUG_LEAD), Vector3(0, 0, 1), towed)
	for i in 8:
		await process_frame
	# 1: Vorfeld – Wagen in den Buchten westlich der Schleppspur, Maschine am Seil mit ≥ 2 m Luft
	_camera(tp + Vector3(26, 22, -18), tp + Vector3(-6, 0, 8), 58.0)
	await _shot("1_schleppspur_wagen_buchten")
	# 2: Schlepper mit Fahrer (Nahaufnahme)
	var tg := tug.global_position
	_camera(tg + Vector3(3.6, 2.0, 1.2), tg + Vector3(0, 1.0, 0.2), 50.0)
	await _shot("2_schlepper_fahrer")
	_camera(tg + Vector3(-1.2, 1.9, 3.8), tg + Vector3(0, 1.0, 0.0), 50.0)
	await _shot("3_schlepper_fahrer_hinten")
	# 4: leerer Stellplatz in der Halle (Haltebalken, Radkeile, Ölflecken)
	_camera(hall.to_global(Vector3(-11.0, 2.6, -11.0)), hall.to_global(Vector3(-5.6, 0.0, -2.0)), 60.0)
	await _shot("4_stellplatz_leer")
	# 5: Figur an der Spornrad-Deichsel (Maschine auf dem hinteren Stellplatz)
	var b1: Vector2 = HangarService.BERTHS[HangarService.BACK]
	var nose := hall.global_basis * Vector3(0, 0, -1)
	nose.y = 0.0
	var a := _aircraft(hall.to_global(Vector3(b1.x, 0, b1.y)), nose.normalized())
	var hs := HangarService.new()
	root.add_child(hs)
	var th := TowHandle.new()
	th.service = hs
	th.aircraft = a
	a.add_child(th)
	var ch := CrewCharacter.new()
	root.add_child(ch)
	await process_frame
	var tail := a.global_transform * Vector3(0, 0, TowHandle.TAIL_Z + 1.2)
	ch.global_position = Vector3(tail.x, 0.08, tail.z)
	ch.heading = atan2(nose.x, nose.z)
	ch.look_yaw = ch.heading
	th.grab(ch)
	for i in 10:
		await process_frame
	var cp := ch.global_position
	var cl := hall.to_local(cp)
	_camera(hall.to_global(cl + Vector3(-4.5, 2.4, -2.5)), cp + Vector3(0, 0.7, 0) + nose * 1.2, 55.0)
	await _shot("5_deichsel_spornrad")
	# 6: Schulterkamera an der Seitenwand, steil nach unten – bleibt unter der Dachhaut
	var crew := CrewCharacter.new()
	root.add_child(crew)
	crew.global_position = hall.to_global(Vector3(15.0, 0.08, 3.0))
	var dx: Vector3 = hall.global_basis.x
	crew.look_yaw = atan2(dx.x, dx.z)
	crew.look_pitch = -0.8
	var cc := CrewCamera.new()
	root.add_child(cc)
	await process_frame
	cc.follow(crew)
	crew.look_yaw = atan2(dx.x, dx.z)
	crew.look_pitch = -0.8
	crew.process_mode = Node.PROCESS_MODE_DISABLED
	cc.update_now()
	cc.process_mode = Node.PROCESS_MODE_DISABLED
	cc.camera.make_current()
	await _shot("6_kamera_seitenwand")
	quit(0)
