extends SceneTree
## Planungstisch 3D: Bilder des Kartentischs (leichte Szene: Dienste + Tisch + Raum, keine Landschaft).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1920x1080 --script res://tools/screenshot_tisch.gd -- <out_dir> [tisch|vorher]
## Bilder: <out>/tisch_<name>.png. „vorher“ = alte 2D-Strategiekarte (Rückfall „Einfach“).

var out_dir := "user://"
var what := "tisch"
var B := Nations.BLUE


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		what = a[1]
	if a.size() > 2:
		prefix = a[2]     # z. B. „fix_vorher_“ / „fix_nachher_“
	_run.call_deferred()


var prefix := "tisch_"


func _shot(name: String, frames := 4) -> void:
	for i in frames:
		await process_frame
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("%s%s.png" % [prefix, name])
	img.save_png(p)
	print("gespeichert: ", p)


## Echtzeit warten (Software-Rendering ist langsam; Animationen laufen nach Zeit) und zwei Bilder.
func _wait(s: float) -> void:
	await create_timer(s).timeout
	await process_frame
	await process_frame


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	root.add_child(n)
	return n


func _run() -> void:
	InputBindings.setup()
	var td := _services()
	if what == "vorher":
		await _vorher()
	elif what == "fix":
		await _fix(td)
	else:
		await _tisch(td)
	quit(0)


## Dienste wie am Tisch (ohne 3D-Welt): Blau hat Raffinerie und Erzmine Ost erkundet (eine Meldung veraltet),
## ein Feindverband ist geplottet, Schwerpunkt 1 liegt auf der Raffinerie.
func _services() -> TerrainData:
	var clock := _node(SimClock.new(), "SimClock") as SimClock
	_node(GroundTargetRegistry.new(), "GroundTargets")
	var eco := _node(Economy.new(), "Economy") as Economy
	var rs := _node(RoleService.new(), "Roles") as RoleService
	_node(RequestBus.new(), "Requests")
	_node(RadioReports.new(), "Radio")
	var svc := _node(IntelService.new(), "Intel") as IntelService
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	eco.setup(td, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	RoleDesk.create(root, clock, rs)
	MapRelief.prepare(td, false)
	eco.nation(B).aircraft.ready = 2
	eco.nation(B).aircraft.claim(11, 1)
	clock.advance_steps(4)
	var red := eco.nation(Nations.RED)
	var ref = red.first_of(&"refinery")
	for id in [&"refinery", &"ore_mine", &"oil_field"]:
		var st = red.first_of(id)
		if st != null:
			svc.observe(B, st.position + Vector3(0, 600, 0), 700.0)
	var intel := svc.intel(B)
	var ids := intel.known_ids(Nations.NONE, -1)
	if ids.size() > 1:
		intel.record(ids[ids.size() - 1]).seen_s = SimClock.now_s() - 1100.0     # alte Meldung
	# eine eigene Anlage beschädigt
	var own := eco.nation(B)
	if own.structures.size() > 3:
		own.structures[3].state = Structure.State.DAMAGED
	# Feindverband im Anflug (Plot) und Schwerpunkt 1 auf der Raffinerie
	var af := KneeMap.airfield_of(td, B)
	if ref != null and not af.is_empty():
		var p := Plot.new()
		p.position = (ref.position + (af.center as Vector3)) * 0.5
		p.heading_deg = rad_to_deg(atan2((af.center as Vector3).x - ref.position.x, -((af.center as Vector3).z - ref.position.z)))
		p.count_min = 6
		p.count_max = 9
		p.alt_band = Plot.AltBand.MID
		p.seen_s = SimClock.now_s() - 20.0
		p.owner_nation = Nations.RED
		intel.add_plot(p)
		RoleDesk.current.desk(B).focus[0] = {target_id = ref.id, pos = ref.position, set_s = 0.0, met = false}
	return td


## Halle: Boden, Rückwand, Umgebungslicht (die Lampe macht den Rest).
func _room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.045, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.50, 0.44)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var floor_m := StandardMaterial3D.new()
	floor_m.albedo_color = Color(0.25, 0.23, 0.2)
	floor_m.roughness = 0.95
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	fl.mesh = pm
	fl.material_override = floor_m
	root.add_child(fl)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.25
	sun.light_color = Color(0.75, 0.82, 1.0)
	sun.rotation = Vector3(-0.9, 0.6, 0)
	root.add_child(sun)


func _tisch(_td: TerrainData) -> void:
	_room()
	var t := PlanningTable.new()
	t.nation_id = B
	t.mode_3d = 1
	t.with_model = true
	root.add_child(t)
	t.position = Vector3(0, 1.0, 0)
	# Spielerkamera in der Halle (Start des Schwenks)
	var pc := Camera3D.new()
	root.add_child(pc)
	pc.position = Vector3(0.6, 1.7, 2.6)
	pc.look_at(Vector3(0, 0.9, 0))
	pc.make_current()
	await _wait(0.5)      # Papierkarte zeichnen und kopieren
	await _shot("0_halle_vor_dem_oeffnen", 1)
	t.open_for(1, null)
	await _shot("1_schwenk", 1)
	await _wait(1.5)
	var tv := t.map as TableView
	tv.set_tab(RoleService.Role.COMMAND)
	await _shot("2_uebersicht")
	# Einsatzleiter übernehmen, Feindziel wählen (Kamera senkt sich), Info-Kärtchen
	tv.toggle_take()
	var keys := tv.figure_cycle()
	var enemy := ""
	for k in keys:
		if String(k).begins_with("e"):
			enemy = k
			break
	if enemy != "":
		tv.select_figure(enemy)
	tv.zoom_by(0.45)
	await _wait(1.2)
	await _shot("3_feindziel_gewaehlt")
	# Feindverband (Plot) mit Zahl-Täfelchen von nah
	var raid := ""
	for k in keys:
		if String(k).begins_with("p"):
			raid = k
	if raid != "":
		tv.select_figure(raid)
		tv.dist = PlanningTable3D.DIST_MIN * 1.15
	await _wait(1.2)
	await _shot("4_feindverband_nah")
	# Werkstatt: Vordrucke, Controller-Fokus, Stempel
	KeyGlyphs.pad = true
	tv.set_tab(RoleService.Role.WORKSHOP)
	tv.toggle_take()
	tv.dist = PlanningTable3D.DIST_MAX * 0.7
	tv.select_figure("a")
	for i in 3:
		tv.handle_pad(_pad(JOY_BUTTON_DPAD_DOWN))
	await _wait(0.8)
	tv.handle_pad(_pad(JOY_BUTTON_A))
	await _shot("5_werkstatt_stempel", 1)
	# Tier II: Plexiglas, Rechen, Telefon
	KeyGlyphs.pad = false
	TableEpoch.override_tier = 2
	t.close()
	pc.make_current()
	t.open_for(1, null)
	await _wait(1.8)
	(t.map as TableView).set_tab(RoleService.Role.FIELD)
	await _shot("6_tier2_plotting_board")
	TableEpoch.override_tier = 0


## Kurzer Lauf für die Korrekturen (Papier scharf, Licht, Warennamen): Übersicht, stärkster Zoom, Nachschub-Reiter.
func _fix(_td: TerrainData) -> void:
	_room()
	var t := PlanningTable.new()
	t.nation_id = B
	t.mode_3d = 1
	t.with_model = true
	root.add_child(t)
	t.position = Vector3(0, 1.0, 0)
	var pc := Camera3D.new()
	root.add_child(pc)
	pc.position = Vector3(0.6, 1.7, 2.6)
	pc.look_at(Vector3(0, 0.9, 0))
	pc.make_current()
	await _wait(1.0)
	t.open_for(1, null)
	await _wait(2.0)
	var tv := t.map as TableView
	tv.set_tab(RoleService.Role.COMMAND)
	await _shot("a_uebersicht")
	# stärkster Zoom auf den eigenen Platz (Schrift, Gitter, Straßen müssen scharf sein)
	var keys := tv.figure_cycle()
	for k in keys:
		if String(k).begins_with("a"):
			tv.select_figure(k)
			break
	tv.dist = PlanningTable3D.DIST_MIN
	await _wait(1.5)
	await _shot("b_zoom_nah")
	tv.set_tab(RoleService.Role.SUPPLY)
	tv.toggle_take()
	tv.dist = PlanningTable3D.DIST_MAX * 0.7
	await _wait(1.0)
	await _shot("c_nachschub_lager")


func _vorher() -> void:
	var t := PlanningTable.new()
	t.nation_id = B
	t.mode_3d = 0
	root.add_child(t)
	t.open_for(1, null)
	await _wait(0.1)
	await _shot("vorher_2d_karte")
	t.map.set_tab(RoleService.Role.WORKSHOP)
	t.map.toggle_take()
	await _shot("vorher_2d_werkstatt")


func _pad(b: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = true
	return e
