extends SceneTree
## Grafik G8/G10: Vorher/Nachher für Vegetation und Wasser (nur Gelände, Vegetation, Brücken; ohne Spiel).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##   --script res://tools/screenshot_g8.gd -- <out_dir> <präfix> [ansichten] [stufe]
## Umgebung: SHOT_VEG (0..3, Standard 2), SHOT_FRAMES (Standard 8), CAM="x,z,agl,ziel_x,ziel_z,ziel_agl,fov" (Ansicht „frei“).

const ALL := ["wald_100", "waldrand", "boden_gras", "hoehe_1500", "fluss", "fluss_200", "bach_bruecke"]
## Waldmitte (Waldgebiet östlich von Platz 0) und Flussbrücke / Bachbrücke (TerrainData.sites)
const FOREST := Vector2(-6538.0, 8934.0)
const RIVER := Vector2(5664.7, 3527.7)
const CREEK := Vector2(-6200.0, 3900.0)

var tw: TerrainWorld


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out_dir: String = a[0] if a.size() > 0 else "/tmp"
	var prefix: String = a[1] if a.size() > 1 else "g8"
	var views: Array = Array(a[2].split(",")) if a.size() > 2 and a[2] != "alle" else ALL
	var level: String = a[3] if a.size() > 3 else "mittel"
	TerrainWorld.overcast_override = 0.0
	Vegetation.override_level = int(OS.get_environment("SHOT_VEG")) if OS.has_environment("SHOT_VEG") else 2
	GraphicsQuality.override_level = level
	GameSettings.apply_runtime()
	tw = TerrainWorld.new()
	root.add_child(tw)
	tw.add_child(RoadsVisual.create(tw.data.roads))
	for s in tw.data.sites:
		if s.type == &"creek_bridge":
			var st := Structure.new()
			st.id = 900000 + tw.data.sites.find(s)
			st.def = Economy.load_def(s.type)
			st.position = s.pos
			st.yaw = float(s.get("yaw", 0.0))
			tw.add_child(StructureVisual.create(st))
	var c := Camera3D.new()
	c.near = 0.3
	c.far = 60000.0
	root.add_child(c)
	c.make_current()
	var frames := int(OS.get_environment("SHOT_FRAMES")) if OS.has_environment("SHOT_FRAMES") else 8
	for name: String in views:
		var v := _view(name)
		var from: Vector3 = v[0]
		var at: Vector3 = v[1]
		c.fov = v[2]
		c.global_position = from
		c.look_at(at, Vector3.UP)
		await process_frame
		tw.vegetation.warm_up()
		for i in frames:
			c.global_position = from
			c.look_at(at, Vector3.UP)
			await process_frame
		# Nah-Auswahl (Hintergrund-Aufgabe) abwarten, sonst fehlt im Bild die volle Stufe
		while tw.vegetation.get("_near_task") >= 0:
			await process_frame
		await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := out_dir.path_join("%s_%s.png" % [prefix, name])
		img.save_png(path)
		print("Screenshot %s (%d s, Dreiecke %d, Zeichenaufrufe %d)" % [path, Time.get_ticks_msec() / 1000,
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit(0)


func _p(xz: Vector2, agl: float) -> Vector3:
	return Vector3(xz.x, tw.height_at(xz.x, xz.y) + agl, xz.y)


## Erster Punkt am Waldrand von der Waldmitte in Richtung dir: [Randpunkt, Richtung nach außen]
func _edge(dir: Vector2) -> Vector2:
	var g := VegetationGen.create(tw)
	var p := FOREST
	for i in 600:
		p += dir * 5.0
		if g.mask_at(p.x, p.y).r < 0.45:
			return p
	return p


func _view(name: String) -> Array:
	match name:
		"wald_100":
			var from := _p(FOREST + Vector2(-250, 350), 100.0)
			return [from, _p(FOREST + Vector2(100, -150), 0.0), 65.0]
		"waldrand":
			var d := Vector2(-1, 0.25).normalized()
			var e := _edge(d)
			var side := Vector2(-d.y, d.x)
			return [_p(e + d * 45.0 + side * 10.0, 3.0), _p(e - d * 10.0 - side * 12.0, 7.0), 65.0]
		"boden_gras":
			var d := Vector2(-1, 0.25).normalized()
			# 16 m vor den ersten Bäumen (Waldrand samt Verzug wie VegetationGen)
			var g := VegetationGen.create(tw)
			var e := _edge(d) + d * 60.0
			while g.forest_at(e.x, e.y) < 0.5 and e.distance_to(FOREST) > 100.0:
				e -= d * 3.0
			return [_p(e + d * 16.0, 1.6), _p(e - d * 5.0 + Vector2(-d.y, d.x) * 14.0, 2.5), 65.0]
		"hoehe_1500":
			var from := _p(FOREST + Vector2(-900, 1500), 1500.0)
			return [from, _p(FOREST + Vector2(200, -800), 0.0), 60.0]
		"fluss":
			# Tiefflug 35 m über dem Fluss, Blick stromab zur Brücke
			var q := tw.water_net.query(RIVER.x, RIVER.y)
			var cr: Dictionary = tw.water_net.courses[q.course]
			var k := _nearest(cr.pts, RIVER)
			var a: Vector2 = cr.pts[maxi(k - 7, 0)]
			return [Vector3(a.x, tw.water_level_at(a.x, a.y) + 30.0, a.y), _p(RIVER, 0.0), 65.0]
		"fluss_200":
			# 200 m über Grund gegen die Sonne (Glanz, Fernsicht)
			var s := tw.sun.global_basis.z
			var d := Vector2(s.x, s.z).normalized()
			return [_p(RIVER - d * 700.0, 220.0), _p(RIVER + d * 200.0, 0.0), 60.0]
		"bach_bruecke":
			return [_p(CREEK + Vector2(30, 26), 9.0), _p(CREEK + Vector2(-4, -3), 1.0), 65.0]
		_:
			var f := OS.get_environment("CAM").split_floats(",")
			return [_p(Vector2(f[0], f[1]), f[2]), _p(Vector2(f[3], f[4]), f[5]), f[6]]


func _nearest(pts: PackedVector2Array, p: Vector2) -> int:
	var best := 0
	for i in pts.size():
		if pts[i].distance_squared_to(p) < pts[best].distance_squared_to(p):
			best = i
	return best
