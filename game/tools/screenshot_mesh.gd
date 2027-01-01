extends "res://tools/screenshot_g9.gd"
## Grafik „High-Poly + LOD“: Vorher/Nachher-Bilder der Modelle (Flugzeug nah, Profil, Cockpit, Fahrwerk,
## Schlepper/Tankwagen, Figur, Halle, Fernstufen).
## MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##   --resolution 1280x720 --script res://tools/screenshot_mesh.gd -- <ausgabeordner> <präfix> [ansichten] [stufe 0..2]
## Umgebung DRAHT=1: Drahtgitter (Debug-Zeichnung; nur Forward+/Mobile – unter OpenGL ohne Wirkung).
## Drahtgitter-Bilder für docs/grafik_mesh.md: aus dem GLB gezeichnet (Seitenansicht), siehe dort §4.

const VIEWS := ["flugzeug", "profil", "cockpit", "cockpit_offen", "fahrwerk", "nah_motor", "nah_rad", "nah_heck", "nah_trimm",
	"schlepper", "tankwagen", "crew", "halle", "halle_innen"]


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		prefix = a[1]
	var views: Array = Array(a[2].split(",")) if a.size() > 2 and a[2] != "" else VIEWS
	GroundTextures.set_level(int(a[3]) if a.size() > 3 else 2)
	if OS.get_environment("DRAHT") == "1":
		root.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME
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


## 3/4 von vorn, nah (Motorhaube, Spinner, Kabinenhaube, Flügelnase)
func _view_flugzeug() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-42, -150, 0)
	_look(Vector3(-4.6, 2.3, -6.4), Vector3(-0.4, 1.35, -1.2), 46.0)


func _view_profil() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-45, -110, 0)
	_look(Vector3(-13.5, 1.9, -0.3), Vector3(0, 1.55, -0.3), 40.0)


func _view_cockpit() -> void:
	var a: Aircraft = await _parked()
	a.visual.set_cockpit_view(true)
	sun.rotation_degrees = Vector3(-55, -160, 0)
	# Kopf des Piloten (Marker cam_cockpit), Pilot ausgeblendet: Blick aufs Instrumentenbrett
	var eye := a.global_transform * a.data.cockpit_eye
	for p in a.visual.find_children("pilot", "", true, false):
		var pm := p as MeshInstance3D
		if pm != null and pm.mesh != null:
			var bb := pm.global_transform * pm.get_aabb()
			eye = bb.get_center() + a.global_basis * Vector3(0, bb.size.y * 0.42, 0.02)
		(p as Node3D).visible = false
	print("Auge ", eye, " Flugzeug ", a.global_position)
	var fwd := a.global_basis * Vector3(0, -0.55, -1).normalized()
	_look(eye, eye + fwd, 75.0)


func _view_fahrwerk() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	_look(Vector3(-3.4, 0.6, -3.1), Vector3(-1.5, 0.75, -0.6), 50.0)


func _view_schlepper() -> void:
	_ground()
	_vehicle("fuel_truck", Vector3(1.8, 0, 1.2), deg_to_rad(112.0))
	var t := TowTug.new()
	scene.add_child(t)
	t.set_physics_process(false)
	t.position = Vector3(-0.6, 0, -2.6)
	t.rotation.y = 0.9
	sun.rotation_degrees = Vector3(-45, -150, 0)
	_look(Vector3(-3.2, 1.7, -4.9), Vector3(-0.2, 0.75, -2.0), 50.0)


func _view_tankwagen() -> void:
	_ground()
	_vehicle("fuel_truck", Vector3(0, 0, 0), deg_to_rad(112.0))
	sun.rotation_degrees = Vector3(-40, -150, 0)
	_look(Vector3(-2.6, 1.3, -3.6), Vector3(-0.4, 0.7, -1.2), 50.0)


func _view_crew() -> void:
	_ground()
	var names := ["idle", "carry", "work"]
	for i in names.size():
		var m: Node3D = (load("res://assets/ground/crew_mechanic.glb") as PackedScene).instantiate()
		scene.add_child(m)
		m.position = Vector3((i - 1) * 0.95, 0, 0)
		m.rotation.y = (i - 1) * 0.5
		var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
		if ap != null and ap.has_animation(names[i]):
			ap.play(names[i])
			ap.seek(ap.current_animation_length * 0.3, true)
			ap.pause()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	_look(Vector3(0.4, 1.35, -3.0), Vector3(0, 1.0, 0), 45.0)


func _view_halle() -> void:
	_hangar()
	sun.rotation_degrees = Vector3(-38, -140, 0)
	_look(Vector3(-16, 4.5, -24), Vector3(0, 4.0, 0), 55.0)


func _view_halle_innen() -> void:
	var h := _hangar()
	HangarDressing.dress(h, 2, 5)
	sun.rotation_degrees = Vector3(-38, 150, 0)
	_look(Vector3(-4.6, 2.1, 3.4), Vector3(-10.5, 0.3, 10.5), 62.0)


## Nahaufnahmen (Rundungen): Motorhaube/Spinner/Auspuff, Hauptrad, Leitwerk mit Trimmklappe
func _view_nah_motor() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-35, -120, 0)
	_look(Vector3(-2.2, 2.0, -4.6), Vector3(-0.2, 1.75, -3.3), 45.0)


func _view_nah_rad() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-40, -70, 0)
	_look(Vector3(-3.6, 0.7, -2.6), Vector3(-1.75, 0.45, -1.7), 38.0)


func _view_nah_heck() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	_look(Vector3(-2.8, 2.2, 8.6), Vector3(-0.3, 1.3, 5.9), 45.0)


func _view_nah_ruder() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	_look(Vector3(-1.6, 2.6, 7.6), Vector3(-0.6, 1.9, 6.1), 45.0)


func _view_cockpit_offen() -> void:
	var a: Aircraft = await _parked()
	var c := a.visual.find_child("canopy", true, false) as Node3D
	if c != null:
		c.position.z -= 0.55
	sun.rotation_degrees = Vector3(-55, -160, 0)
	_look(Vector3(-1.3, 3.3, 1.2), Vector3(0, 2.2, 1.0), 50.0)


func _view_nah_trimm() -> void:
	await _parked()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	_look(Vector3(-2.2, 1.05, 6.05), Vector3(0.7, 0.93, 6.05), 22.0)


func _view_cockpit_oben() -> void:
	var a: Aircraft = await _parked()
	a.visual.set_cockpit_view(true)
	for p in a.visual.find_children("pilot", "", true, false):
		(p as Node3D).visible = false
	sun.rotation_degrees = Vector3(-70, -160, 0)
	_look(Vector3(0.0, 3.6, 2.3), Vector3(0, 2.3, 1.6), 50.0)
