extends SceneTree
## Grafik-Reste: Vorher/Nachher (Gelände, Straßen, Brücken, Gebäude; ohne Spiel).
## MESA_SHADER_CACHE_DISABLE=true xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##   --script res://tools/screenshot_rest.gd -- <out_dir> <präfix> [ansichten] [stufe]
## Ansichten: h3000, h800 (Horizont), bach, bach_hoch, bruecke_n, bruecke_s, gebaeude, gebaeude_nah, lkw,
## karten (Kniekarte und Lagetisch-Karte, ohne Landschaft). CAM="x,y_über_grund,z,zx,zy,zz,fov" = „frei“.

const ALL := ["h3000", "h800", "bach", "bach_nah", "bach_hoch", "ende_s", "bruecke_n", "bruecke_s", "gebaeude", "gebaeude_nah", "lkw"]
const CREEK := Vector2(-6200.0, 3900.0)
const BRIDGE_N := Vector2(-5880.0, -4020.0)
const BRIDGE_S := Vector2(5664.7, 3527.7)
const WORKS := Vector2(-5200.0, 2610.0)

var tw: TerrainWorld
var out_dir := "/tmp"
var prefix := "rest"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	out_dir = a[0] if a.size() > 0 else out_dir
	prefix = a[1] if a.size() > 1 else prefix
	var views: Array = Array(a[2].split(",")) if a.size() > 2 and a[2] != "alle" else ALL
	var level: String = a[3] if a.size() > 3 else "mittel"
	TerrainWorld.overcast_override = 0.0
	Vegetation.override_level = int(OS.get_environment("SHOT_VEG")) if OS.has_environment("SHOT_VEG") else 1
	GraphicsQuality.override_level = level
	GameSettings.apply_runtime()
	if views == ["karten"]:
		await _maps()
		quit(0)
		return
	tw = TerrainWorld.new()
	root.add_child(tw)
	var rd: Dictionary = tw.data.road_data() if tw.data.has_method("road_data") else tw.data.roads
	tw.add_child(RoadsVisual.create(rd))
	for s in tw.data.sites:
		var works: bool = Vector2(s.pos.x, s.pos.z).distance_to(WORKS) < 400.0 and s.type != &"build_slot"
		if s.type == &"creek_bridge" or s.type == &"river_bridge" or works:
			var st := Structure.new()
			st.id = 900000 + tw.data.sites.find(s)
			st.def = Economy.load_def(s.type)
			if st.def == null:
				continue
			st.site_id = s.id
			st.position = s.pos
			st.yaw = float(s.get("yaw", 0.0))
			tw.add_child(StructureVisual.create(st))
	var truck := AirfieldOps.load_model("fuel_truck")
	var truck_at := Vector2(-5060.0, 2440.0)
	tw.add_child(truck)
	truck.position = Vector3(truck_at.x, tw.height_at(truck_at.x, truck_at.y), truck_at.y)
	WeatherMaterials.apply(truck, "fahrzeug")
	var c := Camera3D.new()
	c.near = 0.3
	c.far = 60000.0
	root.add_child(c)
	c.make_current()
	var frames := int(OS.get_environment("SHOT_FRAMES")) if OS.has_environment("SHOT_FRAMES") else 6
	for name: String in views:
		var v := _view(name, truck)
		c.fov = v[2]
		c.global_position = v[0]
		c.look_at(v[1], Vector3.UP)
		await process_frame
		tw.vegetation.warm_up()
		for i in frames:
			c.global_position = v[0]
			c.look_at(v[1], Vector3.UP)
			await process_frame
		while tw.vegetation.get("_near_task") >= 0:
			await process_frame
		await process_frame
		_save(name)
	quit(0)


func _save(name: String) -> void:
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var path := out_dir.path_join("%s_%s.png" % [prefix, name])
	img.save_png(path)
	print("Screenshot %s (%d s, Dreiecke %d, Zeichenaufrufe %d)" % [path, Time.get_ticks_msec() / 1000,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


func _p(xz: Vector2, agl: float) -> Vector3:
	return Vector3(xz.x, tw.height_at(xz.x, xz.y) + agl, xz.y)


func _view(name: String, truck: Node3D) -> Array:
	match name:
		"h3000":
			return [Vector3(0, 3200, 6000), Vector3(0, 2450, 1000), 65.0]
		"h800":
			return [_p(Vector2(-3000, -6000), 800.0), _p(Vector2(-3000, -6000), 800.0) + Vector3(3000, -330, -5000), 65.0]
		"bach":
			return [_p(CREEK + Vector2(75, 40), 22.0), _p(CREEK + Vector2(25, -30), 0.0), 65.0]
		"bach_hoch":
			return [_p(CREEK + Vector2(150, 160), 140.0), _p(CREEK + Vector2(-20, -40), 0.0), 60.0]
		"bach_nah":
			return [_p(CREEK + Vector2(62, -8), 38.0), _p(CREEK + Vector2(30, -36), 0.0), 60.0]
		"ende_s":
			return [_p(BRIDGE_S + Vector2(-112, 112), 30.0), _p(BRIDGE_S + Vector2(-88, 46), 1.0), 60.0]
		"bruecke_n":
			return [_p(BRIDGE_N + Vector2(20, 130), 90.0), _p(BRIDGE_N + Vector2(0, 10), 0.0), 70.0]
		"bruecke_s":
			return [_p(BRIDGE_S + Vector2(-40, 130), 95.0), _p(BRIDGE_S + Vector2(0, 0), 0.0), 70.0]
		"gebaeude":
			return [_p(WORKS + Vector2(150, 190), 70.0), _p(WORKS + Vector2(0, 0), 0.0), 55.0]
		"gebaeude_nah":
			return [_p(Vector2(-5080, 2565), 9.0), _p(Vector2(-5110, 2522), 4.0), 60.0]
		"lkw":
			var f := -truck.global_basis.z
			return [truck.position + f * 8.0 + Vector3(2.5, 2.2, 0), truck.position + Vector3(0, 1.3, 0), 45.0]
		_:
			var f := OS.get_environment("CAM").split_floats(",")
			return [_p(Vector2(f[0], f[2]), f[1]), _p(Vector2(f[3], f[5]), f[4]), f[6]]


# --- Karten (Kniekarte und Lagetisch) ohne Landschaft ----------------------------------------------

func _maps() -> void:
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	MapRelief.prepare(td, false)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.45, 0.52, 0.55)
	bg.size = Vector2(root.size)
	layer.add_child(bg)
	var pm := PaperMap.new()
	pm.terrain = td
	root.add_child(pm)
	pm.request()
	for i in 6:
		await process_frame
	# Ausschnitt der Tischkarte um die Flussbrücke Süd, daneben die Kniekarte
	var img := pm.get_texture().get_image()
	var wr := MapRelief.world_rect()
	var at := PaperMap.world_to_px(Vector2(3500, 3000), wr) * (float(PaperMap.TEX_RES) / PaperMap.RES)
	var part := img.get_region(Rect2i(int(at.x) - 350, int(at.y) - 350, 700, 700))
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(part)
	tr.position = Vector2(10, 10)
	tr.size = Vector2(520, 520)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.add_child(tr)
	var k := KneeMap.new()
	k.nation_id = Nations.BLUE
	k.terrain = td
	k.view = NationView.new(Nations.BLUE)
	k.visible = true
	layer.add_child(k)
	k.position = Vector2(560, 40)
	for i in 8:
		await process_frame
	_save("karten")
