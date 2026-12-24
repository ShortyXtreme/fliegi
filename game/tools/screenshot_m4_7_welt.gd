extends SceneTree
## M4.7 Paket 3 (Welt und Grafik): Vorher/Nachher an den Orten der Tester-Berichte (Gelände, Vegetation,
## Straßen, Bachbrücken; ohne Spiel). Kamera = Verfolgerblick hinter der gemeldeten Flugzeuglage.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##   --script res://tools/screenshot_m4_7.gd -- <out_dir> <präfix> [ansichten] [stufe]
## Umgebung: SHOT_VEG (0..3), SHOT_FRAMES, SHOT_OC, CAM="x,y,z,kurs,nick" (Ansicht „frei“).

## Ansicht -> [Flugzeug-x, y, z, Kurs°, Nick°]
const VIEWS := {
	"band1": [121.3, 212.2, 1281.7, 45.0, -3.5],
	"band2": [254.2, 210.8, 1140.4, 42.0, 2.1],
	"strasse": [-9036.9, 324.5, 7710.9, 34.0, -3.4],
	"bruecke": [-6167.0, 285.3, 4100.4, 2.0, -9.7],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out_dir: String = a[0] if a.size() > 0 else "/tmp"
	var prefix: String = a[1] if a.size() > 1 else "m4_7"
	var views: Array = Array(a[2].split(",")) if a.size() > 2 else VIEWS.keys()
	var level: String = a[3] if a.size() > 3 else "hoch"
	TerrainWorld.overcast_override = float(OS.get_environment("SHOT_OC")) if OS.has_environment("SHOT_OC") else 0.0
	Vegetation.override_level = int(OS.get_environment("SHOT_VEG")) if OS.has_environment("SHOT_VEG") else 1
	GraphicsQuality.override_level = level
	GameSettings.apply_runtime()
	var tw := TerrainWorld.new()
	root.add_child(tw)
	var roads := RoadsVisual.create(tw.data.roads)
	tw.add_child(roads)
	for s in tw.data.sites:
		if s.type == &"creek_bridge" or s.type == &"river_bridge":
			var st := Structure.new()
			st.id = 900000 + tw.data.sites.find(s)
			st.def = Economy.load_def(s.type)
			st.position = s.pos
			st.yaw = float(s.get("yaw", 0.0))
			tw.add_child(StructureVisual.create(st))
	var c := Camera3D.new()
	c.fov = 70.0
	c.near = 0.3
	c.far = 60000.0
	root.add_child(c)
	c.make_current()
	var frames := int(OS.get_environment("SHOT_FRAMES")) if OS.has_environment("SHOT_FRAMES") else 60
	for name in views:
		var v: Array
		if String(name).begins_with("frei"):
			var p := OS.get_environment("CAM" + String(name).substr(4)).split_floats(",")
			v = [p[0], p[1], p[2], p[3], p[4]]
		else:
			v = VIEWS[name]
		var pos := Vector3(v[0], v[1], v[2])
		var hdg := deg_to_rad(v[3])
		var fwd := Vector3(sin(hdg), 0, -cos(hdg))
		var from := pos - fwd * 14.0 + Vector3(0, 4.0, 0)
		from.y = maxf(from.y, tw.height_at(from.x, from.z) + 1.5)
		var dir := (fwd + Vector3.UP * tan(deg_to_rad(float(v[4]) - 4.0))).normalized()
		var n := 0
		while n < frames:
			c.global_position = from
			c.look_at(from + dir, Vector3.UP)
			await process_frame
			n += 1
			print("  %s Bild %d (%d s)" % [name, n, Time.get_ticks_msec() / 1000])
			if n > 12 and tw.vegetation.settled():
				break
		for i in 6:
			await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := out_dir.path_join("%s_%s.png" % [prefix, name])
		img.save_png(path)
		print("Screenshot ", path)
	quit(0)
