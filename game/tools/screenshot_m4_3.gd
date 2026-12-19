extends SceneTree
## M4.3 Paket 1: Planungstisch (alle Reiter) – leichte Szene ohne 3D-Welt (nur Dienste + UI), damit
## auch Software-Rendering schnell genug ist. Bilder: <out>/m4_3_<name>.png
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_m4_3.gd -- <out_dir> tisch

var out_dir := "user://"
var what := "tisch"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		what = a[1]
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("m4_3_%s.png" % name)
	img.save_png(p)
	print("gespeichert: ", p)


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	root.add_child(n)
	return n


func _run() -> void:
	match what:
		"tisch":
			await _tisch()
		"karte":
			await _karte()
		"funk":
			await _funk()
	quit(0)


func _tisch() -> void:
	var B := Nations.BLUE
	var clock := _node(SimClock.new(), "SimClock") as SimClock
	_node(GroundTargetRegistry.new(), "GroundTargets")
	var eco := _node(Economy.new(), "Economy") as Economy
	var rs := _node(RoleService.new(), "Roles") as RoleService
	_node(RequestBus.new(), "Requests")
	_node(RadioReports.new(), "Radio")
	var svc := _node(IntelService.new(), "Intel") as IntelService
	eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	RoleDesk.create(root, clock, rs)
	eco.nation(B).aircraft.ready = 2
	eco.nation(B).aircraft.claim(11, 1)
	var t := PlanningTable.new()
	t.nation_id = B
	t.show_map = true
	root.add_child(t)
	t.open_for(1, null)
	for i in 6:
		await process_frame
	var map: StrategyMap = t.map
	print("Kartengröße: ", map.size, " Panel: ", map.tab_panel.get_global_rect())
	await _shot("tisch_ansicht")
	for tb in StrategyMap.TABS:
		map.set_tab(tb)
		map.toggle_take()
		for i in 3:
			await process_frame
		await _shot("tisch_%d" % tb)
	# Controller: Kreuz ↓ ×4 markiert „Maschine 11: Jabo leicht“ (Pad-Tastenleiste)
	KeyGlyphs.pad = true
	map.set_tab(RoleService.Role.WORKSHOP)
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_DPAD_DOWN
	jb.pressed = true
	for i in 3:
		map.handle_pad(jb)
	await _shot("tisch_pad_werkstatt")
	print("Fokus: ", map.get_viewport().gui_get_focus_owner())


## Dienste wie am Tisch (ohne 3D-Welt); Rückgabe: Gelände mit fertigem Relief
func _services() -> TerrainData:
	var B := Nations.BLUE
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
	# Blau hat zwei Feindziele erkundet (Raffinerie Ost, Erzmine Ost)
	var red := eco.nation(Nations.RED)
	for id in [&"refinery", &"ore_mine"]:
		var st = red.first_of(id)
		if st != null:
			svc.observe(B, st.position + Vector3(0, 600, 0), 700.0)
	return td


func _backdrop() -> CanvasLayer:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.42, 0.55, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var ground := ColorRect.new()
	ground.color = Color(0.28, 0.40, 0.22)
	ground.position = Vector2(0, 430)
	ground.size = Vector2(1280, 290)
	layer.add_child(ground)
	return layer


func _karte() -> void:
	var td := _services()
	var layer := _backdrop()
	var k := KneeMap.new()
	k.terrain = td
	k.view = NationView.new(Nations.BLUE)
	k.nation_id = Nations.BLUE
	layer.add_child(k)
	k.position = Vector2(1280 - 440 - 24, 150)
	k.visible = true
	print("Ausschnitt: ", k.view_rect(), " Zeichen: ", k.entries().map(func(e): return "%s %s" % [e.kind, e.name]).slice(0, 8))
	for i in 3:
		await process_frame
	await _shot("kniekarte")
	# Arcade mit Lobby-Option: eigene Position (Flugzeug über dem Platz)
	MatchRules.knee_map_position = true
	var a := Node3D.new()
	root.add_child(a)
	a.position = Vector3(-8200, 900, 6400)
	a.rotation.y = deg_to_rad(40)
	k.aircraft = a
	k.queue_redraw()
	await _shot("kniekarte_arcade_position")
	print("eigene Position (Arcade, Option an): ", k.shows_own_position())


func _funk() -> void:
	InputBindings.setup()
	var td := _services()
	var layer := _backdrop()
	var gh := GroundHud.new()
	layer.add_child(gh)
	gh.set_anchors_preset(Control.PRESET_FULL_RECT)
	gh.manage_flight_hud = false
	gh.set_context(InputBindings.Context.FLIGHT)
	gh.channels.append_array(RadioChannel.role_channels())
	for i in 3:
		await process_frame
	# Flug: Tastenleiste mit Funk/Kniekarte, dann Funkgerät Seite 2, dann Kanal 8 mit Antwort
	KeyGlyphs.pad = true
	gh.pad = true
	await _shot("funk_flug_leiste")
	gh.radio_input(_pad_btn(JOY_BUTTON_LEFT_STICK))
	gh.radio.pad = true
	gh.radio_input(_pad_btn(JOY_BUTTON_RIGHT_SHOULDER))
	await _shot("funk_flug_seite2")
	gh.radio_input(_pad_btn(JOY_BUTTON_DPAD_DOWN))
	gh.radio_input(_pad_btn(JOY_BUTTON_DPAD_DOWN))
	gh.radio_input(_pad_btn(JOY_BUTTON_DPAD_DOWN))
	gh.radio_input(_pad_btn(JOY_BUTTON_A))
	gh.radio.channel().answer("Einsatzleiter: Lage ruhig, Feind sammelt im Osten.")
	await _shot("funk_flug_kanal8")


func _pad_btn(b: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = true
	return e
