extends SceneTree
## Grafik-Schritt 1 (G0/G1/G4): Vorher/Nachher-Bilder für Licht, Farbe und Lesbarkeit.
## xvfb-run -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##   --resolution 1280x720 --script res://tools/screenshot_grafik.gd -- <out_dir> <präfix> [stufe] [modi]
## Modi (Komma-getrennt, Standard alle): zu_fuss, hoehe_300, hoehe_1500, hoehe_3000, luftkampf,
## luftkampf_fern (800 m), luftkampf_2km (Grafik-Schritt 2: Gegner 2 km vor dem Boden, Lesbarkeit im Dunst).
## Stufe: niedrig/mittel/hoch (GraphicsQuality, falls vorhanden; Standard mittel).
## Hinweis: xvfb/OpenGL = Compatibility-Renderer. SSAO, TAA/FSR2 und Bildskalierung wirken dort nicht,
## Tonemapping (AgX), Sonne, Umgebungslicht, Belichtung, Farbkorrektur und Glow schon.
## Präfix „vorher…“ schaltet GraphicsQuality.legacy ein (Stand M3.18).
## SHOT_VEG=0..3 setzt die Vegetationsstufe (Standard 1, schneller im Software-Renderer).

const ALL := ["zu_fuss", "hoehe_300", "hoehe_1500", "hoehe_3000", "luftkampf", "luftkampf_fern", "luftkampf_2km"]

var out_dir := "user://"
var prefix := "vorher"
var level := "mittel"
var modes: Array = ALL


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		prefix = a[1]
	if a.size() > 2:
		level = a[2]
	if a.size() > 3:
		modes = Array(a[3].split(","))
	_run.call_deferred()


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var p := out_dir.path_join("%s_%s.png" % [prefix, n])
	img.save_png(p)
	print("Screenshot ", p)


func _run() -> void:
	Game.wind_override = "aus"
	TerrainWorld.overcast_override = 0.0
	Vegetation.override_level = int(OS.get_environment("SHOT_VEG")) if OS.has_environment("SHOT_VEG") else 1
	var gq_path := "res://world/graphics_quality.gd"
	var gq: GDScript = load(gq_path) if ResourceLoader.exists(gq_path) else null
	if gq != null:
		gq.set("override_level", level)
		# Präfix „vorher…“: Licht/Farbe wie bis M3.18 (GraphicsQuality.legacy: Filmic, Sonne 0,75,
		# Umgebung 0,55, kein Glow/SSAO, MSAA 2×) – für Vorher-Bilder nach dem Einbau
		gq.set("legacy", prefix.begins_with("vorher"))
	var game: Game = load("res://world/main.tscn").instantiate()
	root.add_child(game)
	for i in 60:
		await physics_frame
	game.hud.visible = false
	var cover := game.get_node_or_null("LoadCover")
	if cover != null:
		cover.queue_free()   # M3.18-Ladebild: hier unerwünscht
	var tw: TerrainWorld = null
	for n in game.find_children("*", "TerrainWorld", true, false):
		tw = n
	var pa := game.player_aircraft
	var af: Node3D = null
	for n in game.find_children("Airfield*", "Node3D", true, false):
		if af == null or (n as Node3D).global_position.distance_to(pa.global_position) \
				< af.global_position.distance_to(pa.global_position):
			af = n
	var c := Camera3D.new()
	c.fov = 60.0
	c.near = 0.1
	c.far = 60000.0
	game.add_child(c)
	c.make_current()
	for m in modes:
		await _mode(String(m), game, tw, af, c)
	quit(0)


func _mode(m: String, game: Game, tw: TerrainWorld, af: Node3D, c: Camera3D) -> void:
	var pa := game.player_aircraft
	c.fov = 60.0
	var follow: Aircraft = null
	var off := Vector3.ZERO
	var look := Vector3.ZERO
	var from := Vector3.ZERO
	var at := Vector3.ZERO
	match m:
		"zu_fuss":
			# Augenhöhe neben dem eigenen Flugzeug am Abstellplatz, Blick über Flugzeug zu den Hallen
			var p := pa.global_position
			var fwd := -pa.global_basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			var side := fwd.cross(Vector3.UP)
			from = p + side * 9.0 + fwd * 7.0
			from.y = tw.height_at(from.x, from.z) + 1.7
			at = p + Vector3(0, 0.8, 0) - side * 4.0
		"hoehe_300", "hoehe_1500", "hoehe_3000":
			var alt := {"hoehe_300": 300.0, "hoehe_1500": 1500.0, "hoehe_3000": 3000.0}[m] as float
			var p2 := af.to_global(Vector3(1200, 0, 1800))
			from = Vector3(p2.x, tw.height_at(p2.x, p2.z) + alt, p2.z)
			var d := (af.global_position - p2)
			d.y = 0.0
			d = d.normalized()
			at = from + d * 1000.0 - Vector3.UP * 1000.0 * tan(deg_to_rad(12.0 if alt < 1000.0 else 20.0))
		"luftkampf", "luftkampf_fern", "luftkampf_2km":
			# Gegner 1.000 m über Grund im Geradeausflug; Kamera wie Verfolgerblick des Spielers
			# dahinter und leicht darüber (Gegner vor dem Boden – der schwierige Lesbarkeitsfall)
			var e: Aircraft = game.ai_aircrafts[0] if not game.ai_aircrafts.is_empty() else pa
			var p3 := af.to_global(Vector3(2000, 0, -3000))
			var hdg := Vector3(0.8, 0, -0.6).normalized()
			var ep := Vector3(p3.x, tw.height_at(p3.x, p3.z) + 1000.0, p3.z)
			e.place(Transform3D(Basis.looking_at(hdg, Vector3.UP), ep), 110.0, 0.8, false)
			follow = e
			e.freeze = true   # Gegner steht still in Fluglage (KI würde sonst sofort abdrehen/rollen)
			# nah: Schussentfernung 120 m mit engem Blickwinkel (Zoom wie beim Zielen); fern: 800 m Normalblick
			var dist := {"luftkampf": 120.0, "luftkampf_fern": 800.0, "luftkampf_2km": 2000.0}[m] as float
			c.fov = 40.0 if m == "luftkampf" else 60.0
			# Welt-Achsen: hinter dem Gegner (gegen Kurs), etwas seitlich und darüber → Gegner vor dem Boden
			off = -hdg * dist + Vector3.UP * dist * 0.18 + hdg.cross(Vector3.UP) * 6.0
			look = Vector3.ZERO
			if pa != e:
				pa.place(Transform3D(Basis.looking_at(hdg, Vector3.UP), ep + hdg * -2000.0 + Vector3.UP * 300.0),
					110.0, 0.8, false)
	var veg: Vegetation = tw.vegetation
	var n_frames := 0
	# SHOT_FRAMES: höchstens so viele Bilder auf die Vegetation warten (Software-Renderer ist langsam)
	var max_frames := int(OS.get_environment("SHOT_FRAMES")) if OS.has_environment("SHOT_FRAMES") else 160
	while true:
		if follow != null:
			c.global_position = follow.global_position + off
			c.look_at(follow.global_position + look, Vector3.UP)
		else:
			c.global_position = from
			c.look_at(at, Vector3.UP)
		await process_frame
		n_frames += 1
		if n_frames % 40 == 0:
			print("  %s: Bild %d, Vegetation fertig %s" % [m, n_frames, veg == null or veg.settled()])
		if n_frames > max_frames or (n_frames > mini(30, max_frames) and (veg == null or veg.settled())):
			break
	for i in 20:
		if follow != null:
			c.global_position = follow.global_position + off
			c.look_at(follow.global_position + look, Vector3.UP)
		await process_frame
	if follow != null:
		print("  %s: Abstand Kamera–Gegner %.0f m, Gegner %s, Höhe über Grund %.0f m" % [m,
			c.global_position.distance_to(follow.global_position), follow.name,
			follow.global_position.y - tw.height_at(follow.global_position.x, follow.global_position.z)])
	await _shot(m)
