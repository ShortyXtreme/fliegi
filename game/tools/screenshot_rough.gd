extends "res://tools/screenshot_normal.gd"
## Grafik „Roughness“: Bilder mit Sonnenspiegelung (Flugzeug, Halle, Vorfeld, Lkw, Tankwagen, Schlepper).
## MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##   --resolution 1280x720 --script res://tools/screenshot_rough.gd -- <ausgabeordner> <präfix> [ansichten] [stufe 0..2]
## Ufer/Bach: tools/screenshot_g8.gd (Ansichten fluss, bach_bruecke).

const OWN := ["gegenlicht", "reflex", "halleoel", "vorfeld", "lkw", "tankwagen", "schlepper"]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 3 or a[2] == "":
		push_error("Ansichten angeben: " + ",".join(OWN))
	super()


## Sonne so, dass sie sich in einer Fläche mit Normale n bei „to“ genau zur Kamera spiegelt.
func _glint(from: Vector3, to: Vector3, n := Vector3.UP) -> void:
	var v := (from - to).normalized()
	var l := (2.0 * n.dot(v) * n - v).normalized()
	sun.basis = Basis.looking_at(-l)


## Flügel und Rumpf im Gegenlicht (Sonnenreflex auf der linken Fläche)
func _view_gegenlicht() -> void:
	var ac: Aircraft = await _aircraft(Vector3(0, 300, 0), true)
	var from := ac.position + Vector3(-5.2, 2.4, 3.6)
	var to := ac.position + Vector3(-1.4, 0.0, 0.0)
	_glint(from, to)
	_look(from, to, 46.0)


## Rumpfseite hinter den Abgasstutzen, Sonne streifend
func _view_reflex() -> void:
	await _parked()
	var from := Vector3(-3.6, 2.9, 0.9)
	var to := Vector3(-0.45, 1.85, -0.4)
	_glint(from, to, Vector3(-0.85, 0.5, 0.0).normalized())
	_look(from, to, 46.0)


func _view_halleoel() -> void:
	var h := _hangar()
	HangarDressing.dress(h, 0, 5)
	# Blick über den Stellplatz zum offenen Tor (-z), Sonne spiegelt sich im Boden
	var from := Vector3(-4.6, 2.3, -0.5)
	var to := Vector3(-5.8, 0.0, -7.2)
	_glint(from, to)
	sun.rotation_degrees.x = minf(sun.rotation_degrees.x, -12.0)
	_look(from, to, 62.0)


## Betonvorfeld vor dem Tor
func _view_vorfeld() -> void:
	var h := _hangar()
	HangarDressing.dress(h, 0, 5)
	var fz := AirfieldOps.HANGAR_FRONT_Z
	# quer über das Vorfeld, damit die Halle keinen Schatten auf die Spiegelung wirft
	var from := Vector3(-14.5, 3.4, fz - 8.5)
	var to := Vector3(-5.0, 0.0, fz - 6.5)
	_glint(from, to)
	_look(from, to, 56.0)


func _view_lkw() -> void:
	_ground()
	_vehicle("ammo_cart", Vector3.ZERO, deg_to_rad(-70.0))
	var from := Vector3(-4.2, 2.1, -2.6)
	var to := Vector3(-0.3, 1.0, 0.2)
	_glint(from, to, Vector3(-0.6, 0.8, -0.2).normalized())
	_look(from, to, 46.0)


func _view_tankwagen() -> void:
	_ground()
	_vehicle("fuel_truck", Vector3.ZERO, deg_to_rad(110.0))
	var from := Vector3(-4.4, 2.8, -3.0)
	var to := Vector3(0.2, 1.4, 0.2)
	_glint(from, to, Vector3(-0.5, 0.85, -0.2).normalized())
	_look(from, to, 48.0)
