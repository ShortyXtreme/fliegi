extends SceneTree
## Grafik „prozedurales Rauschen“: Vorher/Nachher der Bodentexturen (Wiese, Acker, Vorfeld-Gras).
## MESA_SHADER_CACHE_DISABLE=true xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##   --script res://tools/screenshot_noise.gd -- <out_dir> <präfix> [stufe] [ansichten]
## Ansichten: wiese_nah (2 m), acker_nah (2 m), wiese_25, wiese_150, wiese_600, acker_25, acker_150, vorfeld.
## Ohne Vegetation (SHOT_VEG=0, Standard), damit der Boden selbst zu sehen ist.

const ALL := ["wiese_nah", "acker_nah", "wiese_25", "wiese_150", "wiese_600", "acker_25", "acker_150", "vorfeld"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out_dir: String = a[0] if a.size() > 0 else "/tmp"
	var prefix: String = a[1] if a.size() > 1 else "noise"
	var level: String = a[2] if a.size() > 2 else "mittel"
	var views: Array = Array(a[3].split(",")) if a.size() > 3 else ALL
	Game.wind_override = "aus"
	TerrainWorld.overcast_override = 0.0
	Vegetation.override_level = int(OS.get_environment("SHOT_VEG")) if OS.has_environment("SHOT_VEG") else 0
	GraphicsQuality.override_level = level
	GameSettings.apply_runtime()
	var game: Game = load("res://world/main.tscn").instantiate()
	root.add_child(game)
	for i in 30:
		await physics_frame
	game.hud.visible = false
	var cover := game.get_node_or_null("LoadCover")
	if cover != null:
		cover.queue_free()
	var tw: TerrainWorld = null
	for n in game.find_children("*", "TerrainWorld", true, false):
		tw = n
	var pa := game.player_aircraft
	var home := Vector2(pa.global_position.x, pa.global_position.z)
	var gen := VegetationGen.create(tw)
	var meadow := _find(gen, home, false)
	var acker := _find(gen, home, true)
	print("Wiese ", meadow, " Acker ", acker, " Platz ", home)
	var c := Camera3D.new()
	c.near = 0.1
	c.far = 60000.0
	c.fov = 60.0
	game.add_child(c)
	c.make_current()
	for m: String in views:
		var at_xz := meadow
		var agl := 2.0
		var pitch := 22.0
		match m:
			"wiese_25":
				agl = 25.0
				pitch = 38.0
			"wiese_150":
				agl = 150.0
				pitch = 40.0
			"wiese_600":
				agl = 600.0
				pitch = 40.0
			"acker_nah":
				at_xz = acker
				agl = 2.2
				pitch = 22.0
			"acker_25":
				at_xz = acker
				agl = 25.0
				pitch = 38.0
			"acker_150":
				at_xz = acker
				agl = 150.0
				pitch = 40.0
			"vorfeld":
				at_xz = home + Vector2(14.0, 10.0)
				agl = 7.0
				pitch = 32.0
		# Zielpunkt = at_xz, Kamera südlich davon
		var ground := tw.height_at(at_xz.x, at_xz.y)
		var back := agl / tan(deg_to_rad(pitch))
		var from := Vector3(at_xz.x, 0.0, at_xz.y + back)
		from.y = maxf(ground, tw.height_at(from.x, from.z)) + agl
		for i in 8:
			c.global_position = from
			c.look_at(Vector3(at_xz.x, ground, at_xz.y), Vector3.UP)
			await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := out_dir.path_join("%s_%s.png" % [prefix, m])
		img.save_png(path)
		print("Screenshot %s (%d s)" % [path, Time.get_ticks_msec() / 1000])
	quit(0)


## nächste flache Wiese (field = false) bzw. gepflügter Acker (true) mit 60 m gleichem Umfeld
func _find(gen: VegetationGen, home: Vector2, field: bool) -> Vector2:
	for ring in range(4, 120):
		for k in ring * 6:
			var ang := TAU * k / (ring * 6.0)
			var p := home + Vector2(cos(ang), sin(ang)) * ring * 60.0
			var ok := true
			for o: Vector2 in [Vector2.ZERO, Vector2(45, 0), Vector2(-45, 0), Vector2(0, 45), Vector2(0, -45)]:
				var q := p + o
				var m := gen.mask_at(q.x, q.y)
				var f := gen.field_info(q.x, q.y, m)
				if m.r > 0.05 or m.g > 0.05 or m.b > 0.05 or f[0] < 0.08 or gen.water_edge(q.x, q.y) < 30.0:
					ok = false
				elif field:
					ok = ok and f[2] > 0.95 and f[3] > 0.57 and f[3] < 0.67
				else:
					ok = ok and f[2] < 0.05
				if absf(gen.height(q.x, q.y) - gen.height(p.x, p.y)) > 6.0:
					ok = false
			if ok:
				return p
	return home
