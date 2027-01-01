extends SceneTree
## M4.13 Boden-KI: Zeitraffer-Standbilder der Vorfeld-Lage (wie tests/diag/ki_boden_diag.gd) für docs/screens_ki_boden/.
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_ki_boden.gd -- <out_dir>
## Hauptszene (Partie): Spieler-Maschine wird aus der Halle geschleppt, zwei leere KI-Maschinen werden abgefertigt,
## eine zweite Maschine wartet in der Halle. Zwischen den Bildern läuft nur die Physik (Zeichnen aus); für jedes Bild
## schräg von oben auf das Geschehen, die geplanten Wege der Wagen und des Schleppers als farbige Linien
## (rot Tankwagen, grün Munitionswagen, gelb Schlepper; rückwärts orange).

var out_dir := "user://"
var g: Game
var cam: Camera3D
var lines: MeshInstance3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _aircraft(lay: AirfieldLayout, spot: int, nm: String) -> Aircraft:
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"))
	a.nation_id = Nations.BLUE
	a.name = nm
	a.set_meta("display_name", nm)
	g.add_child(a)
	var xf := lay.parking_transform(spot)
	a.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
	g.spawn_manager.register(a, null, func(): pass)
	return a


func _path_lines() -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var any := false
	var ops: AirfieldOps = g.blue_ops
	for br: GroundCrewBrain in ops.brains:
		var d: VehicleDriver = br._vdrv
		if d == null or d.finished:
			continue
		var col := Color(0.9, 0.1, 0.1) if d.v == ops.truck else Color(0.1, 0.75, 0.2)
		for k in range(maxi(d.i, 0), d.pp.size() - 1):
			im.surface_set_color(Color(1.0, 0.55, 0.0) if d.pr[k + 1] == 1 else col)
			im.surface_add_vertex(d.pp[k] + Vector3.UP * 0.25)
			im.surface_add_vertex(d.pp[k + 1] + Vector3.UP * 0.25)
			any = true
	var t := ops.hangars.tug if ops.hangars != null else null
	if t != null and t._pp.size() > 1:
		for k in range(t._seg_index(t._s), t._pp.size() - 1):
			im.surface_set_color(Color(1.0, 0.55, 0.0) if t._pr[k + 1] == 1 else Color(0.95, 0.85, 0.1))
			im.surface_add_vertex(t._pp[k] + Vector3.UP * 0.3)
			im.surface_add_vertex(t._pp[k + 1] + Vector3.UP * 0.3)
			any = true
	if not any:
		im.surface_set_color(Color.WHITE)
		im.surface_add_vertex(Vector3.ZERO)
		im.surface_add_vertex(Vector3.ZERO)
	im.surface_end()
	if lines == null:
		lines = MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.no_depth_test = true
		lines.material_override = m
		root.add_child(lines)
	lines.mesh = im


func _shot(nm: String, at: Vector3, from: Vector3) -> void:
	_path_lines()
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 55.0
		cam.far = 3000.0
		root.add_child(cam)
	cam.global_position = from
	cam.look_at(at)
	cam.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await process_frame
	var p := out_dir.path_join("ki_boden_%s.png" % nm)
	root.get_texture().get_image().save_png(p)
	print("gespeichert: ", p)
	RenderingServer.render_loop_enabled = false


func _run() -> void:
	Game.scenario_kind = Game.SCENARIO_MATCH
	MatchSetup.zeitraffer = false
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(90)
	var ops: AirfieldOps = g.blue_ops
	var lay := ops.layout
	var hs: HangarService = ops.hangars
	var pl: Aircraft = g.player_aircraft
	_aircraft(lay, 1, "Blau 11")
	_aircraft(lay, 3, "Blau 13")
	GroundCrewBrain.player_probe = func(): return [lay.to_scene(lay.parking_positions[2])]
	if g.hud != null:
		g.hud.visible = false
	await _frames(5)
	if hs.enabled and HangarService.in_hall(pl):
		hs.request_tow(pl, false)
	RenderingServer.render_loop_enabled = false
	var stops := [[12.0, "1_losfahren"], [34.0, "2_schlepper_und_tankwagen"], [62.0, "3_verkehr_vorfeld"],
		[120.0, "4_zweiter_schlepp"], [205.0, "5_zurueck_in_die_buchten"]]
	var t := 0.0
	var ordered := false
	for st in stops:
		while t < st[0]:
			await physics_frame
			t += 1.0 / 60.0
			if not ordered and not HangarService.is_pending(pl) and not HangarService.in_hall(pl):
				ordered = true
				ops.dispatch.command(GroundCrewBrain.Command.FULL_SERVICE, pl)
		# Bildmitte: Schwerpunkt von Tankwagen, Munitionswagen und Schlepper
		var c := (ops.truck.global_position + ops.cart.global_position + (hs.tug.global_position if hs.tug != null else ops.truck.global_position)) / 3.0
		var side := lay.to_scene(lay.parking_positions[2]) - lay.to_scene(Vector3(-100, 0, lay.parking_positions[2].z))
		side.y = 0.0
		await _shot(st[1], c, c + Vector3(side.normalized().x * 35.0, 48.0, 28.0))
	GroundCrewBrain.player_probe = Callable()
	g.queue_free()
	await _frames(3)
	quit(0)
