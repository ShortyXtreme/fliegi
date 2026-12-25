extends SceneTree
## M4.9 (Hallen und Büro-Anbau): Bilder für docs/screens_m4_9/.
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1920x1080 --script res://tools/screenshot_m4_9.gd -- <out_dir>
## Leichte Szene wie tools/screenshot_gefechtsstand.gd (Dienste, Halle mit Boden und Sonne, keine Landschaft), dazu
## eine Maschine in der Halle, der Büro-Anbau mit Lagetisch, Arbeitsplätzen, Forschungs- und Bewaffnungstafel, ein
## Schlepper mit Maschine am Seil vor dem Tor und das Blatt „Wünsche“ am Werkstattbüro.

var out_dir := "user://"
var B := Nations.BLUE
var hall: Node3D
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
	var p := out_dir.path_join("m4_9_nachher_%s.png" % name)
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
	_log("Dienste")
	_services()
	_log("Raum")
	_room()
	_log("Anbau")
	var post := Gefechtsstand.new()
	post.nation_id = B
	post.services_ready = true
	hall.add_child(post)
	var nose := hall.global_basis * Vector3(0, 0, -1)
	var b0: Vector2 = HangarService.BERTHS[HangarService.FRONT]
	var b1: Vector2 = HangarService.BERTHS[HangarService.BACK]
	var a1 := _aircraft(hall.to_global(Vector3(b0.x, 0, b0.y)), nose, "Blau 1")
	_aircraft(hall.to_global(Vector3(b1.x, 0, b1.y)), nose, "Blau 2")
	var rs: RoleService = services.rs
	# Wünsche an der Bewaffnungstafel (ein KI-entschiedener, einer offen)
	var aw: ArmsWishes = services.wishes
	aw.aircraft_of = func(_n: int, p: int) -> int: return a1.entity_id if p == 1 else 0
	aw.wish(1, B, &"hmg_127")
	aw.wish(1, B, &"jabo_light")
	_log("Szene fertig")
	await _wait(1.2)
	_log("erstes Bild")
	# 1: Halle von vorn – Maschinen in der Halle, Tor offen, Tür zum Anbau hinten
	_camera(hall.to_global(Vector3(3.0, 2.2, -19.0)), hall.to_global(Vector3(0.0, 2.0, 6.0)), 60.0)
	await _wait(1.0)
	await _shot("1_halle_maschinen")
	# 2: Blick durch die Tür in den Anbau (Steckbrett rechts, Lagetisch, Pulte)
	_camera(hall.to_global(Vector3(-0.4, 1.65, 6.6)), hall.to_global(Vector3(0.6, 1.3, 15.0)), 66.0)
	await _wait(0.6)
	await _shot("2_tuer_anbau")
	# 3: Anbau von der Ecke: Lagetisch mit Teppich, Hängelampen am Balken, Staub im Lichtkegel, Schreibstube
	_camera(hall.to_global(Vector3(-6.2, 2.2, 9.8)), hall.to_global(Vector3(2.0, 0.9, 16.0)), 72.0)
	await _wait(0.6)
	await _shot("3_anbau_lagetisch")
	# 4: Arbeitsplatz-Ecke Flugleitung/Werkstatt mit KI-Figuren, Tischlampen, Aktenschrank
	_camera(hall.to_global(Vector3(2.8, 1.7, 12.4)), hall.to_global(Vector3(8.4, 1.0, 15.0)), 62.0)
	await _wait(0.6)
	await _shot("4_pulte_figuren")
	# 5: Rückwand: Einsatztafel, Lage, Forschung, Bewaffnung mit Wunschzetteln
	(services.clock as SimClock).advance_steps(int(ArmsWishes.AI_DELAY_S) + 2)
	aw.tick()
	aw.wish(1, B, &"mgff_20")
	post.arms_board.refresh()
	post.research_board.refresh()
	_camera(hall.to_global(Vector3(4.2, 1.7, 15.2)), hall.to_global(Vector3(4.6, 1.6, 19.3)), 64.0)
	await _wait(0.6)
	await _shot("5_forschung_bewaffnung")
	# 6: Schlepper vor dem Tor, Maschine am Seil
	var tug := TowTug.new()
	root.add_child(tug)
	var out_p := hall.to_global(Vector3(-1.5, 0, -15.0))
	a1.global_transform = Transform3D(Basis.looking_at(nose, Vector3.UP) * Basis(Vector3.RIGHT, deg_to_rad(a1.data.ground_pitch_deg)),
		out_p + Vector3.UP * a1.data.ground_height)
	tug.hold_at(out_p + nose * HangarService.TUG_LEAD, nose, a1)
	_camera(hall.to_global(Vector3(-14.0, 3.0, -27.0)), hall.to_global(Vector3(-1.0, 1.2, -16.0)), 55.0)
	await _wait(0.8)
	await _shot("6_schlepper")
	# 7: Werkstattbüro – Blatt „Wünsche“ (Rolle Werkstatt beim Spieler)
	rs.request_take(1, B, RoleService.Role.WORKSHOP)
	var wp: Workplace = post.workplace(Workplaces.WORKSHOP)
	wp.open_for(1, null)
	post.update_figures()
	await _wait(1.5)
	var file := wp.panel.find_children("*", "OperationsFile", true, false)
	if not file.is_empty():
		(file[0] as OperationsFile).page = 2
		(file[0] as OperationsFile).queue_redraw()
	await _wait(0.8)
	await _shot("7_werkstatt_wuensche")
	wp.close()
	quit(0)
