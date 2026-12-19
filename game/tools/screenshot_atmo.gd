extends SceneTree
## Grafik-Schritt 2: schnelle Abstimm-Bilder nur mit Gelände, Himmel und Vegetation (ohne Spiel, ≈ 3× schneller
## als tools/screenshot_grafik.gd). Gleiche Kamerapunkte wie dort (Platz 0).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##   --script res://tools/screenshot_atmo.gd -- <out_dir> <präfix> [modi] [stufe]
## Modi: boden, hoehe_300, hoehe_1500, hoehe_3000, gegenlicht_1500. Umgebung: SHOT_OC (Bedeckung 0..1),
## SHOT_COVER (Bedeckung der Wolkenschicht), SHOT_VEG (Vegetationsstufe, Standard 1), BAKE=0 (ohne Geländeschatten), SHOT_FRAMES (Bilder je Ansicht).

var out_dir := "/tmp"
var prefix := "atmo"
var modes: Array = ["boden", "hoehe_300", "hoehe_1500", "hoehe_3000"]
var level := "mittel"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		prefix = a[1]
	if a.size() > 2:
		modes = Array(a[2].split(","))
	if a.size() > 3:
		level = a[3]
	_run.call_deferred()


func _run() -> void:
	TerrainWorld.overcast_override = float(OS.get_environment("SHOT_OC")) if OS.has_environment("SHOT_OC") else 0.0
	Vegetation.override_level = int(OS.get_environment("SHOT_VEG")) if OS.has_environment("SHOT_VEG") else 1
	GraphicsQuality.override_level = level
	if OS.has_environment("SHOT_COVER"):
		TerrainWorld.cloud_cover_override = float(OS.get_environment("SHOT_COVER"))
	GameSettings.apply_runtime()
	var tw := TerrainWorld.new()
	root.add_child(tw)
	var c := Camera3D.new()
	c.fov = 60.0
	c.near = 0.1
	c.far = 60000.0
	root.add_child(c)
	c.make_current()
	var af := tw.get_node("Terrain/Airfield0") as Node3D
	var frames := int(OS.get_environment("SHOT_FRAMES")) if OS.has_environment("SHOT_FRAMES") else 12
	for m in modes:
		var from := Vector3.ZERO
		var at := Vector3.ZERO
		match String(m):
			"boden":
				var p := af.to_global(Vector3(-60, 0, 420))
				from = Vector3(p.x, tw.height_at(p.x, p.z) + 1.7, p.z)
				at = af.to_global(Vector3(-120, 0, -200))
				at.y = from.y + 4.0
			"hoehe_300", "hoehe_1500", "hoehe_3000", "gegenlicht_1500":
				var alt := {"hoehe_300": 300.0, "hoehe_1500": 1500.0, "hoehe_3000": 3000.0, "gegenlicht_1500": 1500.0}[m] as float
				var p2 := af.to_global(Vector3(1200, 0, 1800))
				from = Vector3(p2.x, tw.height_at(p2.x, p2.z) + alt, p2.z)
				var d := (af.global_position - p2)
				if m == "gegenlicht_1500":
					var s := tw.sun.global_basis.z
					d = Vector3(s.x, 0, s.z)
				d.y = 0.0
				d = d.normalized()
				at = from + d * 1000.0 - Vector3.UP * 1000.0 * tan(deg_to_rad(12.0 if alt < 1000.0 else 20.0))
		for i in frames:
			c.global_position = from
			c.look_at(at, Vector3.UP)
			await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := out_dir.path_join("%s_%s.png" % [prefix, m])
		img.save_png(path)
		print("Screenshot ", path)
	# Kontrolle der vorberechneten Geländeschatten: R Sonne, G Himmel als Graubilder (verkleinert)
	if tw.bake != null:
		var bi := tw.bake.get_texture().get_image()
		bi.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
		var sun_i := Image.create(1024, 1024, false, Image.FORMAT_RGB8)
		for y in 1024:
			for x in 1024:
				var p := bi.get_pixel(x, y)
				sun_i.set_pixel(x, y, Color(p.r, p.g, p.r))
		var bp := out_dir.path_join("%s_bake.png" % prefix)
		sun_i.save_png(bp)
		print("Bake ", bp)
	quit(0)
