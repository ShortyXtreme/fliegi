extends SceneTree
## Schadensmodell P5: Sichtprüfung Löcher (vorher/nachher): 7,92-mm-Garbe von 6 Uhr, zwei 20-mm-
## Minen in den rechten Flügel, Treffer ins Stoff-Höhenruder (Fetzen).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/screenshot_schaden_loecher.gd -- <ausgabeordner>

var out := "res://../docs/screens_schaden"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 8:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("Screenshot ", name)


func _run() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.65, 0.78)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), true)
	root.add_child(a)
	a.place(Transform3D(Basis(), Vector3(0, 500, 0)), 0.0, 0.0, false)
	a.freeze = true
	a.set_physics_process(false)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(-4.6, 503.4, 2.6), Vector3(-2.4, 500, 0.2), Vector3.UP)
	await _shot("loecher_vorher")
	var dm := a.damage
	var hb := dm.hitboxes
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mg: AmmoDef = load("res://weapons/data/ammo/792_pmk.tres")
	var mine: AmmoDef = load("res://weapons/data/ammo/20_he.tres")
	var shots := [[mg, 30, Vector3(-2.6, 0.0, 0.1), 0.6, Vector3(0, 0.8, 0.6)],
		[mine, 2, Vector3(-1.0, 0.15, 5.9), 0.15, Vector3(0, 0.9, 0.3)],
		[mg, 8, Vector3(-0.9, 0.2, 5.8), 0.3, Vector3(0, 0.5, 1)]]
	var n := 0
	for s in shots:
		var k := 0
		var tries := 0
		while k < int(s[1]) and tries < 400:
			tries += 1
			var from: Vector3 = (s[4] as Vector3).normalized()
			var off: Vector3 = s[2] + Vector3(rng.randfn(0, s[3]), rng.randfn(0, s[3] * 0.3), rng.randfn(0, s[3] * 0.5))
			var h := hb.intersect_segment(off + from * 20.0, off - from * 20.0)
			if h.is_empty():
				continue
			n += 1
			dm.apply_projectile(h, s[0], null, 1000 + n, 650.0)
			dm.extinguish()
			for p in dm.layout.parts.size():
				dm.part_spar[p] = maxf(dm.part_spar[p], dm.layout.parts[p].spar_hp * 0.5)
			k += 1
	print("Treffer ", n, " Löcher ", a.visual.holes.total, " Fetzen ", a.visual.holes.flaps)
	await _shot("loecher_nachher")
	cam.look_at_from_position(Vector3(-1.5, 503.0, 7.5), Vector3(-1.2, 500.2, 5.6), Vector3.UP)
	await _shot("loecher_leitwerk")
	quit(0)
