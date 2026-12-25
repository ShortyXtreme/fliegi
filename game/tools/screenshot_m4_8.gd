extends SceneTree
## M4.8 „Arbeitsplätze Teil B“: Nachher-Bilder der Arbeitsplätze im Gefechtsstand (ohne Landschaft, schnell).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1920x1080 --script res://tools/screenshot_m4_8.gd -- <out_dir> <was>
## was: schreibstube | auswertung | flugleitung | werkstatt | bereitschaft | lagetisch

var out_dir := "user://"
var what := "schreibstube"
var B := Nations.BLUE
var S := {}
var cam: Camera3D
var hall: Node3D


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
	var p := out_dir.path_join("m4_8_%s.png" % name)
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


## Dienste wie in der Partie (MatchSetup._services, ohne Flugbetrieb).
func _services() -> void:
	var clock := _node(SimClock.new(), "SimClock") as SimClock
	_node(GroundTargetRegistry.new(), "GroundTargets")
	var eco := _node(Economy.new(), "Economy") as Economy
	var convoys := _node(ConvoyService.new(), "Convoys") as ConvoyService
	var build := _node(BuildService.new(), "Build") as BuildService
	var md := _node(MatchDirector.new(), "MatchDirector") as MatchDirector
	var svc := _node(IntelService.new(), "Intel") as IntelService
	var rs := _node(RoleService.new(), "Roles") as RoleService
	var bus := _node(RequestBus.new(), "Requests") as RequestBus
	var rr := _node(RadioReports.new(), "Radio") as RadioReports
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	eco.setup(td, clock)
	convoys.setup(eco, RoadNet.from_terrain(td), clock)
	build.setup(eco, convoys, clock)
	md.setup(eco, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	eco.register_handlers(rs)
	convoys.register_handlers(rs)
	build.register_handlers(rs)
	var desk := RoleDesk.create(root, clock, rs)
	var gs := Gefechtsstand.create_services(root, clock, rs, bus)
	var planners := []
	for n in Nations.COUNT:
		var sp := SquadronPlanner.new().setup(n)
		sp.register(clock)
		planners.append(sp)
	MapRelief.prepare(td, false)
	clock.advance_steps(4)
	S = {clock = clock, eco = eco, rs = rs, bus = bus, intel = svc, td = td, convoys = convoys, build = build, desk = desk,
		radio = rr, planners = planners}
	S.merge(gs)


func _sky() -> void:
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


func _room() -> void:
	_sky()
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


func _post() -> Gefechtsstand:
	var post := Gefechtsstand.new()
	post.nation_id = B
	post.services_ready = true
	hall.add_child(post)
	return post


func _key(code: int) -> void:
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = p
		Input.parse_input_event(ev)
		await process_frame


func _run() -> void:
	InputBindings.setup()
	_services()
	_room()
	var post := _post()
	await _wait(0.4)
	match what:
		"schreibstube":
			await _schreibstube(post)
		"auswertung":
			await _auswertung(post)
		"flugleitung":
			await _flugleitung(post)
	quit(0)


func _sees_enemy() -> void:
	var red := (S.eco as Economy).nation(Nations.RED)
	for id in [&"refinery", &"ore_mine", &"oil_field", &"ammo_factory"]:
		var st = red.first_of(id)
		if st != null:
			(S.intel as IntelService).observe(B, st.position + Vector3(0, 600, 0), 700.0)


func _schreibstube(post: Gefechtsstand) -> void:
	var rs := S.rs as RoleService
	var eco := S.eco as Economy
	var clock := S.clock as SimClock
	var ne := eco.nation(B)
	rs.request_take(1, B, RoleService.Role.SUPPLY)
	var wp: Workplace = post.workplace(Workplaces.SUPPLY)
	# Verlauf: Tanklager und Bunker verbrauchen über 25 min
	var fs := ne.first_of(&"fuel_store")
	var ab := ne.first_of(&"ammo_bunker")
	ne.set_min_stock(fs.id, Goods.AVGAS, NationEconomy.capacity_of(ne.store(fs.id), Goods.AVGAS) * 0.5)
	for k in 50:
		Goods.take(ne.store(fs.id), Goods.AVGAS, 260.0 + 80.0 * sin(k * 0.4))
		Goods.take(ne.store(ab.id), Goods.AMMO_792, 140.0)
		if k % 9 == 4:
			Goods.take(ne.store(ab.id), Goods.BOMB50, 2.0)
		wp.history.sample(NationView.new(B), 30.0 * k, true)
	# zwei Kolonnen unterwegs (eine hält im Wald)
	for id in [&"fuel_store", &"ammo_bunker"]:
		var c := RoleTabs.convoy_cmd(B, ne, id)
		if not c.is_empty():
			rs.submit(1, B, RoleService.Role.SUPPLY, c)
	clock.advance_steps(260)
	var cs := S.convoys as ConvoyService
	for c in cs.convoys(B):
		if c.to_store == ab.id and c.is_moving():
			rs.submit(1, B, RoleService.Role.SUPPLY, RoleCommand.make(RoleCommand.CONVOY_HALT, {convoy_id = c.id, forest = true}))
	ne.set_store_priority([fs.id, ab.id])
	clock.advance_steps(2)
	# Halle: Lagertafel mit Kreidezahlen, Fahrtenbrett
	wp.update_hall_props()
	var gp := wp.global_position
	var fwd := -wp.global_transform.basis.z
	_camera(gp + Vector3.UP * 1.7 - fwd * 2.4 + wp.global_transform.basis.x * 0.3, gp + Vector3.UP * 1.55 + fwd * 0.6, 55.0)
	await _wait(0.8)
	await _shot("schreibstube_0_halle_kreidetafel")
	wp.open_for(1, null)
	await _wait(1.4)
	await _shot("schreibstube_1_lager")
	await _key(KEY_PAGEDOWN)
	await _wait(0.5)
	var p := wp.panel as WorkplacePanel
	p.activate_spot("kasten")
	await _wait(0.4)
	await _shot("schreibstube_2_fahrtenbrett")
	wp.close()


func _auswertung(post: Gefechtsstand) -> void:
	var rs := S.rs as RoleService
	var clock := S.clock as SimClock
	_sees_enemy()
	# Aufklärungsflug über die Raffinerie (Luftbild), eine unsichere Meldung aus dem Horchfunk
	var red := (S.eco as Economy).nation(Nations.RED)
	var ref = red.first_of(&"refinery")
	if ref != null:
		(S.intel as IntelService).observe_ex(B, ref.position + Vector3(0, 900, 0), 900.0, IntelService.Source.RECON_FLIGHT, 1.0, true)
	var fs = red.first_of(&"fuel_store")
	if fs != null:
		(S.intel as IntelService).intel(B).report(fs.id, DamageEvent.TargetKind.STRUCTURE, Nations.RED, &"fuel_store", fs.position,
			IntelService.Source.RADIO_INTERCEPT, 0.35, SimClock.now_s())
	var ri := S.intercept as RadioIntercept
	clock.advance_steps(240)
	for i in 6:
		ri.listen(B, Nations.RED)
	rs.request_take(1, B, RoleService.Role.RECON)
	var wp: Workplace = post.workplace(Workplaces.RECON)
	wp.open_for(1, null)
	await _wait(1.4)
	var p := wp.panel as WorkplacePanel
	if fs != null and p.akte.spot_by_id("bild:%d" % fs.id) != null:
		p.akte.spot_by_id("bild:%d" % fs.id).grab_focus()
	await _wait(0.6)
	await _shot("auswertung_1_leuchttisch_lupe")
	wp.close()


func _flugleitung(post: Gefechtsstand) -> void:
	var rs := S.rs as RoleService
	var eco := S.eco as Economy
	var ne := eco.nation(B)
	rs.request_take(1, B, RoleService.Role.FIELD)
	var fs := ne.first_of(&"fuel_store")
	if fs != null:
		fs.state = Structure.State.DAMAGED
	var wp: Workplace = post.workplace(Workplaces.FIELD)
	wp.open_for(1, null)
	await _wait(1.4)
	var p := wp.panel as WorkplacePanel
	if fs != null:
		p.activate_spot("anlage:%d" % fs.id)
	(S.clock as SimClock).advance_steps(2)
	p.activate_spot("baukarte:flak_position")
	await _wait(0.8)
	await _shot("flugleitung_1_bauplan")
	wp.close()
