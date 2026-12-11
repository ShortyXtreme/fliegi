extends SceneTree
## Schadensmodell P4/P6: Sichtprüfung Modellschnitt und Bruchkappen.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/screenshot_schaden.gd -- <ausgabeordner>

var out := "res://../docs/screens_schaden"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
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
	cam.look_at_from_position(Vector3(-7, 503.5, 6), Vector3(0, 500, 1), Vector3.UP)
	await _shot("schnitt_heil")
	var d := a.damage
	d.detach_part(d.layout.idx(&"wing_outer_R"))
	d.detach_part(d.layout.idx(&"stab_L"))
	d.detach_part(d.layout.idx(&"rudder"))
	a.breakup._physics_process(0.0)
	for c in root.get_children():
		if c is Debris:
			c.freeze = true
			c.global_position += Vector3(3, 0, 0) if c.part == "wing_outer_R" else Vector3(-2, 0.5, 1.5)
	cam.look_at_from_position(Vector3(6, 504, 7), Vector3(1.5, 500, 1), Vector3.UP)
	await _shot("schnitt_teile_ab")
	quit(0)
