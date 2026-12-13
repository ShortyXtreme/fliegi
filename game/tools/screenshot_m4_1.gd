extends SceneTree
## M4.1 (Feedback M4.0 H1): Wagen-Stellplätze mit Splitterschutzwällen und die übrigen M4-Bauten am
## Platz Blau (Partie gegen Rot). Bilder: <out>/m4_1_<name>.png
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_m4_1.gd -- <out_dir>

var out_dir := "user://"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("m4_1_%s.png" % name)
	img.save_png(p)
	print("gespeichert: ", p)


func _run() -> void:
	Game.scenario_kind = Game.SCENARIO_MATCH
	var g: Game = load("res://world/main.tscn").instantiate()
	root.add_child(g)
	for i in 25:
		await process_frame
	var cl: CanvasLayer = null
	for c in g.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var lay: AirfieldLayout = g.world.airfield_layout(0)
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 8000.0
	root.add_child(cam)
	cam.make_current()
	var s0 := lay.to_scene(lay.vehicle_spawns[0])
	var s1 := lay.to_scene(lay.vehicle_spawns[1])
	var mid := (s0 + s1) * 0.5
	var views := [
		["stellplaetze", mid + Vector3(38, 22, 30), mid],
		["wall_nah", s0 + Vector3(16, 3.0, 9), s0 + Vector3(-2, 0.5, 0)],
		["wall_boden", s1 + Vector3(9, 1.7, -14), s1 + Vector3(-3, 1.0, 0)],
		["platz_ueberblick", lay.to_scene(lay.parking_positions[3]) + Vector3(70, 45, 40), mid + Vector3(-20, 0, -10)],
	]
	for v in views.slice(0, int(OS.get_environment("VIEWS")) if OS.has_environment("VIEWS") else views.size()):
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		for i in 6:
			await process_frame
		await _shot(v[0])
	# übrige M4-Bauten am Platz (Flak-Lager, Bauhof, Flak-Stellung, Institut)
	var eco := Economy.current
	if eco != null and not OS.has_environment("VIEWS"):
		for sid in [&"blue_flak_store", &"blue_timber_yard", &"blue_flak_air_1", &"blue_institute"]:
			var s := eco.structure_at(sid)
			if s == null:
				continue
			var p := Vector3(s.position.x, WorldGround.height_at(s.position.x, s.position.z), s.position.z)
			var r := maxf(s.def.footprint.x, s.def.footprint.z)
			cam.global_position = p + Vector3(r * 1.1, r * 0.6 + 4.0, r * 0.9)
			cam.look_at(p + Vector3(0, 1.0, 0), Vector3.UP)
			for i in 5:
				await process_frame
			await _shot(String(sid))
	quit(0)
