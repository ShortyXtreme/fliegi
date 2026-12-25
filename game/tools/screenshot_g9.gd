extends SceneTree
## Grafik G9: Vorher/Nachher-Bilder (Materialien Flugzeug, Wrack, Fahrzeuge, Halle) in einer
## leichten Szene (Boden, Himmel, Sonne; ohne Spielwelt).
## xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 \
##   --script res://tools/screenshot_g9.gd -- <ausgabeordner> <präfix> [ansichten] [stufe 0..2]
## Ansichten: boden, detail, flug, gegner, loecher, wrack, rauch, fahrzeuge, lkw, halle, hallein, gebaeude.
## Hinweis: OpenGL (Compatibility), nicht Vulkan/Forward+ (kein SSAO/TAA; Schatten weicher dort).

var out := "res://../docs/screens_grafik"
var prefix := "g9_nachher"
var cam: Camera3D
var sun: DirectionalLight3D
var scene: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		prefix = a[1]
	var views: Array = Array(a[2].split(",")) if a.size() > 2 and a[2] != "" else \
			["boden", "detail", "flug", "gegner", "loecher", "wrack", "rauch", "fahrzeuge", "lkw", "halle", "hallein", "gebaeude"]
	GroundTextures.set_level(int(a[3]) if a.size() > 3 else 2)
	seed(7)
	_stage()
	for v in views:
		var holder := Node3D.new()
		scene = holder
		root.add_child(holder)
		await call("_view_" + v)
		await _shot(v)
		holder.queue_free()
		await process_frame
	quit(0)


func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.27, 0.42, 0.66)
	sm.sky_horizon_color = Color(0.67, 0.72, 0.78)
	sm.ground_horizon_color = Color(0.55, 0.58, 0.55)
	sm.ground_bottom_color = Color(0.33, 0.35, 0.3)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.12
	env.environment = e
	root.add_child(env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -138, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	root.add_child(sun)
	cam = Camera3D.new()
	cam.far = 4000.0
	root.add_child(cam)
	cam.make_current()


func _ground() -> void:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(600, 600)
	mi.mesh = p
	var m := StandardMaterial3D.new()
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = 0.03
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = 512
	t.height = 512
	t.seamless = true
	var g := Gradient.new()
	g.set_color(0, Color(0.23, 0.26, 0.13))
	g.set_color(1, Color(0.36, 0.35, 0.19))
	t.color_ramp = g
	m.albedo_texture = t
	m.uv1_scale = Vector3(14, 14, 1)
	m.roughness = 1.0
	mi.material_override = m
	scene.add_child(mi)


func _look(from: Vector3, to: Vector3, fov := 45.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, to, Vector3.UP)


func _shot(name: String) -> void:
	for i in int(OS.get_environment("SHOT_FRAMES")) if OS.has_environment("SHOT_FRAMES") else 5:
		await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(out.path_join("%s_%s.png" % [prefix, name]))
	print("Screenshot ", name)


func _aircraft(pos: Vector3, flying := false, nation := Nations.BLUE) -> Aircraft:
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), true)
	a.nation_id = nation
	scene.add_child(a)
	a.place(Transform3D(Basis(), pos), 0.0, 0.0, false)
	a.freeze = true
	a.set_physics_process(false)
	await process_frame
	a.visual.snap_gear(0.0 if flying else 1.0)
	return a


## Flugzeug am Boden: Unterkante der Räder auf y = 0 (Nase -Z).
func _parked(nation := Nations.BLUE) -> Aircraft:
	_ground()
	var a: Aircraft = await _aircraft(Vector3(0, 1.82, 0), false, nation)
	a.rotation.x = deg_to_rad(10.0)
	a.position.y = 1.72
	return a


func _view_boden() -> void:
	await _parked()
	_look(Vector3(-6.4, 2.6, -6.8), Vector3(0, 1.5, 0.3), 46.0)


func _view_detail() -> void:
	await _parked()
	_look(Vector3(-3.3, 2.9, -2.3), Vector3(-0.3, 1.9, 0.2), 46.0)


func _view_gegner() -> void:
	await _parked(Nations.BLUE + 1)
	_look(Vector3(6.6, 3.2, -5.2), Vector3(0, 1.4, 0.6), 46.0)


func _view_flug() -> void:
	var a: Aircraft = await _aircraft(Vector3(0, 300, 0), true)
	a.rotation = Vector3(deg_to_rad(6.0), 0, deg_to_rad(-22.0))
	_look(Vector3(-9.0, 304.5, 5.5), Vector3(0, 299.8, 0.2), 42.0)


func _view_loecher() -> void:
	var a: Aircraft = await _aircraft(Vector3(0, 300, 0), true)
	var dm := a.damage
	var hb := dm.hitboxes
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mg: AmmoDef = load("res://weapons/data/ammo/792_pmk.tres")
	var mine: AmmoDef = load("res://weapons/data/ammo/20_he.tres")
	var n := 0
	for s in [[mg, 30, Vector3(-2.6, 0.0, 0.1), 0.6, Vector3(0, 0.8, 0.6)],
			[mine, 2, Vector3(-1.0, 0.15, 5.9), 0.15, Vector3(0, 0.9, 0.3)]]:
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
	_look(Vector3(-4.6, 303.4, 2.6), Vector3(-2.4, 300, 0.2), 60.0)


func _view_wrack() -> void:
	seed(11)
	var a: Aircraft = await _parked()
	var w := Wreck.spawn_from_aircraft(a, 600.0, true)
	a.visible = false
	a.position.y = 500.0
	CrashFx.impact(scene, w.global_position, true, 600.0)
	await create_timer(2.5).timeout
	_look(Vector3(-8.5, 4.6, -7.5), Vector3(0, 0.8, 0.5), 46.0)


func _view_rauch() -> void:
	seed(12)
	_ground()
	Weather.set_steady(270.0, 6.0)
	CrashFx.impact(scene, Vector3.ZERO, true, 600.0)
	await process_frame
	# Säule vorab rechnen (Software-Renderer: sonst zu wenige Bilder)
	for p in scene.find_children("*", "GPUParticles3D", true, false):
		var g := p as GPUParticles3D
		if not g.one_shot:
			g.preprocess = g.lifetime
			g.restart()
	for d in scene.find_children("WindDrift", "", true, false):
		d.call("update")
	await create_timer(1.0).timeout
	_look(Vector3(8, 12.0, -62.0), Vector3(8, 14.0, 0), 55.0)


func _vehicle(model: String, pos: Vector3, yaw: float) -> Node3D:
	var v: GroundVehicle = FuelTruck.create() if model == "fuel_truck" else AmmoCart.new()
	v.set_physics_process(false)
	scene.add_child(v)
	v.apply_model(AirfieldOps.load_model(model))
	v.place(pos, yaw)
	return v


func _view_fahrzeuge() -> void:
	_ground()
	_vehicle("fuel_truck", Vector3(-2.2, 0, 0), deg_to_rad(20.0))
	_vehicle("ammo_cart", Vector3(2.6, 0, 1.0), deg_to_rad(-12.0))
	for i in 3:
		var d := AirfieldOps.load_model("fuel_drum")
		scene.add_child(d)
		d.position = Vector3(5.6 + i * 0.7, 0, -1.0 - i * 0.4)
		_weather(d, "kleinteil")
	_look(Vector3(-5.6, 2.7, -7.4), Vector3(0.4, 1.0, 0.2), 48.0)


## Dynamisch, damit das Werkzeug auch auf dem Stand vor G9 läuft (Vorher-Bilder).
func _weather(n: Node3D, kind: String) -> void:
	var p := "res://world/materials/weather_materials.gd"
	if ResourceLoader.exists(p):
		(load(p) as Script).call("apply", n, kind)


func _view_lkw() -> void:
	_ground()
	_vehicle("ammo_cart", Vector3.ZERO, deg_to_rad(-70.0))
	_look(Vector3(-4.4, 2.2, -3.6), Vector3(0, 1.1, 0.4), 48.0)


func _hangar() -> Node3D:
	_ground()
	var h := AirfieldOps.load_model("hangar")
	scene.add_child(h)
	AirfieldOps.dress_hangar(h)
	return h


func _view_halle() -> void:
	_hangar()
	var d := AirfieldOps.load_model("fuel_depot")
	scene.add_child(d)
	d.position = Vector3(-22, 0, -8)
	_weather(d, "gebaeude")
	_vehicle("fuel_truck", Vector3(9, 0, -15), deg_to_rad(70.0))
	_look(Vector3(-17, 6.0, -31), Vector3(-2, 3.6, -5), 52.0)


func _view_hallein() -> void:
	_hangar()
	_look(Vector3(-6.0, 2.6, -7.0), Vector3(3.0, 1.6, 6.0), 70.0)


func _view_gebaeude() -> void:
	_ground()
	var defs := ["aircraft_factory", "ammo_factory", "depot", "refinery"]
	var x := -30.0
	var i := 0
	for id in defs:
		if not ResourceLoader.exists("res://economy/data/%s.tres" % id):
			continue
		var s := Structure.new()
		s.id = 100 + i
		s.def = Economy.load_def(StringName(id))
		s.position = Vector3(x, 0, 0)
		if i == 2:
			s.state = Structure.State.DAMAGED
		var v := StructureVisual.create(s)
		scene.add_child(v)
		x += s.def.footprint.x + 6.0
		i += 1
	var mid := (x - 36.0) * 0.5
	print("Gebäude ", i, " Breite bis ", x, " ", scene.get_children().map(func(c): return c.position))
	_look(Vector3(mid - 28, 20, -52), Vector3(mid, 4, 0), 55.0)
