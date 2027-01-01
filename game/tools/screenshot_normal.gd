extends "res://tools/screenshot_g9.gd"
## Grafik „Normal Mapping“: Nahbilder der Oberflächen (Flugzeug mit Streiflicht, Halle, Schlepper, Lkw, Dorfhaus).
## MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##   --resolution 1280x720 --script res://tools/screenshot_normal.gd -- <ausgabeordner> <präfix> [ansichten] [stufe 0..2]
## Boden nah: tools/screenshot_noise.gd (Ansicht acker_nah).

const VIEWS := ["nah", "streif", "loecher", "hallein", "schlepper", "lkw", "tankwagen", "dorf"]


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


func _view_nah() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-34, -125, 0)
	_look(Vector3(-2.9, 2.7, -1.9), Vector3(-0.6, 1.75, 0.5), 44.0)


## Flügeloberseite im flachen Licht
func _view_streif() -> void:
	var ac: Aircraft = await _aircraft(Vector3(0, 300, 0), true)
	sun.rotation_degrees = Vector3(-11, -100, 0)
	_look(ac.position + Vector3(-3.6, 1.35, 1.7), ac.position + Vector3(-1.8, -0.1, 0.1), 46.0)


func _view_hallein() -> void:
	var h := _hangar()
	HangarDressing.dress(h, 0, 5)
	_look(Vector3(-5.0, 2.2, -5.0), Vector3(4.0, 1.0, 6.0), 68.0)


func _view_schlepper() -> void:
	_ground()
	var t := TowTug.new()
	scene.add_child(t)
	t.set_physics_process(false)
	sun.rotation_degrees = Vector3(-26, -60, 0)
	_look(Vector3(2.7, 1.8, 2.3), Vector3(0, 0.75, 0.1), 46.0)


func _view_lkw() -> void:
	_ground()
	_vehicle("ammo_cart", Vector3.ZERO, deg_to_rad(-70.0))
	sun.rotation_degrees = Vector3(-24, -115, 0)
	_look(Vector3(-4.2, 1.7, -2.6), Vector3(-0.3, 1.0, 0.2), 46.0)


func _view_tankwagen() -> void:
	_ground()
	_vehicle("fuel_truck", Vector3.ZERO, deg_to_rad(110.0))
	sun.rotation_degrees = Vector3(-24, -115, 0)
	_look(Vector3(-4.4, 2.4, -3.0), Vector3(0.2, 1.1, 0.2), 48.0)


func _view_dorf() -> void:
	_ground()
	var x := 0.0
	# zwei Wohn-/Lagerhäuser: Id 100 (graues Blechdach), Id 102 (rotes Dach)
	for e in [[100, "ammo_factory"], [102, "depot"]]:
		var s := Structure.new()
		s.id = e[0]
		s.def = Economy.load_def(StringName(e[1]))
		s.position = Vector3(x, 0, 0)
		scene.add_child(StructureVisual.create(s))
		x += s.def.footprint.x * 0.5 + 12.0
	var fp: Vector3 = Economy.load_def(&"ammo_factory").footprint
	sun.rotation_degrees = Vector3(-28, -148, 0)
	var corner := Vector3(fp.x * 0.5, 0, -fp.z * 0.5)
	_look(corner + Vector3(5.0, 4.0, -9.0), corner + Vector3(-3.0, 2.8, 1.0), 55.0)
