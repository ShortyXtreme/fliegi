extends SceneTree
## M3.13-Screenshots: echte Texturen (Boden, Rinde, Holz) und HDRI-Himmel.
## xvfb-run -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##   --resolution 1280x720 --script res://tools/screenshot_m3_13.gd -- <out_dir> <modus> [stufe] [bedeckt]
## Modus: flugplatz, wiese_nah, wald, ufer, luft, halle, himmel_boden, himmel_luft (Horizont aus Boden-
## bzw. 1.500 m Höhe), sonne (Kontrolle: Blick zur Sonne); M3.16: hecke, felder_luft. Präfix: SHOT_PREFIX.
## Stufe: Texturqualität niedrig/mittel/hoch (Standard mittel). bedeckt: 0..1 (Standard Wetter = 0).

var out_dir := "user://"
var mode := "flugplatz"
var suffix := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		mode = args[1]
	if args.size() > 2:
		GroundTextures.set_level_name(args[2])
		if args[2] != "mittel":
			suffix = "_" + args[2]
	if args.size() > 3:
		TerrainWorld.overcast_override = float(args[3])
		suffix += "_bedeckt"
	_run.call_deferred()


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() > 1600:
		img.resize(1600, int(1600.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	img.save_png(out_dir.path_join(n + ".png"))
	print("Screenshot ", out_dir.path_join(n + ".png"))


func _run() -> void:
	Game.wind_override = "aus"
	# M3.17: SHOT_VEG=0..3 setzt die Vegetationsstufe (0 = aus, schneller im Software-Renderer)
	if OS.has_environment("SHOT_VEG"):
		Vegetation.override_level = int(OS.get_environment("SHOT_VEG"))
	var game: Game = load("res://world/main.tscn").instantiate()
	root.add_child(game)
	for i in 60:
		await physics_frame
	game.hud.visible = false
	var pa := game.player_aircraft.global_position
	var af: Node3D = null
	for n in game.find_children("Airfield*", "Node3D", true, false):
		if af == null or (n as Node3D).global_position.distance_to(pa) < af.global_position.distance_to(pa):
			af = n
	var tw: TerrainWorld = null
	for n in game.find_children("*", "TerrainWorld", true, false):
		tw = n
	var l: AirfieldLayout = tw.airfield_layout(int(String(af.name).trim_prefix("Airfield")))
	var s0 := l.runway_start.z
	var c := Camera3D.new()
	c.fov = 55.0
	c.far = 60000.0
	game.add_child(c)
	c.make_current()
	var from: Vector3
	var at: Vector3
	match mode:
		"flugplatz":
			from = af.to_global(Vector3(45, 1.7, s0 - 40))
			at = af.to_global(Vector3(-120, 5, s0 - 300))
		"wiese_nah":
			# Rand der Graspiste: platt gefahrene Bahn (dirt_floor) im Gras, Blick schräg nach unten
			from = af.to_global(Vector3(14, 1.7, s0 - 20))
			at = af.to_global(Vector3(2, 0, s0 - 34))
		"luft":
			var p := af.to_global(Vector3(2500, 0, -3500))
			from = Vector3(p.x, tw.height_at(p.x, p.z) + 500.0, p.z)
			at = af.to_global(Vector3(4500, 0, -7000))
			at.y = tw.height_at(at.x, at.z)
		"wald":
			var e := _forest_inside(tw, af.global_position)
			from = e[0]
			at = e[1]
		"ufer":
			var e := _bank(tw)
			from = e[0]
			at = e[1]
		"halle":
			var h: Node3D = game.find_children("hangar", "Node3D", true, false)[0]
			var fwd := h.global_transform.basis.z
			var side := h.global_transform.basis.x
			from = h.global_position + fwd * 22.0 + side * 13.0 + Vector3(0, 2.0, 0)
			at = h.global_position + fwd * 6.0 + Vector3(0, 3.5, 0)
		"himmel_boden", "himmel_luft":
			# Blick zum Horizont, 50° neben der Sonne (Sonne am Bildrand, Wolken im Gegenlicht und seitlich)
			var sd := tw.sun.global_transform.basis.z
			var hd := Vector3(sd.x, 0, sd.z).normalized().rotated(Vector3.UP, deg_to_rad(50.0))
			var base := af.to_global(Vector3(-40, 0, s0 - 120))
			var alt := 1.7 if mode == "himmel_boden" else 1500.0
			from = Vector3(base.x, tw.height_at(base.x, base.z) + alt, base.z)
			at = from + hd * 1000.0 + Vector3(0, 90.0 if mode == "himmel_boden" else -40.0, 0)
		"hecke":
			# M3.16 (S10): Westrand-Hecke aus Büschen, aus Augenhöhe schräg entlang
			from = af.to_global(Vector3(AirfieldDressing.HEDGE_X.x + 22.0, 1.7, s0 - 260.0))
			at = af.to_global(Vector3(AirfieldDressing.HEDGE_X.x, 1.4, s0 - 330.0))
			from.y = tw.height_at(from.x, from.z) + 1.7
			at.y = tw.height_at(at.x, at.z) + 1.4
		"felder_luft":
			# M3.16 (S11): Felder aus 1.200 m schräg nach unten (Farbstimmung der Schläge)
			var p2 := af.to_global(Vector3(1500, 0, -2500))
			from = Vector3(p2.x, tw.height_at(p2.x, p2.z) + 1200.0, p2.z)
			at = af.to_global(Vector3(3500, 0, -5500))
			at.y = tw.height_at(at.x, at.z)
		"rand":
			# M3.16 (K3): Blick zum Kartenrand aus SHOT_ALT m (Standard 1.500), 9 km innen
			var alt2 := float(OS.get_environment("SHOT_ALT")) if OS.has_environment("SHOT_ALT") else 1500.0
			from = tw.to_scene(Vector3(tw._half - 9000.0, 0, 1500.0))
			from.y = tw.height_at(from.x, from.z) + alt2
			at = tw.to_scene(Vector3(tw._half + 5000.0, 0, 0.0))
			at.y = 0.0
		"strich":
			# M3.17 (F2 „Strich am Boden“): wie die Verfolgerkamera aus SHOT_ALT m über Grund
			# (Standard 200), Blick 18° nach unten (SHOT_PITCH) entlang der Piste nach außen.
			var alt3 := float(OS.get_environment("SHOT_ALT")) if OS.has_environment("SHOT_ALT") else 200.0
			var pitch3 := float(OS.get_environment("SHOT_PITCH")) if OS.has_environment("SHOT_PITCH") else 18.0
			var p3 := af.to_global(Vector3(600, 0, -1500))
			from = Vector3(p3.x, tw.height_at(p3.x, p3.z) + alt3, p3.z)
			var dir3 := (af.to_global(Vector3(1600, 0, -4500)) - p3)
			dir3.y = 0.0
			dir3 = dir3.normalized()
			at = from + dir3 * 1000.0 - Vector3.UP * 1000.0 * tan(deg_to_rad(pitch3))
		"sonne":
			from = af.to_global(Vector3(0, 30, s0))
			at = from + tw.sun.global_transform.basis.z * 100.0
	var veg: Vegetation = tw.vegetation
	c.global_position = from
	c.look_at(at, Vector3.UP)
	if veg:
		veg.warm_up()
	# M3.17: SHOT_FRAMES begrenzt die Wartezeit (Software-Renderer)
	var max_frames := int(OS.get_environment("SHOT_FRAMES")) if OS.has_environment("SHOT_FRAMES") else 400
	for i in max_frames:
		c.global_position = from
		c.look_at(at, Vector3.UP)
		await process_frame
		# Nahansicht: Bäume im Hintergrund unwichtig, Software-Renderer sonst > 15 min
		if i > mini(60, max_frames - 2) and (veg == null or veg.settled() or (mode == "wiese_nah" and i > 120)):
			break
	for i in 30:
		await process_frame
	print("Diagnose ", GroundTextures.diagnostics())
	print("Sonne ", tw.sun.rotation_degrees, " Bedeckung ", tw.overcast)
	# M3.16: Dateiname-Präfix über SHOT_PREFIX (z. B. m3_16_), Standard m3_13_
	var pre := OS.get_environment("SHOT_PREFIX") if OS.has_environment("SHOT_PREFIX") else "m3_13_"
	await _shot(pre + mode + suffix)
	# M3.17: SHOT_MOVE=m – zweites Bild nach m Metern Vorwärtsflug (wandert ein Strich mit der Kamera?)
	if OS.has_environment("SHOT_MOVE"):
		var fwd := -c.global_basis.z
		fwd.y = 0.0
		var mv := fwd.normalized() * float(OS.get_environment("SHOT_MOVE"))
		for i in 12:
			c.global_position = from + mv * (i + 1) / 12.0
			c.look_at(at + mv * (i + 1) / 12.0, Vector3.UP)
			await process_frame
		await _shot(pre + mode + suffix + "_weiter")
	quit(0)


## Im Wald nahe dem Platz (im Baum-Radius): Kamera 2 m über dem Waldboden, Blick in den Wald, leicht abwärts.
func _forest_inside(tw: TerrainWorld, center: Vector3) -> Array:
	var mask := tw.data.decode_mask()
	var res := mask.get_width()
	var px := tw.data.size_m / res
	var o := tw.origin()
	var c := center - o
	for r in range(20, 200):
		for k in 48:
			var a := TAU * k / 48.0
			var d := Vector2(cos(a), sin(a))
			if d.dot(Vector2(0.574, -0.819)) < 0.5:
				continue
			var p := Vector2(c.x, c.z) + d * r * px
			if _m(mask, p, tw, res) > 0.9 and _m(mask, p + d * 2.0 * px, tw, res) > 0.9 \
					and _m(mask, p - d * 2.0 * px, tw, res) < 0.2:
				var cam := p + d * 0.6 * px
				var from := Vector3(cam.x, 0, cam.y) + o
				from.y = tw.height_at(from.x, from.z) + 2.0
				var tgt := cam + d * 25.0
				var at := Vector3(tgt.x, 0, tgt.y) + o
				at.y = tw.height_at(at.x, at.z) + 0.5
				return [from, at]
	return [center + Vector3(0, 3, 0), center + Vector3(100, 0, 0)]


## Am Hauptfluss: Kamera auf flachem Ufer, Blick schräg über Ufer/Schlamm zum Wasser.
func _bank(tw: TerrainWorld) -> Array:
	var o := tw.origin()
	var main: Dictionary = tw.water_net.courses[0]
	var pts: PackedVector2Array = main.pts
	var best := 10
	for i in range(10, pts.size() - 10):
		if pts[i].distance_to(Vector2(-2500, -2600)) < pts[best].distance_to(Vector2(-2500, -2600)):
			best = i
	var p := pts[best]
	var t := (pts[best + 4] - pts[best - 4]).normalized()
	var side := Vector2(-t.y, t.x)
	var cam := p + side * (float(main.hw[best]) + 9.0)
	var from := Vector3(cam.x, tw.height_at_terrain(cam.x, cam.y) + 2.0, cam.y) + o
	var tgt := p + t * 28.0 + side * (float(main.hw[best]) * 0.6)
	var at := Vector3(tgt.x, float(main.level[best]) - 0.5, tgt.y) + o
	return [from, at]


func _m(mask: Image, p: Vector2, tw: TerrainWorld, res: int) -> float:
	var i := clampi(int((p.x + tw.data.size_m * 0.5) / tw.data.size_m * res), 0, res - 1)
	var j := clampi(int((p.y + tw.data.size_m * 0.5) / tw.data.size_m * res), 0, res - 1)
	return mask.get_pixel(i, j).r
