extends SceneTree
## M4.9b (größere Hallen, Ausstattung, Fenster, Vorfeld): Bilder m4_9b_* für docs/screens_m4_9/.
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1920x1080 --script res://tools/screenshot_m4_9b.gd -- <out_dir>
## Leichte Szene wie tools/screenshot_gefechtsstand.gd (Dienste, Halle mit Boden und Sonne, keine Landschaft), dazu
## eine Maschine in der Halle, der Büro-Anbau mit Lagetisch, Arbeitsplätzen, Forschungs- und Bewaffnungstafel, ein
## Schlepper mit Maschine am Seil vor dem Tor und das Blatt „Wünsche“ am Werkstattbüro.

var out_dir := "user://"
var B := Nations.BLUE
var hall: Node3D
var halls: Array[Node3D] = []
var cam: Camera3D
var services: Dictionary = {}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		only = a[1].split(",")
	_run.call_deferred()


## Optional: nur diese Bildnummern (zweites Argument „1,7“).
var only := PackedStringArray()


func _want(n: String) -> bool:
	return only.is_empty() or only.has(n)


func _shot(name: String, frames := 2) -> void:
	if not _want(name.substr(0, 1)):
		return
	for i in frames:
		await process_frame
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("m4_9b_%s.png" % name)
	img.save_png(p)
	print("gespeichert: ", p, " nach ", Time.get_ticks_msec() / 1000.0, " s")


func _wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < int(s * 1000.0) or n < 2:
		await process_frame
		n += 1
		if n % 5 == 0:
			_log("Bild %d" % n)


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	root.add_child(n)
	return n


func _services() -> void:
	var clock := _node(SimClock.new(), "SimClock") as SimClock
	_node(GroundTargetRegistry.new(), "GroundTargets")
	var eco := _node(Economy.new(), "Economy") as Economy
	var rs := _node(RoleService.new(), "Roles") as RoleService
	var bus := _node(RequestBus.new(), "Requests") as RequestBus
	_node(RadioReports.new(), "Radio")
	var svc := _node(IntelService.new(), "Intel") as IntelService
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	eco.setup(td, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	RoleDesk.create(root, clock, rs)
	MapRelief.prepare(td, false)
	clock.advance_steps(4)
	services = {clock = clock, eco = eco, rs = rs, bus = bus, intel = svc, td = td}
	services.merge(Gefechtsstand.create_services(root, clock, rs, bus))
	_node(OrdnancePlanner.new(), "Ordnance")


func _room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.70, 0.80)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72)       # Himmelsblau (Quelle des bläulichen Hallenbodens)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.38, 0.22)
	gm.roughness = 1.0
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	fl.mesh = pm
	fl.material_override = gm
	fl.position.y = -0.02
	root.add_child(fl)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.75, 2.6, 0)
	root.add_child(sun)
	var ops := AirfieldOps.new()
	root.add_child(ops)
	hall = AirfieldOps.load_model("hangar")
	hall.name = "hangar"
	ops.add_child(hall)
	AirfieldOps.dress_hangar(hall)
	ops._hangar_collision(hall)
	HangarService.open_doors(hall)
	HangarDressing.dress(hall, 0, 3)
	for k in [1, 2]:
		var h2 := AirfieldOps.load_model("hangar")
		h2.name = "hangar_%d" % k
		ops.add_child(h2)
		h2.position = Vector3(48.0 * k, 0, 0)
		AirfieldOps.dress_hangar(h2)
		HangarService.open_doors(h2)
		HangarDressing.dress(h2, k, 3 + 7 * k)
		halls.append(h2)


func _camera(pos: Vector3, at: Vector3, fov := 62.0) -> void:
	if cam == null:
		cam = Camera3D.new()
		root.add_child(cam)
	cam.fov = fov
	cam.position = pos
	cam.look_at(at)
	cam.make_current()


func _aircraft(pos: Vector3, nose: Vector3, nm: String) -> Aircraft:
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"))
	a.name = nm
	a.nation_id = B
	a.set_meta("display_name", nm)
	root.add_child(a)
	a.place_on_ground(pos, nose, true)
	a.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	a.freeze = true
	return a


func _log(t: String) -> void:
	print("[%.1f s] %s" % [Time.get_ticks_msec() / 1000.0, t])


func _run() -> void:
	InputBindings.setup()
	_services()
	_room()
	var post := Gefechtsstand.new()
	post.nation_id = B
	post.services_ready = true
	hall.add_child(post)
	var nose := hall.global_basis * Vector3(0, 0, -1)
	var b0: Vector2 = HangarService.BERTHS[HangarService.FRONT]
	var b1: Vector2 = HangarService.BERTHS[HangarService.BACK]
	var a1 := _aircraft(hall.to_global(Vector3(b0.x, 0, b0.y)), nose, "Blau 1")
	_aircraft(hall.to_global(Vector3(b1.x, 0, b1.y)), nose, "Blau 2")
	_aircraft(halls[0].to_global(Vector3(b1.x, 0, b1.y)), nose, "Blau 3")
	_log("Szene fertig")
	await _wait(1.0)
	# 1: Halle 1 innen – Maschinen auf markierten Plätzen, Lampen am Bogen, Oberlichter, Deko, Fenster zum Anbau
	_camera(hall.to_global(Vector3(12.0, 2.4, -10.5)), hall.to_global(Vector3(-3.0, 1.6, 8.0)), 66.0)
	await _wait(0.6)
	await _shot("1_halle_innen")
	# 2: aus dem Anbau durch das Fenster in die Halle
	_camera(post.to_global(Vector3(-4.3, 1.6, 10.8)), post.to_global(Vector3(-4.6, 1.1, 2.0)), 64.0)
	await _wait(0.6)
	await _shot("2_fenster_anbau_halle")
	# 3: Vorfeld mit Platten, Leitlinien, T-Marken, Hallennummer; Schlepper zieht Blau 1 hinaus
	var tug := TowTug.new()
	root.add_child(tug)
	var out_p := hall.to_global(Vector3(b0.x, 0, -16.0))
	a1.global_transform = Transform3D(Basis.looking_at(nose, Vector3.UP) * Basis(Vector3.RIGHT, deg_to_rad(a1.data.ground_pitch_deg)),
		out_p + Vector3.UP * a1.data.ground_height)
	tug.hold_at(out_p + nose * HangarService.TUG_LEAD, nose, a1)
	_camera(hall.to_global(Vector3(16.0, 6.5, -34.0)), hall.to_global(Vector3(0.0, 1.0, -14.0)), 62.0)
	await _wait(0.6)
	await _shot("3_vorfeld_schlepper")
	# 4: Halle 2 (Werkstatt) innen
	_camera(halls[0].to_global(Vector3(10.0, 2.6, -9.0)), halls[0].to_global(Vector3(-6.0, 1.4, 8.0)), 66.0)
	await _wait(0.6)
	await _shot("4_halle2_werkstatt")
	# 5: Halle 3 (Lager) innen
	_camera(halls[1].to_global(Vector3(9.0, 2.6, -10.0)), halls[1].to_global(Vector3(-7.0, 1.2, 7.0)), 66.0)
	await _wait(0.6)
	await _shot("5_halle3_lager")
	quit(0)
