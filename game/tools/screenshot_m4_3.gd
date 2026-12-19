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
