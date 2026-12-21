extends SceneTree
## Gefechtsstand in der Halle (docs/arbeitsplaetze_konzept.md): Bilder der Halle mit Lagetisch und Arbeitsplätzen.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1920x1080 --script res://tools/screenshot_gefechtsstand.gd -- <out_dir> [vorher|nachher]
## Leichte Szene: Dienste wie am Tisch (screenshot_tisch.gd), Halle (hangar.glb) mit Boden und Sonne, keine Landschaft.
## „vorher“ = Stand M4.5 (nur der Planungstisch in der Halle), „nachher“ = Gefechtsstand-Ecke mit Steckbrett und
## Arbeitsplätzen, dazu je ein Bild eines offenen Arbeitsplatzes und der Abstimmung am Lagetisch.

var out_dir := "user://"
var what := "nachher"
var B := Nations.BLUE
var hall: Node3D
var cam: Camera3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		what = a[1]
	_run.call_deferred()


func _shot(name: String, frames := 4) -> void:
	for i in frames:
		await process_frame
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("gefechtsstand_%s_%s.png" % [what, name])
	img.save_png(p)
	print("gespeichert: ", p)


func _wait(s: float) -> void:
	await create_timer(s).timeout
	await process_frame
	await process_frame


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	root.add_child(n)
	return n


var services: Dictionary = {}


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
	var red := eco.nation(Nations.RED)
	for id in [&"refinery", &"ore_mine", &"oil_field"]:
		var st = red.first_of(id)
		if st != null:
			svc.observe(B, st.position + Vector3(0, 600, 0), 700.0)
	services = {clock = clock, eco = eco, rs = rs, bus = bus, intel = svc, td = td}
	if what != "vorher":
		var w := Gefechtsstand.create_services(root, clock, rs, bus)
		services.merge(w)


func _room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.70, 0.80)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.62, 0.60)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.38, 0.22)
	gm.roughness = 1.0
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	fl.mesh = pm
	fl.material_override = gm
	fl.position.y = -0.02
	root.add_child(fl)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.75, 2.6, 0)
	root.add_child(sun)
	hall = AirfieldOps.load_model("hangar")
	root.add_child(hall)
	AirfieldOps.dress_hangar(hall)


func _camera(pos: Vector3, at: Vector3, fov := 62.0) -> void:
	if cam == null:
		cam = Camera3D.new()
		root.add_child(cam)
	cam.fov = fov
	cam.position = pos
	cam.look_at(at)
	cam.make_current()


func _run() -> void:
	InputBindings.setup()
	_services()
	_room()
	if what == "vorher":
		await _vorher()
	elif what == "lagetisch":
		await _lagetisch_only()
	else:
		await _nachher()
	quit(0)


## Stand M4.5: Planungstisch in der ersten Halle (MatchSetup.TABLE_OFFSET, Halle mit Tor nach +X → lokal (3, 7)).
func _vorher() -> void:
	var t := PlanningTable.new()
	t.nation_id = B
	t.mode_3d = 1
	t.with_model = true
	hall.add_child(t)
	t.position = Vector3(3.0, 1.0, 7.0)
	await _views()


func _views() -> void:
	_camera(Vector3(4.5, 1.7, -12.0), Vector3(0.0, 1.4, 4.0))
	await _wait(1.0)
	await _shot("1_hallentor")
	_camera(Vector3(-1.5, 1.7, -1.5), Vector3(1.0, 1.0, 6.0))
	await _wait(0.5)
	await _shot("2_innen")
	_camera(Vector3(0.0, 5.6, -2.5), Vector3(0.0, 0.3, 5.2), 75.0)
	await _wait(0.5)
	await _shot("3_ecke_oben")


func _nachher() -> void:
	var post := Gefechtsstand.new()
	post.nation_id = B
	post.services_ready = true
	hall.add_child(post)
	await _views()
	# Steckbrett von nah
	var pb: Node3D = post.peg_board
	_camera(post.to_global(Gefechtsstand.PEG_POS + Vector3(-0.6, 1.6, -2.3)), post.to_global(Gefechtsstand.PEG_POS + Vector3(0, 1.45, 0)), 55.0)
	(services.rs as RoleService).request_take(1, B, RoleService.Role.SUPPLY)
	pb.call("refresh")
	await _wait(0.5)
	await _shot("4_steckbrett")
	# Arbeitsplatz Nachschub geöffnet (Schreibstube): Kamera schwenkt auf den Platz, Mappe mit Lager und Eingangskorb
	var wp: Workplace = post.workplace(Workplaces.SUPPLY)
	Laufzettel.current.send(0, B, RoleService.Role.WORKSHOP, Laufzettel.AMMO, {})
	wp.open_for(1, null)
	await _wait(1.5)
	await _shot("5_schreibstube_nachschub")
	wp.close()
	var rp: Workplace = post.workplace(Workplaces.RECON)
	(services.rs as RoleService).request_take(1, B, RoleService.Role.RECON)
	rp.open_for(1, null)
	await _wait(1.5)
	await _shot("6_auswertung_aufklaerung")
	rp.close()
	await _lagetisch(post)


func _lagetisch_only() -> void:
	var post := Gefechtsstand.new()
	post.nation_id = B
	hall.add_child(post)
	_camera(Vector3(-1.5, 1.7, -1.5), Vector3(1.0, 1.0, 6.0))
	await _wait(1.0)
	await _lagetisch(post)


## Lagetisch: Abstimmung (Lagebesprechung)
func _lagetisch(post: Gefechtsstand) -> void:
	print("Lagetisch öffnen")
	(services.rs as RoleService).request_take(1, B, RoleService.Role.COMMAND)
	(services.rs as RoleService).request_take(2, B, RoleService.Role.FIELD)     # Mitspieler am Tisch: Abstimmung wartet
	Council.current.set_present(2, B, true)
	var t: PlanningTable = post.table
	t.open_for(1, null)
	print("Lagetisch offen")
	await _wait(1.8)
	print("gewartet")
	var red := (services.eco as Economy).nation(Nations.RED)
	var ref = red.first_of(&"refinery")
	if ref != null:
		ReconPins.current.pin_now(B, ref.id)
	Council.current.propose(1, B, Council.Topic.RESEARCH, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH,
		{node_id = (services.eco as Economy).nation(B).research.choosable()[0]}))
	(t.map as StrategyMap).refresh()
	await _wait(0.8)
	await _shot("7_lagetisch_abstimmung")
