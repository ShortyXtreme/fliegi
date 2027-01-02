extends "res://tools/screenshot_rough.gd"
## Grafik „Clear Coat + Oberflächen“: Glanzlicht-Nahbilder (Flugzeug, Haube, Insignie, Spinner, Lkw,
## Ölfleck, Fenster). Pfütze am Bach: tools/screenshot_g8.gd (Ansicht „frei“, siehe docs/grafik_clearcoat.md).
## MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##   --resolution 1280x720 --script res://tools/screenshot_coat.gd -- <ausgabeordner> <präfix> [ansichten] [stufe 0..2]

const POS := Vector3(0, 300, 0)


## Flugzeug in der Luft, waagerecht: Modellpunkt (x, y, z; Nase +z) liegt bei POS + (-x, y, -z).
func _at(x: float, y: float, z: float) -> Vector3:
	return POS + Vector3(-x, y, -z)


## Rumpfoberseite vor der Haube im Glanzlicht
func _view_glanz() -> void:
	await _aircraft(POS, true)
	var from := _at(2.3, 2.3, 2.2)
	var to := _at(0.15, 0.6, 0.4)
	_glint(from, to, Vector3(-0.35, 0.93, 0.0).normalized())
	_look(from, to, 44.0)


func _view_haube() -> void:
	await _aircraft(POS, true)
	var from := _at(1.45, 1.45, 0.25)
	var to := _at(0.1, 0.72, -1.15)
	_glint(from, to, Vector3(-0.75, 0.66, 0.0).normalized())
	_look(from, to, 46.0)


## Kennzeichen auf der linken Fläche
func _view_insignie() -> void:
	await _aircraft(POS, true)
	var from := _at(4.9, 1.35, 1.0)
	var to := _at(3.4, 0.1, -0.15)
	_glint(from, to, Vector3(0, 1, 0))
	_look(from, to, 48.0)


func _view_spinner() -> void:
	await _aircraft(POS, true)
	var from := _at(1.5, 0.75, 4.7)
	var to := _at(0.0, 0.1, 2.9)
	_glint(from, _at(0.15, 0.2, 3.1), Vector3(-0.6, 0.5, -0.6).normalized())
	_look(from, to, 46.0)


## Fensterfront eines Wirtschaftsgebäudes
func _view_fenster() -> void:
	_ground()
	var s := Structure.new()
	s.id = 101
	s.def = Economy.load_def(&"ammo_factory")
	scene.add_child(StructureVisual.create(s))
	var fp: Vector3 = s.def.footprint
	var from := Vector3(fp.x * 0.22, 2.6, -fp.z * 0.5 - 5.0)
	var to := Vector3(fp.x * 0.1, 2.0, -fp.z * 0.5)
	sun.rotation_degrees = Vector3(-30, -160, 0)
	_look(from, to, 52.0)
