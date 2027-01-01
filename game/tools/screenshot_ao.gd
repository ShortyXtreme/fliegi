extends "res://tools/screenshot_g9.gd"
## Grafik „Ambient Occlusion“: Flugzeug am Boden, Halle mit Requisiten, Anbau, Lkw/Schlepper.
## MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##   --resolution 1280x720 --script res://tools/screenshot_ao.gd -- <ausgabeordner> <präfix> [ansichten] [stufe 0..2]
## Waldrand/Baumfuß: tools/screenshot_g8.gd (waldrand, boden_gras). OpenGL: ohne SSAO/SSIL.

const VIEWS := ["flugzeug", "fahrwerk", "halle", "halle_requisiten", "anbau", "lkw"]


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		prefix = a[1]
	var views: Array = Array(a[2].split(",")) if a.size() > 2 and a[2] != "" else VIEWS
	GroundTextures.set_level(int(a[3]) if a.size() > 3 else 2)
	seed(7)
	_stage()
	for v in views:
		var holder := Node3D.new()
		scene = holder
		root.add_child(holder)
		sun.rotation_degrees = Vector3(-40, -138, 0)
		await call("_view_" + v)
		await _shot(v)
		holder.queue_free()
		await process_frame
	quit(0)


func _view_flugzeug() -> void:
	await _parked()
	# flaches, weiches Licht: Schattenseite
	sun.rotation_degrees = Vector3(-52, 40, 0)
	_look(Vector3(-6.2, 2.0, -5.4), Vector3(0, 1.2, 0.3), 48.0)


func _view_fahrwerk() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	_look(Vector3(-3.8, 0.55, -3.6), Vector3(-1.2, 1.0, 0.0), 52.0)


func _hall_dressed(kind: int) -> Node3D:
	var h := _hangar()
	HangarDressing.dress(h, kind, 5)
	sun.rotation_degrees = Vector3(-38, 150, 0)
	return h


func _view_halle() -> void:
	_hall_dressed(1)
	_look(Vector3(-2.0, 3.4, -11.5), Vector3(-9.5, 0.8, 8.0), 66.0)


func _view_halle_requisiten() -> void:
	_hall_dressed(2)
	_look(Vector3(-4.6, 2.1, 3.4), Vector3(-10.5, 0.3, 10.5), 62.0)


func _view_anbau() -> void:
	var h := _hangar()
	var g := Gefechtsstand.new()
	g.interactive = false
	h.add_child(g)
	await process_frame
	var z := Workplaces.AREA_Z
	_look(g.to_global(Vector3(-7.6, 1.9, z.x + 0.8)), g.to_global(Vector3(2.0, 0.7, z.y - 1.5)), 74.0)


func _view_lkw() -> void:
	_ground()
	_vehicle("fuel_truck", Vector3.ZERO, deg_to_rad(112.0))
	var t := TowTug.new()
	scene.add_child(t)
	t.set_physics_process(false)
	t.position = Vector3(0.6, 0, -4.4)
	t.rotation.y = 0.9
	for i in 3:
		var d := AirfieldOps.load_model("fuel_drum")
		scene.add_child(d)
		d.position = Vector3(-3.4 + i * 0.62, 0, -2.6 - i * 0.2)
		_weather(d, "kleinteil")
	sun.rotation_degrees = Vector3(-48, 40, 0)
	_look(Vector3(-6.0, 2.2, -6.6), Vector3(-0.2, 0.8, -1.2), 50.0)
