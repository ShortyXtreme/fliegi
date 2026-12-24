extends SceneTree
## M4.7 Paket 2 (docs/feedback_m4_6_analyse.md, Paket 2): Nachher-Bilder ohne Landschaft (schnell, auch mit Software-GL).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1920x1080 --script res://tools/screenshot_m4_7.gd -- <out_dir> <knie|hud|akte|halle|lagetisch>
## knie      – Kniekarte als Kartenbrett mit Zelluloidhülle und Lederband (L19)
## hud       – Boden-HUD zu Fuß: Abfertigung wartet (Feld oben rechts leer, Funk-Zettel unten), läuft, Cockpit im Stand (L2, L18)
## akte      – Werkstattbüro als Betriebsakte (L3), Rolle am Pult holen (L23)
## halle     – Partiestart vor dem Steckbrett mit Übergabezettel (L13, L5)
## lagetisch – Lagetisch mit zugeklappter Mappe, Abstimmung klappt auf (L6, L22)

var out_dir := "user://"
var what := "knie"
var B := Nations.BLUE
var services := {}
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
	var p := out_dir.path_join("m4_7_%s.png" % name)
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
	for id in [&"refinery", &"ore_mine", &"oil_field", &"ammo_factory"]:
		var st = red.first_of(id)
		if st != null:
			svc.observe(B, st.position + Vector3(0, 600, 0), 700.0)
	services = {clock = clock, eco = eco, rs = rs, bus = bus, intel = svc, td = td}
	var w := Gefechtsstand.create_services(root, clock, rs, bus)
	services.merge(w)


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


func _run() -> void:
	InputBindings.setup()
	_services()
	match what:
		"knie":
			await _knie()
		"hud":
			await _hud()
		"akte":
			_room()
			await _akte()
		"halle":
			_room()
			await _halle()
		"lagetisch":
			_room()
			await _lagetisch()
	quit(0)


# --- Kniekarte ---------------------------------------------------------------------------------------------------

func _knie() -> void:
	_sky()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.55, 0.64, 0.72)
	bg.size = Vector2(root.size)
	layer.add_child(bg)
	var ground := ColorRect.new()
	ground.color = Color(0.36, 0.45, 0.26)
	ground.position = Vector2(0, root.size.y * 0.58)
	ground.size = Vector2(root.size.x, root.size.y * 0.42)
	layer.add_child(ground)
	var ne := (services.eco as Economy).nation(Nations.RED)
	var ref = ne.first_of(&"refinery")
	if ref != null:
		RoleDesk.current.desk(B).focus[0] = {target_id = ref.id, pos = ref.position, set_s = 0.0, met = false}
	var mine = ne.first_of(&"ore_mine")
	if mine != null:
		RoleDesk.current.desk(B).focus[1] = {target_id = mine.id, pos = mine.position, set_s = 0.0, met = false}
	var k := KneeMap.new()
	k.nation_id = B
	k.terrain = services.td
	k.view = NationView.new(B)
	k.visible = true
	layer.add_child(k)
	var s := HudStyle.ui_scale(Vector2(root.size))
	k.scale = Vector2(s, s)
	k.position = Vector2(root.size.x - (24.0 + KneeMap.W) * s, root.size.y * 0.5 - KneeMap.H * 0.5 * s - 40.0 * s)
	await _wait(0.5)
	await _shot("kniekarte")


# --- Boden-HUD ---------------------------------------------------------------------------------------------------

class FakeHud:
	extends CanvasLayer
	var aircraft: Node3D = null
	var combat = null
	var hit_debug_visible := false


func _hud() -> void:
	_sky()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.50, 0.58, 0.40)
	bg.size = Vector2(root.size)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	var h := FakeHud.new()
	root.add_child(h)
	var g := GroundHud.create(h)
	h.add_child(g)
	g.set_context(InputBindings.Context.CREW)
	var ta := Turnaround.new()
	ta.best_path = "user://screenshot_bestzeit.cfg"
	g.turnaround = ta
	ta.running = true
	ta.waiting = true
	GroundHud.radio_hint_shown = false
	await _wait(0.3)
	g.show_radio_hint_once()
	await _wait(0.5)
	await _shot("hud_1_warten_zettel_unten")
	ta.waiting = false
	ta.elapsed = 47.0
	g.timer.notice_left = 0.0
	await _wait(0.5)
	await _shot("hud_2_abfertigung_laeuft")


# --- Gefechtsstand -----------------------------------------------------------------------------------------------

func _post() -> Gefechtsstand:
	var post := Gefechtsstand.new()
	post.nation_id = B
	post.services_ready = true
	hall.add_child(post)
	return post


func _akte() -> void:
	var post := _post()
	# drei Maschinen am Platz für die Wartungskarten: eine heil, eine beschädigt, eine fast leer
	var data: AircraftData = load(Game.FIGHTER)
	for i in 3:
		var a := Aircraft.create(data)
		a.nation_id = B
		a.set_meta("display_name", "Blau %d" % (i + 1))
		root.add_child(a)
		a.global_position = Vector3(30.0 + i * 15.0, -50.0, 40.0)
		a.freeze = true
		var dm = a.damage
		if dm != null:
			dm.fuel.set_fraction([0.5, 0.82, 0.12][i])
			if i == 1:
				dm.hp[DamageModel.Zone.WING_L] *= 0.35
				dm.hp[DamageModel.Zone.TAIL] *= 0.6
			if i == 2:
				dm.hp[DamageModel.Zone.ENGINE] *= 0.2
	_camera(Vector3(0, 1.7, -3), Vector3(0, 1.2, 4))
	await _wait(0.5)
	var wp: Workplace = post.workplace(Workplaces.WORKSHOP)
	wp.open_for(1, null)
	await _wait(1.5)
	await _shot("akte_1_werkstatt_ki")
	(wp.panel as WorkplacePanel).press((wp.panel as WorkplacePanel).buttons()[0], {kind = Workplace.TAKE_ROLE})
	await _wait(1.2)
	await _shot("akte_2_werkstatt_eigene_rolle")
	wp.close()


func _halle() -> void:
	var post := _post()
	(services.rs as RoleService).request_take(1, B, RoleService.Role.WORKSHOP)
	post.peg_board.cycle_handover(1)
	var spot := post.start_spot()
	_camera(spot.origin + Vector3.UP * 1.65 + spot.basis.z * 0.6, spot.origin + Vector3.UP * 1.45 - spot.basis.z * 2.0, 62.0)
	await _wait(1.0)
	await _shot("halle_start_vor_steckbrett")


func _lagetisch() -> void:
	var post := _post()
	_camera(Vector3(-1.5, 1.7, -1.5), Vector3(1.0, 1.0, 6.0))
	await _wait(0.8)
	var rs := services.rs as RoleService
	rs.request_take(1, B, RoleService.Role.COMMAND)
	rs.request_take(2, B, RoleService.Role.FIELD)
	Council.current.set_present(2, B, true)
	var red := (services.eco as Economy).nation(Nations.RED)
	var ref = red.first_of(&"refinery")
	if ref != null:
		ReconPins.current.pin_now(B, ref.id)
	post.table.open_for(1, null)
	await _wait(1.8)
	await _shot("lagetisch_1_mappe_zu")
	Council.current.propose(1, B, Council.Topic.RESEARCH, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH,
		{node_id = (services.eco as Economy).nation(B).research.choosable()[0]}))
	(post.table.map as StrategyMap).refresh()
	await _wait(0.8)
	await _shot("lagetisch_2_abstimmung_mappe_auf")
