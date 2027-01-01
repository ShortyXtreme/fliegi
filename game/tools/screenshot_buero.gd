extends SceneTree
## M4.13 „Büro übersichtlicher“: Bilder aller Pulte im Büro-Anbau (jedes Blatt), vorher und nachher gleich bedient.
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_buero.gd -- <out_dir> <vorher|nachher> [pulte,…]
## Pulte: schreibstube, auswertung, flugleitung, werkstatt, bereitschaft (Standard: alle). Leichte Szene ohne Halle und
## Landschaft (nur Dienste, Himmel, Boden); je Pult werden alle Blätter der Akte der Reihe nach aufgeschlagen.

var out_dir := "user://"
var tag := "nachher"
var only := PackedStringArray()
var B := Nations.BLUE
var S := {}
var cam: Camera3D
var world: Node3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		tag = a[1]
	if a.size() > 2:
		only = a[2].split(",")
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("%s_%s.png" % [tag, name])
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
	_node(OrdnancePlanner.new(), "Ordnance")
	for n in Nations.COUNT:
		var sp := SquadronPlanner.new().setup(n)
		sp.register(clock)
	MapRelief.prepare(td, false)
	clock.advance_steps(4)
	S = {clock = clock, eco = eco, rs = rs, bus = bus, intel = svc, td = td, convoys = convoys, build = build, desk = desk, radio = rr}
	S.merge(gs)


func _room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36, 0.30, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.60, 0.56)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	world = Node3D.new()
	world.name = "Welt"
	root.add_child(world)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 1.6, 3)
	cam.make_current()


func _aircraft(nm: String, tail_hp: float) -> void:
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"))
	a.nation_id = B
	a.set_meta("display_name", nm)
	world.add_child(a)
	a.position = Vector3(randf_range(-30, 30), 0.0, -40.0 - randf() * 10.0)
	a.damage.hp[DamageModel.Zone.TAIL] = a.damage.hp_max[DamageModel.Zone.TAIL] * tail_hp


func _key(code: int) -> void:
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = p
		Input.parse_input_event(ev)
		await process_frame


func _want(n: String) -> bool:
	return only.is_empty() or only.has(n)


func _run() -> void:
	InputBindings.setup()
	_services()
	_room()
	_prepare()
	await _wait(0.3)
	for pair in [["schreibstube", Workplaces.SUPPLY, RoleService.Role.SUPPLY], ["auswertung", Workplaces.RECON, RoleService.Role.RECON],
			["flugleitung", Workplaces.FIELD, RoleService.Role.FIELD], ["werkstatt", Workplaces.WORKSHOP, RoleService.Role.WORKSHOP],
			["bereitschaft", Workplaces.PILOTS, -1]]:
		if _want(pair[0]):
			await _desk(pair[0], pair[1], pair[2])
	quit(0)


## Lage für die Bilder: Verbrauch mit Verlauf, zwei Kolonnen unterwegs, Feindziele gesehen, beschädigtes Tanklager,
## zwei Maschinen (eine beschädigt), Forschung in Arbeit.
func _prepare() -> void:
	var rs := S.rs as RoleService
	var eco := S.eco as Economy
	var clock := S.clock as SimClock
	var ne := eco.nation(B)
	var fs := ne.first_of(&"fuel_store")
	var ab := ne.first_of(&"ammo_bunker")
	ne.set_min_stock(fs.id, Goods.AVGAS, NationEconomy.capacity_of(ne.store(fs.id), Goods.AVGAS) * 0.5)
	for id in [&"fuel_store", &"ammo_bunker"]:
		var c := RoleTabs.convoy_cmd(B, ne, id)
		if not c.is_empty():
			rs.submit(0, B, RoleService.Role.SUPPLY, c)
	clock.advance_steps(260)
	var red := eco.nation(Nations.RED)
	for id in [&"refinery", &"ore_mine", &"oil_field", &"ammo_factory"]:
		var st = red.first_of(id)
		if st != null:
			(S.intel as IntelService).observe(B, st.position + Vector3(0, 600, 0), 700.0)
	var ref = red.first_of(&"refinery")
	if ref != null:
		(S.intel as IntelService).observe_ex(B, ref.position + Vector3(0, 900, 0), 900.0, IntelService.Source.RECON_FLIGHT, 1.0, true)
	var rfs = red.first_of(&"fuel_store")
	if rfs != null:
		(S.intel as IntelService).intel(B).report(rfs.id, DamageEvent.TargetKind.STRUCTURE, Nations.RED, &"fuel_store", rfs.position,
			IntelService.Source.RADIO_INTERCEPT, 0.35, SimClock.now_s())
	if S.has("intercept"):
		for i in 6:
			(S.intercept as RadioIntercept).listen(B, Nations.RED)
	var fs2 := ne.first_of(&"flak_store")
	if fs2 != null:
		fs2.state = Structure.State.DAMAGED
	rs.submit(0, B, RoleService.Role.FIELD, RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.NEW_BUILD,
		site_id = &"blue_build_air_2", def_id = &"flak_position"}}))
	if fs2 != null:
		rs.submit(0, B, RoleService.Role.FIELD, RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.REPAIR, target_id = fs2.id}}))
	var ref_b := ne.first_of(&"refinery")
	if ref_b != null:
		ref_b.state = Structure.State.DAMAGED
	clock.advance_steps(120)
	ne.research.choose(&"weapon_127")
	ne.research.add_points_raw(40.0)
	_aircraft("Blau 1", 1.0)
	_aircraft("Blau 2", 0.35)
	clock.advance_steps(2)


func _desk(nm: String, place: StringName, role: int) -> void:
	var rs := S.rs as RoleService
	var eco := S.eco as Economy
	var ne := eco.nation(B)
	if role >= 0:
		rs.request_take(1, B, role)
	var wp := Workplace.new()
	wp.place_id = place
	wp.nation_id = B
	world.add_child(wp)
	await _wait(0.2)
	if place == Workplaces.SUPPLY:
		var fs := ne.first_of(&"fuel_store")
		var ab := ne.first_of(&"ammo_bunker")
		for k in 40:
			Goods.take(ne.store(fs.id), Goods.AVGAS, 240.0 + 80.0 * sin(k * 0.4))
			Goods.take(ne.store(ab.id), Goods.AMMO_792, 160.0)
			wp.history.sample(NationView.new(B), 30.0 * k, true)
	wp.open_for(1, null)
	await _wait(1.2)
	var p := wp.panel as WorkplacePanel
	var pages: int = maxi((p.akte.sheet.get("pages", []) as Array).size(), 1)
	for i in pages:
		await _wait(0.5)
		var sb: Array = p.akte.spot_buttons()
		if not sb.is_empty():
			(sb[0] as Control).grab_focus()
			await _wait(0.2)
		await _shot("%s_%d_%s" % [nm, i + 1, _slug(String((p.akte.sheet.get("pages", ["blatt"]) as Array)[i]) if pages > 1 else "blatt")])
		if place == Workplaces.WORKSHOP and p.akte.page == 1 and p.has_method("compare_with"):
			# Forschungsordner: jeder Ordner einmal, dazu Vergleich zweier Karten
			var rc = load("res://ui/workplaces/research_catalog.gd")
			for f in (rc.FOLDERS if rc != null else []):
				if p.activate_spot("ordner:%s" % f[0]):
					await _wait(0.4)
					for b in p.akte.spot_buttons():
						if (b as AkteSpot).id.begins_with("entwurf:"):
							b.grab_focus()
							break
					await _wait(0.3)
					await _shot("%s_%d_ordner_%s" % [nm, i + 1, String(f[0])])
			p.activate_spot("ordner:bewaffnung")
			await _wait(0.3)
			p.compare_with("weapon_20")
			var sp := p.akte.spot_by_id("entwurf:weapon_127")
			if sp != null:
				sp.grab_focus()
			await _wait(0.5)
			await _shot("%s_%d_vergleich" % [nm, i + 1])
		if place == Workplaces.FIELD and p.akte.page == 0 and p.has_method("map_input"):
			p.activate_spot("baukarte:flak_position")
			await _wait(0.4)
			await _shot("%s_%d_baukarte" % [nm, i + 1])
			p.akte.carry = {}
			p.map_input("zoom", 1)
			p.map_input("zoom", 1)
			p.map_input("pan", Vector2(-150, 40))
			await _wait(0.4)
			await _shot("%s_%d_zoom" % [nm, i + 1])
			for k in ["industrie", "holz", "werk"]:
				if p.activate_spot("karte:%s" % k):
					await _wait(0.5)
					await _shot("%s_%d_%s" % [nm, i + 1, k])
			p.activate_spot("karte:platz")
			await _wait(0.3)
		if place == Workplaces.SUPPLY and p.akte.page == 2 and p.akte.spot_by_id("vorlage:bedarf") != null:
			p.activate_spot("vorlage:bedarf")
			await _wait(0.3)
			var fs := ne.first_of(&"fuel_store")
			p.activate_spot("ziel:%d" % fs.id)
			await _wait(0.5)
			await _shot("%s_%d_anlegen_ziel" % [nm, i + 1])
		await _key(KEY_PAGEDOWN)
	wp.close()
	wp.queue_free()
	if role >= 0:
		rs.release(1, B, role)
	await _wait(0.2)


static func _slug(s: String) -> String:
	return s.to_lower().replace(" ", "_").replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")
